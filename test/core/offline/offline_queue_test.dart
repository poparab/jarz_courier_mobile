import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/constants/timing_config.dart';
import 'package:jarz_courier/src/core/offline/offline_queue.dart';
import 'package:jarz_courier/src/core/offline/queued_action.dart';

import '../../helpers/fixtures.dart';

void main() {
  group('OfflineQueue', () {
    late OfflineQueue queue;

    setUp(() {
      queue = OfflineQueue.memoryOnly();
    });

    test('starts empty', () async {
      expect(await queue.pendingCount(), 0);
      expect(await queue.failedCount(), 0);
    });

    test('an enqueued action is pending and immediately due', () async {
      final action = queuedAction(id: 'a1');
      await queue.enqueue(action);

      expect(await queue.pendingCount(), 1);
      final due = await queue.due();
      expect(due, hasLength(1));
      expect(due.single.id, 'a1');
      expect(due.single.attempts, 0);
    });

    test('due() returns oldest first so a delivery precedes its proof', () async {
      final base = DateTime(2026, 8, 8, 10);
      await queue.enqueue(
        queuedAction(id: 'later', createdAt: base.add(const Duration(minutes: 5))),
      );
      await queue.enqueue(queuedAction(id: 'earlier', createdAt: base));

      final due = await queue.due();
      expect(due.map((a) => a.id).toList(), <String>['earlier', 'later']);
    });

    test('markProcessed removes it from pending', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      await queue.markProcessed('a1');

      expect(await queue.pendingCount(), 0);
      expect(await queue.failedCount(), 0);
    });

    test('clearProcessed deletes processed records', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      await queue.markProcessed('a1');
      await queue.clearProcessed();

      expect(await queue.byId('a1'), isNull);
    });

    group('markAttemptFailed — the retry semantic POD upload needs', () {
      test('first failure stays pending, counts the attempt, backs off', () async {
        await queue.enqueue(queuedAction(id: 'a1'));

        final exhausted = await queue.markAttemptFailed('a1', 'timeout');

        expect(exhausted, isFalse);
        final stored = await queue.byId('a1');
        expect(stored!.attempts, 1);
        expect(stored.status, QueuedActionStatus.pending);
        // Backoff is stamped on the record, not held in the sweeper, so it
        // survives a process restart.
        expect(stored.nextAttemptAt, isNotNull);
        expect(stored.isDue, isFalse);
      });

      test('backoff delay matches the published schedule', () async {
        await queue.enqueue(queuedAction(id: 'a1'));
        final before = DateTime.now();

        await queue.markAttemptFailed('a1', 'timeout');

        final stored = await queue.byId('a1');
        final gap = stored!.nextAttemptAt!.difference(before);
        expect(gap, greaterThanOrEqualTo(RetryBackoff.forAttempt(1)));
        expect(
          gap,
          lessThan(RetryBackoff.forAttempt(1) + const Duration(seconds: 5)),
        );
      });

      test('a backed-off action is excluded from due()', () async {
        await queue.enqueue(queuedAction(id: 'a1'));
        await queue.markAttemptFailed('a1', 'timeout');

        expect(await queue.due(), isEmpty);
        // Still pending, though — it has not been given up on.
        expect(await queue.pendingCount(), 1);
      });

      test('parks the action on the third attempt, not the first', () async {
        await queue.enqueue(queuedAction(id: 'a1'));

        expect(await queue.markAttemptFailed('a1', 'e1'), isFalse);
        expect(await queue.markAttemptFailed('a1', 'e2'), isFalse);
        expect(await queue.markAttemptFailed('a1', 'e3'), isTrue);

        final stored = await queue.byId('a1');
        expect(stored!.attempts, OfflineQueue.maxReplayAttempts);
        expect(stored.status, QueuedActionStatus.error);
        // A parked action has no future attempt time — it is waiting for a human.
        expect(stored.nextAttemptAt, isNull);
        expect(await queue.failedCount(), 1);
        expect(await queue.pendingCount(), 0);
      });

      test('maxReplayAttempts is 3, matching the POS app', () {
        expect(OfflineQueue.maxReplayAttempts, 3);
      });

      test('a vanished action reports exhausted rather than throwing', () async {
        expect(await queue.markAttemptFailed('nope', 'gone'), isTrue);
      });
    });

    test('markAsError parks immediately with no attempt budget', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      await queue.markAsError('a1', 'HTTP 417');

      final stored = await queue.byId('a1');
      expect(stored!.status, QueuedActionStatus.error);
      expect(stored.attempts, 0);
      expect(await queue.failedCount(), 1);
    });

    test('requeue resets the counter for a manual retry', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      await queue.markAttemptFailed('a1', 'e1');
      await queue.markAttemptFailed('a1', 'e2');
      await queue.markAttemptFailed('a1', 'e3');

      await queue.requeue('a1');

      final stored = await queue.byId('a1');
      expect(stored!.status, QueuedActionStatus.pending);
      expect(stored.attempts, 0);
      expect(stored.isDue, isTrue);
    });

    test('discard removes the record entirely', () async {
      await queue.enqueue(queuedAction(id: 'a1'));
      await queue.discard('a1');
      expect(await queue.byId('a1'), isNull);
    });

    test('hasRequestId guards a double tap on the same delivery', () async {
      await queue.enqueue(queuedAction(id: 'a1', requestId: 'req-1'));

      expect(await queue.hasRequestId('req-1'), isTrue);
      expect(await queue.hasRequestId('req-2'), isFalse);
    });

    test('reports itself ephemeral when there is no durable storage', () {
      // Surfaced on the health screen: an app kill loses queued work.
      expect(queue.isEphemeral, isTrue);
    });
  });

  group('QueuedAction', () {
    test('round-trips through JSON with every field preserved', () {
      final original = QueuedAction(
        id: 'a1',
        kind: ActionKind.uploadProof,
        endpoint: '/api/method/x',
        payload: <String, dynamic>{'sales_invoice': 'SI-1', 'qty': 2},
        requestId: 'req-1',
        createdAt: DateTime(2026, 8, 8, 12, 30),
        status: QueuedActionStatus.pending,
        attempts: 2,
        filePath: '/tmp/a.jpg',
        fileField: 'file',
        error: 'boom',
        nextAttemptAt: DateTime(2026, 8, 8, 12, 35),
        label: 'SI-1',
      );

      final restored = QueuedAction.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.kind, ActionKind.uploadProof);
      expect(restored.endpoint, original.endpoint);
      expect(restored.payload, original.payload);
      expect(restored.requestId, 'req-1');
      expect(restored.createdAt, original.createdAt);
      expect(restored.attempts, 2);
      expect(restored.filePath, '/tmp/a.jpg');
      expect(restored.error, 'boom');
      expect(restored.nextAttemptAt, original.nextAttemptAt);
      expect(restored.label, 'SI-1');
    });

    test('kind wire names are stable so an upgrade cannot orphan work', () {
      // Changing any of these strings strands every queued action already on a
      // courier's phone.
      expect(ActionKind.markArrived.wireName, 'mark_arrived');
      expect(ActionKind.markDelivered.wireName, 'mark_delivered');
      expect(ActionKind.markFailed.wireName, 'mark_failed');
      expect(ActionKind.uploadProof.wireName, 'upload_proof');
      expect(ActionKind.declareDeposit.wireName, 'declare_deposit');
      expect(ActionKind.startDuty.wireName, 'start_duty');
      expect(ActionKind.endDuty.wireName, 'end_duty');
      expect(ActionKind.registerDevice.wireName, 'register_device');
      expect(ActionKind.ingestPings.wireName, 'ingest_pings');
    });

    test('needsMultipart keys off the file, not the kind', () {
      // A deposit declaration carries a receipt photo sometimes and not others.
      expect(
        queuedAction(kind: ActionKind.declareDeposit, filePath: '/tmp/r.jpg')
            .needsMultipart,
        isTrue,
      );
      expect(
        queuedAction(kind: ActionKind.declareDeposit).needsMultipart,
        isFalse,
      );
      // An OTP-only proof has no file at all.
      expect(queuedAction(kind: ActionKind.uploadProof).needsMultipart, isFalse);
    });

    test('pings are not user-visible; deliveries are', () {
      expect(ActionKind.ingestPings.isUserVisible, isFalse);
      expect(ActionKind.markDelivered.isUserVisible, isTrue);
    });

    test('an unknown kind on disk degrades instead of throwing', () {
      final restored = QueuedAction.fromJson(<String, dynamic>{
        'id': 'x',
        'kind': 'something_from_the_future',
        'endpoint': '/e',
        'request_id': 'r',
        'created_at': DateTime(2026).toIso8601String(),
      });
      expect(restored.id, 'x');
    });
  });

  group('RetryBackoff', () {
    test('grows and then plateaus', () {
      expect(RetryBackoff.forAttempt(0), Duration.zero);
      expect(
        RetryBackoff.forAttempt(1),
        lessThan(RetryBackoff.forAttempt(2)),
      );
      expect(
        RetryBackoff.forAttempt(2),
        lessThan(RetryBackoff.forAttempt(3)),
      );
      // Beyond the schedule it holds at the last value rather than growing
      // without bound — a courier's shift is finite.
      expect(RetryBackoff.forAttempt(99), RetryBackoff.schedule.last);
    });
  });
}
