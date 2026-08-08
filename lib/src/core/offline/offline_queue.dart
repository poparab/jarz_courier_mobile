import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../constants/storage_keys.dart';
import '../constants/timing_config.dart';
import '../diagnostics/error_reporter.dart';
import 'queued_action.dart';

/// The durable replay queue. Every write the courier makes lands here first.
///
/// Adapted from the POS app's `core/offline/offline_queue.dart`, keeping the two
/// parts that matter — [maxReplayAttempts] and [markAttemptFailed] — and fixing
/// the part that does not:
///
/// > In the POS app `markAttemptFailed` exists but **is never called on the
/// > production path**. `OfflineSyncService` calls `markAsError` for a 4xx and,
/// > for anything else, logs and leaves the record untouched. So the attempt
/// > counter never advances, nothing ever backs off, and an action can be
/// > hammered against a broken server forever with no escalation.
///
/// Here [markAttemptFailed] is the *only* path for a transient failure, it
/// advances `attempts`, it stamps `nextAttemptAt` from [RetryBackoff], and it
/// parks the action once [maxReplayAttempts] is exhausted. [markAsError] is
/// reserved for permanent rejections (4xx) where retrying is pointless.
class OfflineQueue {
  OfflineQueue();

  /// In-memory variant for tests and for the case where Hive itself is
  /// unavailable. A courier with broken storage must still be able to work for
  /// the rest of the shift.
  @visibleForTesting
  OfflineQueue.memoryOnly() {
    _storageUnavailable = true;
  }

  /// Maximum replay attempts before a queued action is parked for a human.
  ///
  /// Three, matching the POS app. A single failed replay used to park an action
  /// immediately, which meant one flaky request on reconnect could silently drop
  /// an order that staff had been told went through.
  static const int maxReplayAttempts = 3;

  static const _boxName = HiveBoxes.offlineQueue;

  Box<dynamic>? _box;
  final Map<String, Map<String, dynamic>> _memory = <String, Map<String, dynamic>>{};
  bool _initialized = false;
  bool _storageUnavailable = false;

  /// True when the queue is running without durable storage. Surfaced on the
  /// Tracking Health screen, because it means an app kill loses queued work.
  bool get isEphemeral => _storageUnavailable;

  Future<void> init() async {
    if (_initialized || _storageUnavailable) return;

    try {
      if (Hive.isBoxOpen(_boxName)) {
        _box = Hive.box(_boxName);
      } else {
        await Hive.initFlutter();
        _box = await Hive.openBox(_boxName);
      }
      _initialized = true;
    } catch (error, stackTrace) {
      _storageUnavailable = true;
      ErrorReporter.instance.capture(
        source: 'OfflineQueue.init',
        summary: 'Queue storage unavailable; using an in-memory queue. '
            'Queued work will not survive an app restart.',
        error: error,
        stackTrace: stackTrace,
        details: const <String, Object?>{'box': _boxName},
      );
    }
  }

  Future<void> enqueue(QueuedAction action) async {
    await init();
    await _put(action);
    if (kDebugMode) {
      debugPrint('QUEUE: + ${action.kind.wireName} ${action.id}');
    }
  }

  /// Pending actions whose backoff window has elapsed, oldest first.
  ///
  /// Order matters: a `mark_delivered` must reach the server before the
  /// `upload_proof` that references the same invoice, and both before the
  /// deposit that totals the day.
  Future<List<QueuedAction>> due() async {
    await init();
    final actions = _all().where((action) => action.isDue).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return actions;
  }

  Future<List<QueuedAction>> pending() async {
    await init();
    return _all()
        .where((a) => a.status == QueuedActionStatus.pending)
        .toList(growable: false);
  }

  /// Actions that exhausted their retries or were rejected outright. These are
  /// the ones the courier must be shown — silently swallowing them is how a
  /// delivery disappears.
  Future<List<QueuedAction>> failed() async {
    await init();
    return _all()
        .where((a) => a.status == QueuedActionStatus.error)
        .toList(growable: false);
  }

  Future<int> pendingCount() async => (await pending()).length;

  Future<int> failedCount() async => (await failed()).length;

  Future<QueuedAction?> byId(String id) async {
    await init();
    return _get(id);
  }

  /// Whether an action with this request id is already queued or landed.
  /// Guards against a double tap creating two records for one delivery.
  Future<bool> hasRequestId(String requestId) async {
    await init();
    return _all().any((a) => a.requestId == requestId);
  }

  Future<void> markProcessed(String id) async {
    await init();
    final action = _get(id);
    if (action == null) return;
    await _put(
      action.copyWith(
        status: QueuedActionStatus.processed,
        clearNextAttemptAt: true,
      ),
    );
  }

  /// Record a failed replay attempt.
  ///
  /// Returns `true` once the action has exhausted [maxReplayAttempts] and has
  /// been parked as `error`. Also stamps `nextAttemptAt`, so the sweeper does
  /// not immediately retry the same failing action on its next tick.
  Future<bool> markAttemptFailed(String id, String error) async {
    await init();
    final action = _get(id);
    if (action == null) return true;

    final attempts = action.attempts + 1;
    final exhausted = attempts >= maxReplayAttempts;

    await _put(
      action.copyWith(
        attempts: attempts,
        error: error,
        status: exhausted
            ? QueuedActionStatus.error
            : QueuedActionStatus.pending,
        nextAttemptAt:
            exhausted ? null : DateTime.now().add(RetryBackoff.forAttempt(attempts)),
        clearNextAttemptAt: exhausted,
      ),
    );

    if (kDebugMode) {
      debugPrint(
        'QUEUE: attempt $attempts/$maxReplayAttempts failed for $id'
        '${exhausted ? ' — parked' : ' — will retry'}: $error',
      );
    }
    return exhausted;
  }

  /// Park an action immediately, with no further retries. Only for permanent
  /// rejections — a 4xx, or a missing photo file that will never reappear.
  Future<void> markAsError(String id, String error) async {
    await init();
    final action = _get(id);
    if (action == null) return;
    await _put(
      action.copyWith(
        status: QueuedActionStatus.error,
        error: error,
        clearNextAttemptAt: true,
      ),
    );
    ErrorReporter.instance.capture(
      source: 'OfflineQueue',
      summary: 'Action ${action.kind.wireName} parked permanently',
      error: error,
      details: <String, Object?>{'id': id, 'endpoint': action.endpoint},
    );
  }

  /// Manual "try again" from the pending-actions list. Resets the counter,
  /// because a human looked at it and knows something changed.
  Future<void> requeue(String id) async {
    await init();
    final action = _get(id);
    if (action == null) return;
    await _put(
      action.copyWith(
        status: QueuedActionStatus.pending,
        attempts: 0,
        clearNextAttemptAt: true,
      ),
    );
  }

  Future<void> discard(String id) async {
    await init();
    if (_storageUnavailable) {
      _memory.remove(id);
      return;
    }
    await _box?.delete(id);
  }

  Future<void> clearProcessed() async {
    await init();
    final ids = _all()
        .where((a) => a.status == QueuedActionStatus.processed)
        .map((a) => a.id)
        .toList();
    for (final id in ids) {
      await discard(id);
    }
  }

  @visibleForTesting
  Future<void> clearAll() async {
    await init();
    if (_storageUnavailable) {
      _memory.clear();
      return;
    }
    await _box?.clear();
  }

  // ── storage plumbing ──────────────────────────────────────────────────

  Iterable<dynamic> get _keys =>
      _storageUnavailable ? _memory.keys : (_box?.keys ?? const <dynamic>[]);

  List<QueuedAction> _all() {
    final result = <QueuedAction>[];
    for (final key in _keys.toList()) {
      final action = _get(key);
      if (action != null) result.add(action);
    }
    return result;
  }

  QueuedAction? _get(dynamic key) {
    final raw = _storageUnavailable ? _memory[key] : _box?.get(key);
    if (raw is Map) {
      try {
        return QueuedAction.fromJson(raw);
      } catch (error) {
        ErrorReporter.instance.capture(
          source: 'OfflineQueue._get',
          summary: 'Corrupt queue record $key ignored',
          error: error,
        );
        return null;
      }
    }
    return null;
  }

  Future<void> _put(QueuedAction action) async {
    final json = action.toJson();
    if (_storageUnavailable) {
      _memory[action.id] = json;
      return;
    }
    await _box?.put(action.id, json);
  }
}

final offlineQueueProvider = Provider<OfflineQueue>((ref) => OfflineQueue());
