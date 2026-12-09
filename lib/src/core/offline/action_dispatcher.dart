import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../network/frappe_envelope.dart';
import '../sync/offline_sync_service.dart';
import 'offline_queue.dart';
import 'queued_action.dart';

/// The result of a courier's tap.
///
/// `queued` is not a failure. It is the normal outcome under a bridge, and the UI
/// says so ("saved — will send when there is signal") rather than showing an
/// error the courier can do nothing about.
///
/// `refused` is the other case: the server was reached and said no for a reason
/// the courier can act on (a wrong delivery code, "you are too far from the
/// customer"). The action is **not** kept — queueing it would replay a refusal
/// forever — so the screen shows [DispatchResult.failure] and the courier taps
/// again with a fix or a corrected code.
enum DispatchOutcome { sent, queued, refused }

class DispatchResult {
  const DispatchResult(
    this.outcome,
    this.action, {
    this.reason,
    this.failure,
    this.response,
  });

  final DispatchOutcome outcome;
  final QueuedAction action;

  /// The server's structured refusal, set only when [outcome] is `refused`.
  final ApiFailure? failure;

  /// The server's answer when the call landed immediately; null when queued.
  final Map<String, dynamic>? response;

  /// English server/transport reason, for the log and the health screen. Never
  /// rendered to the courier.
  final String? reason;

  bool get sent => outcome == DispatchOutcome.sent;
  bool get refused => outcome == DispatchOutcome.refused;
}

/// The single door every write goes through.
///
/// **Queue first, then send.** The inverse ordering — try the network and queue
/// on failure — is what the POS app does inside a Dio error interceptor, and it
/// loses the write whenever the failure mode is not one the interceptor happens
/// to recognise. Here the record is durable before a socket is even opened, so
/// the worst case is a delayed delivery, never a lost one.
class ActionDispatcher {
  ActionDispatcher({
    required OfflineQueue queue,
    required OfflineSyncService sync,
    Uuid? uuid,
  })  : _queue = queue,
        _sync = sync,
        _uuid = uuid ?? const Uuid();

  final OfflineQueue _queue;
  final OfflineSyncService _sync;
  final Uuid _uuid;

  /// Queues [payload] against [endpoint] and attempts an immediate send.
  ///
  /// [requestId] should be supplied when the caller already minted one (e.g. the
  /// POD screen mints it at capture time so the photo and the transition share a
  /// key). Otherwise one is generated here — once, and reused for every replay.
  Future<DispatchResult> dispatch({
    required ActionKind kind,
    required String endpoint,
    required Map<String, dynamic> payload,
    String? requestId,
    String? filePath,
    Uint8List? fileBytes,
    String fileField = 'file',
    String? label,
  }) async {
    final id = _uuid.v4();
    final action = QueuedAction(
      id: id,
      kind: kind,
      endpoint: endpoint,
      payload: payload,
      requestId: requestId ?? id,
      createdAt: DateTime.now(),
      filePath: filePath,
      fileBytes: fileBytes,
      fileField: fileField,
      label: label,
    );

    await _queue.enqueue(action);

    final attempt = await _sync.trySendNowDetailed(action);
    if (attempt.landed) {
      return DispatchResult(
        DispatchOutcome.sent,
        action,
        response: attempt.response,
      );
    }

    final failure = attempt.failure;
    if (failure != null && failure.isActionableRefusal) {
      await _queue.discard(id);
      return DispatchResult(
        DispatchOutcome.refused,
        action,
        reason: failure.reason,
        failure: failure,
      );
    }

    final stored = await _queue.byId(id);
    return DispatchResult(
      DispatchOutcome.queued,
      action,
      reason: stored?.error,
    );
  }

  /// A stable idempotency key callers can mint ahead of time.
  String newRequestId() => _uuid.v4();
}

final actionDispatcherProvider = Provider<ActionDispatcher>((ref) {
  return ActionDispatcher(
    queue: ref.watch(offlineQueueProvider),
    sync: ref.watch(offlineSyncServiceProvider),
  );
});
