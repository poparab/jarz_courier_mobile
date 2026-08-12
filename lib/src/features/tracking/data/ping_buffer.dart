import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/tracking_config.dart';
import '../../../core/diagnostics/error_reporter.dart';
import 'models/location_ping.dart';
import 'ping_file.dart';
import 'ping_file_native.dart' if (dart.library.html) 'ping_file_web.dart';

/// Durable buffer for location fixes, as an append-only JSONL file.
///
/// ## Why a file and not Hive
///
/// Ping capture runs in the **foreground-service isolate**, not the UI isolate. A
/// Hive box cannot be open in two isolates at once — doing it anyway corrupts the
/// box or deadlocks on the lock file — and the UI isolate needs to read the depth
/// for the Tracking Health screen. A line-delimited file has no such constraint:
/// appends are atomic at this size, and a read from the other isolate is harmless.
///
/// **Single-writer invariant:** only the service isolate appends, and only while a
/// duty session is open. The UI isolate reads. Nothing else touches the file.
///
/// ## Why not the action queue
///
/// Telemetry is not a promise to the courier. If pings shared the [OfflineQueue],
/// one dead-zone shift would show "1,800 actions waiting" and the courier would
/// stop trusting the badge that tells them whether their deliveries landed.
class PingBuffer {
  PingBuffer();

  /// In-memory variant for tests and for the case where the filesystem is
  /// unavailable.
  @visibleForTesting
  PingBuffer.memoryOnly() : _memoryOnly = true;

  static const String fileName = 'courier_pings.jsonl';

  bool _memoryOnly = false;
  final List<String> _memory = <String>[];
  PingFile? _file;

  Future<PingFile?> _resolveFile() async {
    if (_memoryOnly) return null;
    final existing = _file;
    if (existing != null) return existing;

    try {
      final file = await openPingFile(fileName);
      if (file == null) {
        // No filesystem on this platform (web). Memory-only from here, which
        // is the mode this class already has for tests and for a failed open.
        _memoryOnly = true;
        return null;
      }
      _file = file;
      return file;
    } catch (error, stackTrace) {
      _memoryOnly = true;
      ErrorReporter.instance.capture(
        source: 'PingBuffer._resolveFile',
        summary: 'Ping file unavailable; buffering in memory for this session',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> add(LocationPing ping) async {
    final encoded = jsonEncode(ping.toJson());

    final file = await _resolveFile();
    if (file == null) {
      _memory.add(encoded);
      _trimMemory();
      return;
    }

    try {
      await file.appendLine(encoded);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'PingBuffer.add',
        summary: 'Ping append failed; fix dropped',
        error: error,
        stackTrace: stackTrace,
      );
      return;
    }

    await _trimFile();
  }

  void _trimMemory() {
    final overflow = _memory.length - TrackingConfig.maxBufferedPings;
    if (overflow > 0) {
      _memory.removeRange(0, overflow);
    }
  }

  /// Drops the **oldest** fixes when the cap is hit. The most recent position is
  /// the one dispatch actually needs, and a full buffer must never fill a
  /// courier's phone.
  Future<void> _trimFile() async {
    final file = await _resolveFile();
    if (file == null) return;
    try {
      final lines = await file.readLines();
      final overflow = lines.length - TrackingConfig.maxBufferedPings;
      if (overflow <= 0) return;

      final kept =
          lines.skip(overflow).where((l) => l.trim().isNotEmpty).toList();
      await file.replaceAll(kept);

      ErrorReporter.instance.capture(
        source: 'PingBuffer',
        summary: 'Dropped $overflow oldest pings — buffer at cap',
      );
    } catch (_) {
      // A failed trim is not worth losing the whole buffer over.
    }
  }

  /// Oldest [limit] pings, plus the count needed to commit them after a
  /// successful flush.
  ///
  /// Nothing is removed here: a batch that fails must stay buffered, which is the
  /// entire reason `ingest_pings` not existing yet is survivable.
  Future<PingBatch> takeBatch({int? limit}) async {
    final size = limit ?? TrackingConfig.flushBatchSize;

    final file = await _resolveFile();
    final lines = file == null
        ? List<String>.of(_memory)
        : await _readLinesSafely(file);

    final selected = lines.where((l) => l.trim().isNotEmpty).take(size).toList();
    final pings = <LocationPing>[];
    for (final line in selected) {
      final decoded = _decode(line);
      if (decoded != null) pings.add(decoded);
    }

    // `consumed` counts the raw lines, including any that failed to parse, so a
    // single corrupt line cannot wedge the buffer forever.
    return PingBatch(pings: pings, consumed: selected.length);
  }

  /// Removes the front [PingBatch.consumed] lines after the server accepted them.
  Future<void> commit(PingBatch batch) async {
    if (batch.consumed <= 0) return;

    final file = await _resolveFile();
    if (file == null) {
      _memory.removeRange(0, batch.consumed.clamp(0, _memory.length));
      return;
    }

    try {
      final lines = await _readLinesSafely(file);
      final kept = lines
          .where((l) => l.trim().isNotEmpty)
          .skip(batch.consumed)
          .toList();
      await file.replaceAll(kept);
    } catch (error, stackTrace) {
      // Worst case the batch is re-sent. The server dedupes on nothing here, so
      // a duplicate breadcrumb is acceptable; losing the file is not.
      ErrorReporter.instance.capture(
        source: 'PingBuffer.commit',
        summary: 'Could not truncate ping buffer; batch may be resent',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<int> depth() async {
    final file = await _resolveFile();
    if (file == null) return _memory.length;
    final lines = await _readLinesSafely(file);
    return lines.where((l) => l.trim().isNotEmpty).length;
  }

  @visibleForTesting
  Future<void> clear() async {
    final file = await _resolveFile();
    if (file == null) {
      _memory.clear();
      return;
    }
    try {
      await file.truncate();
    } catch (_) {}
  }

  Future<List<String>> _readLinesSafely(PingFile file) async {
    try {
      return await file.readLines();
    } catch (_) {
      return const <String>[];
    }
  }

  LocationPing? _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return LocationPing.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }
}

@immutable
class PingBatch {
  const PingBatch({required this.pings, required this.consumed});

  final List<LocationPing> pings;

  /// Raw lines this batch covers. May exceed `pings.length` when a line was
  /// unparseable.
  final int consumed;

  bool get isEmpty => pings.isEmpty;
}

final pingBufferProvider = Provider<PingBuffer>((ref) => PingBuffer());
