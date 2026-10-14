import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/network/frappe_envelope.dart';
import 'package:jarz_courier/src/core/offline/action_dispatcher.dart';
import 'package:jarz_courier/src/core/offline/offline_queue.dart';
import 'package:jarz_courier/src/core/offline/queued_action.dart';
import 'package:jarz_courier/src/core/sync/action_transport.dart';
import 'package:jarz_courier/src/core/sync/offline_sync_service.dart';

import '../../helpers/fixtures.dart';

/// A transport whose verdict each call is scripted.
class _ScriptedTransport implements ActionTransport {
  _ScriptedTransport(this._script);

  final List<Object?> _script;
  final List<String> sent = <String>[];
  int _index = 0;

  @override
  Future<Map<String, dynamic>> send(QueuedAction action) async {
    sent.add(action.id);
    final step = _index < _script.length ? _script[_index] : _script.last;
    _index += 1;
    if (step is Exception) throw step;
    return <String, dynamic>{'success': true};
  }
}

void main() {
  group('OfflineSyncService retry policy', () {
    late OfflineQueue queue;

    setUp(() {
      queue = OfflineQueue.memoryOnly();
    });

    OfflineSyncService serviceWith(List<Object?> script) {
      return OfflineSyncService(
        queue: queue,
        transport: _ScriptedTransport(script),
      );
    }

    test('a success marks the action processed', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = serviceWith(<Object?>[null]);

      await service.sync();

      expect(await queue.pendingCount(), 0);
      expect(await queue.failedCount(), 0);
      service.dispose();
    });

    test('a 4xx parks immediately — retrying a rejection is pointless', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = serviceWith(<Object?>[
        const ApiFailure('Invoice not in Out for Delivery', statusCode: 417),
      ]);

      await service.sync();

      final stored = await queue.byId('a1');
      expect(stored!.status, QueuedActionStatus.error);
      // Straight to parked, without burning the attempt budget first.
      expect(stored.attempts, 0);
      service.dispose();
    });

    test(
      'a transient failure calls markAttemptFailed — the POS bug this class '
      'exists not to repeat',
      () async {
        await queue.enqueue(queuedAction(id: 'a1'));
        final service = serviceWith(<Object?>[
          const ApiFailure('Connection reset', statusCode: 502),
        ]);

        await service.sync();

        final stored = await queue.byId('a1');
        // The POS app logs and returns here, leaving attempts at 0 forever, with
        // no backoff and no escalation path. It must be 1.
        expect(stored!.attempts, 1);
        expect(stored.status, QueuedActionStatus.pending);
        expect(stored.nextAttemptAt, isNotNull);
        service.dispose();
      },
    );

    test('a network error with no status code is treated as transient', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = serviceWith(<Object?>[
        const ApiFailure('Connection refused'),
      ]);

      await service.sync();

      final stored = await queue.byId('a1');
      expect(stored!.attempts, 1);
      expect(stored.status, QueuedActionStatus.pending);
      service.dispose();
    });

    test('an unclassified exception is transient, not fatal', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = serviceWith(<Object?>[Exception('who knows')]);

      await service.sync();

      final stored = await queue.byId('a1');
      expect(stored!.attempts, 1);
      expect(stored.status, QueuedActionStatus.pending);
      service.dispose();
    });

    test('a backed-off action is skipped by the next sweep', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final transport = _ScriptedTransport(<Object?>[
        const ApiFailure('502', statusCode: 502),
      ]);
      final service =
          OfflineSyncService(queue: queue, transport: transport);

      await service.sync();
      await service.sync();

      // One attempt only: the second sweep respected nextAttemptAt rather than
      // hammering a failing server.
      expect(transport.sent, <String>['a1']);
      service.dispose();
    });

    test('three transient failures park the action for a human', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = serviceWith(<Object?>[
        const ApiFailure('502', statusCode: 502),
      ]);

      // Drive the attempts directly: the sweep itself honours the backoff window,
      // which is the subject of the previous test.
      await queue.markAttemptFailed('a1', 'e1');
      await queue.markAttemptFailed('a1', 'e2');
      await queue.requeue('a1');
      await queue.markAttemptFailed('a1', 'e1');
      await queue.markAttemptFailed('a1', 'e2');
      await queue.markAttemptFailed('a1', 'e3');

      expect((await queue.byId('a1'))!.status, QueuedActionStatus.error);
      expect(await queue.failedCount(), 1);
      service.dispose();
    });

    test('trySendNow reports whether it landed', () async {
      final action = queuedAction(id: 'a1');
      await queue.enqueue(action);

      final ok = serviceWith(<Object?>[null]);
      expect(await ok.trySendNow(action), isTrue);
      ok.dispose();

      await queue.enqueue(queuedAction(id: 'a2'));
      final bad = serviceWith(<Object?>[
        const ApiFailure('502', statusCode: 502),
      ]);
      expect(await bad.trySendNow(queuedAction(id: 'a2')), isFalse);
      bad.dispose();
    });

    test('a sweep processes every due action in one pass', () async {
      await queue.enqueue(
        queuedAction(id: 'a1', createdAt: DateTime(2026, 8, 8, 9)),
      );
      await queue.enqueue(
        queuedAction(id: 'a2', createdAt: DateTime(2026, 8, 8, 10)),
      );
      final transport = _ScriptedTransport(<Object?>[null, null]);
      final service = OfflineSyncService(queue: queue, transport: transport);

      await service.sync();

      expect(transport.sent, <String>['a1', 'a2']);
      expect(await queue.pendingCount(), 0);
      service.dispose();
    });

    test('snapshot reports pending and failed counts', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      await queue.enqueue(queuedAction(id: 'a2'));
      await queue.markAsError('a2', 'nope');

      final service = serviceWith(<Object?>[null]);
      final snapshot = await service.currentSnapshot();

      expect(snapshot.pending, 1);
      expect(snapshot.failed, 1);
      expect(snapshot.hasWork, isTrue);
      expect(snapshot.needsAttention, isTrue);
      service.dispose();
    });
  });

  group('actionable refusals', () {
    const wrongCode = ApiFailure(
      'Wrong code',
      statusCode: 417,
      excType: 'DeliveryCodeWrong',
      serverMessage: 'Wrong code. 3 attempts left.',
    );

    late OfflineQueue queue;
    setUp(() => queue = OfflineQueue.memoryOnly());

    test('trySendNowDetailed reports the refusal and leaves the row pending',
        () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = OfflineSyncService(
        queue: queue,
        transport: _ScriptedTransport(<Object?>[wrongCode]),
      );

      final attempt = await service.trySendNowDetailed(queuedAction(id: 'a1'));

      expect(attempt.landed, isFalse);
      expect(attempt.failure!.excType, 'DeliveryCodeWrong');
      // Not parked: the dispatcher decides whether to discard it.
      expect((await queue.byId('a1'))!.status, QueuedActionStatus.pending);
      service.dispose();
    });

    test('trySendNowDetailed still parks a refusal it does not know', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = OfflineSyncService(
        queue: queue,
        transport: _ScriptedTransport(<Object?>[
          const ApiFailure('nope', statusCode: 417),
        ]),
      );

      final attempt = await service.trySendNowDetailed(queuedAction(id: 'a1'));

      expect(attempt.landed, isFalse);
      expect((await queue.byId('a1'))!.status, QueuedActionStatus.error);
      service.dispose();
    });

    test('a late replay of an actionable refusal still parks as error',
        () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      final service = OfflineSyncService(
        queue: queue,
        transport: _ScriptedTransport(<Object?>[wrongCode]),
      );

      await service.sync();

      expect((await queue.byId('a1'))!.status, QueuedActionStatus.error);
      service.dispose();
    });

    test('dispatcher hands a refusal back and does not keep the action',
        () async {
      final service = OfflineSyncService(
        queue: queue,
        transport: _ScriptedTransport(<Object?>[wrongCode]),
      );
      final dispatcher = ActionDispatcher(queue: queue, sync: service);

      final result = await dispatcher.dispatch(
        kind: ActionKind.markDelivered,
        endpoint: '/api/method/jarz_courier.api.run.mark_delivered',
        payload: <String, dynamic>{
          'invoice_id': 'SI-1',
          'delivery_code': '0000',
        },
      );

      expect(result.outcome, DispatchOutcome.refused);
      expect(result.refused, isTrue);
      expect(result.sent, isFalse);
      expect(result.failure!.serverMessage, 'Wrong code. 3 attempts left.');
      expect(await queue.pendingCount(), 0);
      expect(await queue.failedCount(), 0);
      service.dispose();
    });

    test('dispatcher still queues a transient failure', () async {
      final service = OfflineSyncService(
        queue: queue,
        transport: _ScriptedTransport(<Object?>[
          const ApiFailure('502', statusCode: 502),
        ]),
      );
      final dispatcher = ActionDispatcher(queue: queue, sync: service);

      final result = await dispatcher.dispatch(
        kind: ActionKind.markArrived,
        endpoint: '/api/method/jarz_courier.api.run.mark_arrived',
        payload: <String, dynamic>{'invoice_id': 'SI-1'},
      );

      expect(result.outcome, DispatchOutcome.queued);
      expect(await queue.pendingCount(), 1);
      service.dispose();
    });

    test('dispatcher reports sent on success', () async {
      final service = OfflineSyncService(
        queue: queue,
        transport: _ScriptedTransport(<Object?>[null]),
      );
      final dispatcher = ActionDispatcher(queue: queue, sync: service);

      final result = await dispatcher.dispatch(
        kind: ActionKind.markArrived,
        endpoint: '/api/method/jarz_courier.api.run.mark_arrived',
        payload: <String, dynamic>{'invoice_id': 'SI-1'},
      );

      expect(result.sent, isTrue);
      service.dispose();
    });
  });

  group('ApiFailure permanence', () {
    test('4xx is permanent', () {
      expect(const ApiFailure('x', statusCode: 400).isPermanent, isTrue);
      expect(const ApiFailure('x', statusCode: 417).isPermanent, isTrue);
      expect(const ApiFailure('x', statusCode: 499).isPermanent, isTrue);
    });

    test('5xx and no-status are retryable', () {
      expect(const ApiFailure('x', statusCode: 500).isPermanent, isFalse);
      expect(const ApiFailure('x', statusCode: 502).isPermanent, isFalse);
      expect(const ApiFailure('x').isPermanent, isFalse);
    });
  });
}
