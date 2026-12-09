import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/timing_config.dart';
import '../diagnostics/error_reporter.dart';
import '../network/frappe_envelope.dart';
import '../offline/offline_queue.dart';
import '../offline/queued_action.dart';
import 'action_transport.dart';

/// What the UI needs to know about the queue, in one immutable value.
@immutable
class QueueSnapshot {
  const QueueSnapshot({
    this.pending = 0,
    this.failed = 0,
    this.isEphemeral = false,
    this.lastSyncAt,
    this.syncing = false,
  });

  final int pending;
  final int failed;

  /// True when the queue has no durable storage — an app kill loses work.
  final bool isEphemeral;

  final DateTime? lastSyncAt;
  final bool syncing;

  bool get hasWork => pending > 0;
  bool get needsAttention => failed > 0 || isEphemeral;
}

/// What one immediate send did: [landed], or the [failure] the server gave.
///
/// [failure] is non-null only when the server answered with an [ApiFailure];
/// a dropped connection has no verdict to report.
@immutable
class SendAttempt {
  const SendAttempt({required this.landed, this.failure, this.response});

  final bool landed;
  final ApiFailure? failure;

  /// The server's unwrapped answer when [landed]; lets a caller read fields such
  /// as `location_report` off the `mark_delivered` response.
  final Map<String, dynamic>? response;
}

/// The replay sweeper.
///
/// The retry policy is the whole reason this class exists, so it is stated
/// plainly:
///
/// * **Success** → `markProcessed`.
/// * **Permanent rejection (4xx / missing file)** → `markAsError`. Retrying a
///   validation failure just wastes battery and delays the moment a human sees
///   it.
/// * **Anything else (5xx, timeout, DNS, socket)** → `markAttemptFailed`, which
///   advances the attempt counter, applies [RetryBackoff] and parks the action
///   after [OfflineQueue.maxReplayAttempts].
///
/// The POS app's equivalent never calls `markAttemptFailed`: transient failures
/// fall into a branch that logs `'Retrying transaction $id later'` and returns
/// without touching the record. The counter therefore never moves, no backoff is
/// applied, and nothing is ever escalated. That is the bug this class does not
/// reproduce.
class OfflineSyncService {
  OfflineSyncService({
    required OfflineQueue queue,
    required ActionTransport transport,
  })  : _queue = queue,
        _transport = transport;

  final OfflineQueue _queue;
  final ActionTransport _transport;

  final StreamController<QueueSnapshot> _snapshots =
      StreamController<QueueSnapshot>.broadcast();

  Timer? _timer;
  bool _isSyncing = false;
  DateTime? _lastSyncAt;

  Stream<QueueSnapshot> get snapshots => _snapshots.stream;

  void startPeriodicSync() {
    _timer?.cancel();
    _timer = Timer.periodic(PollingIntervals.offlineSync, (_) => sync());
    // Kick one off immediately: the common case is "app opened back in
    // coverage", and waiting 30 s for the first sweep is 30 s of a courier
    // wondering whether their deliveries went through.
    sync();
  }

  void stopPeriodicSync() {
    _timer?.cancel();
    _timer = null;
  }

  /// Replay every due action, oldest first. Safe to call concurrently — a second
  /// call while a sweep is running is a no-op.
  Future<void> sync() async {
    if (_isSyncing) return;
    _isSyncing = true;
    await _emit(syncing: true);

    try {
      final due = await _queue.due();
      for (final action in due) {
        await _replay(action);
      }
      await _queue.clearProcessed();
      _lastSyncAt = DateTime.now();
    } catch (error, stackTrace) {
      // A throw here means the queue itself misbehaved, not a single action.
      ErrorReporter.instance.capture(
        source: 'OfflineSyncService.sync',
        summary: 'Replay sweep aborted',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _isSyncing = false;
      await _emit();
    }
  }

  /// Try to send [action] right now, without waiting for the next sweep.
  ///
  /// Used by [ActionDispatcher] so an online courier sees the result of their tap
  /// immediately. Returns true when it landed. Never throws: the action is
  /// already durably queued, so a failure here is not an error the caller has to
  /// handle — it is just "not yet".
  Future<bool> trySendNow(QueuedAction action) async {
    final landed = await _replay(action);
    await _emit();
    return landed;
  }

  /// Like [trySendNow] but reports the server's verdict.
  ///
  /// When the server refuses with an *actionable* reason (a wrong delivery code,
  /// a location-gate refusal) the action is left untouched in the queue: the
  /// caller shows the courier what to fix and then discards it, because the
  /// courier is looking at the screen right now and a parked "error" row in the
  /// pending list is the wrong place to learn "you are too far from the customer".
  Future<SendAttempt> trySendNowDetailed(QueuedAction action) async {
    final attempt = await _attempt(action, parkActionable: false);
    await _emit();
    return attempt;
  }

  Future<bool> _replay(QueuedAction action) async {
    return (await _attempt(action, parkActionable: true)).landed;
  }

  Future<SendAttempt> _attempt(
    QueuedAction action, {
    required bool parkActionable,
  }) async {
    try {
      final response = await _transport.send(action);
      await _queue.markProcessed(action.id);
      if (kDebugMode) {
        debugPrint('SYNC: ${action.kind.wireName} ${action.id} landed');
      }
      return SendAttempt(landed: true, response: response);
    } on ApiFailure catch (failure) {
      if (!parkActionable && failure.isActionableRefusal) {
        return SendAttempt(landed: false, failure: failure);
      }
      if (failure.isPermanent) {
        await _queue.markAsError(action.id, failure.reason);
      } else {
        await _queue.markAttemptFailed(action.id, failure.reason);
      }
      return SendAttempt(landed: false, failure: failure);
    } catch (error, stackTrace) {
      // Unknown shape. Treat it as transient — an unrecognised error is not
      // evidence that a retry is pointless, and the attempt cap bounds the cost.
      ErrorReporter.instance.capture(
        source: 'OfflineSyncService._replay',
        summary: 'Unclassified replay failure for ${action.kind.wireName}',
        error: error,
        stackTrace: stackTrace,
      );
      await _queue.markAttemptFailed(action.id, error.toString());
      return const SendAttempt(landed: false);
    }
  }

  Future<QueueSnapshot> currentSnapshot() async {
    return QueueSnapshot(
      pending: await _queue.pendingCount(),
      failed: await _queue.failedCount(),
      isEphemeral: _queue.isEphemeral,
      lastSyncAt: _lastSyncAt,
      syncing: _isSyncing,
    );
  }

  Future<void> _emit({bool syncing = false}) async {
    if (_snapshots.isClosed) return;
    final snapshot = QueueSnapshot(
      pending: await _queue.pendingCount(),
      failed: await _queue.failedCount(),
      isEphemeral: _queue.isEphemeral,
      lastSyncAt: _lastSyncAt,
      syncing: syncing || _isSyncing,
    );
    if (!_snapshots.isClosed) {
      _snapshots.add(snapshot);
    }
  }

  void dispose() {
    stopPeriodicSync();
    _snapshots.close();
  }
}

final offlineSyncServiceProvider = Provider<OfflineSyncService>((ref) {
  final service = OfflineSyncService(
    queue: ref.watch(offlineQueueProvider),
    transport: ref.watch(actionTransportProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Queue state for the UI. Seeded with the current counts so the first frame is
/// not blank while the first sweep runs.
final queueSnapshotProvider = StreamProvider<QueueSnapshot>((ref) async* {
  final service = ref.watch(offlineSyncServiceProvider);
  yield await service.currentSnapshot();
  yield* service.snapshots;
});
