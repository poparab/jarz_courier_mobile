import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/network/frappe_envelope.dart';
import 'package:jarz_courier/src/core/offline/action_dispatcher.dart' as dispatch;
import 'package:jarz_courier/src/core/offline/json_cache.dart';
import 'package:jarz_courier/src/core/offline/offline_queue.dart';
import 'package:jarz_courier/src/core/offline/queued_action.dart';
import 'package:jarz_courier/src/core/sync/action_transport.dart';
import 'package:jarz_courier/src/core/sync/offline_sync_service.dart';
import 'package:jarz_courier/src/features/run/data/models/action_gate.dart';
import 'package:jarz_courier/src/features/run/data/models/run_stop.dart';
import 'package:jarz_courier/src/features/run/data/run_repository.dart';
import 'package:jarz_courier/src/features/run/presentation/action_refusal.dart';
import 'package:jarz_courier/src/features/run/presentation/widgets/location_gate_banner.dart';
import 'package:jarz_courier/src/features/run/state/run_notifier.dart';
import 'package:jarz_courier/src/features/tracking/data/fresh_fix_pusher.dart';
import 'package:jarz_courier/src/features/tracking/data/models/location_ping.dart';
import 'package:jarz_courier/src/features/tracking/service/duty_tracking_service.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';

class _CapturingTransport implements ActionTransport {
  final List<QueuedAction> sent = <QueuedAction>[];

  @override
  Future<Map<String, dynamic>> send(QueuedAction action) async {
    sent.add(action);
    return <String, dynamic>{'success': true};
  }
}

class _FakeTracking implements DutyTrackingService {
  _FakeTracking({required this.native});

  final bool native;

  @override
  bool get supportsForegroundService => native;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePusher implements FreshFixPusher {
  _FakePusher(this.result);

  final FreshFixResult result;
  int calls = 0;

  @override
  Future<FreshFixResult> pushNow() async {
    calls += 1;
    return result;
  }
}

final _fix = DeliveryFix(
  latitude: 30.04,
  longitude: 31.23,
  accuracyM: 12,
  capturedAt: DateTime(2026, 10, 14, 12),
);

void main() {
  group('ActionGate.fromJson', () {
    test('parses the contract shape', () {
      final gate = ActionGate.fromJson(<String, dynamic>{
        'enabled': true,
        'radius_m': 250,
        'max_fix_age_sec': 180,
      });
      expect(gate.enabled, isTrue);
      expect(gate.radiusM, 250);
      expect(gate.maxFixAgeSec, 180);
    });

    test('an older server that sends nothing parses to disabled', () {
      expect(ActionGate.fromJson(null), ActionGate.disabled);
      expect(ActionGate.fromJson('junk'), ActionGate.disabled);
      expect(ActionGate.fromJson(<String, dynamic>{}).enabled, isFalse);
    });

    test('tolerates numeric strings and 1/0', () {
      final gate = ActionGate.fromJson(<String, dynamic>{
        'enabled': 1,
        'radius_m': '300',
        'max_fix_age_sec': 120.0,
      });
      expect(gate.enabled, isTrue);
      expect(gate.radiusM, 300);
      expect(gate.maxFixAgeSec, 120);
    });
  });

  group('ActionGate.isStale', () {
    final now = DateTime(2026, 10, 14, 12);
    const gate = ActionGate(enabled: true, maxFixAgeSec: 120);

    test('stale once the fix is older than the limit', () {
      expect(gate.isStale(now.subtract(const Duration(seconds: 121)), now: now), isTrue);
    });

    test('fresh within the limit', () {
      expect(gate.isStale(now.subtract(const Duration(seconds: 60)), now: now), isFalse);
    });

    test('never stale when the gate is off, the limit is unknown or no fix yet', () {
      final old = now.subtract(const Duration(hours: 1));
      expect(ActionGate.disabled.isStale(old, now: now), isFalse);
      expect(const ActionGate(enabled: true).isStale(old, now: now), isFalse);
      expect(gate.isStale(null, now: now), isFalse);
    });
  });

  group('RunStop.deliveryCodeRequired', () {
    RunStop parse(Object? value, {bool present = true}) => RunStop.fromJson(
          <String, dynamic>{
            ...runStopJson(),
            if (present) 'delivery_code_required': value,
          },
        );

    test('true and 1 mean the code is required', () {
      expect(parse(true).deliveryCodeRequired, isTrue);
      expect(parse(1).deliveryCodeRequired, isTrue);
    });

    test('false and 0 mean it is not', () {
      expect(parse(false).deliveryCodeRequired, isFalse);
      expect(parse(0).deliveryCodeRequired, isFalse);
    });

    test('absent or unreadable stays null, so an older server shows no field', () {
      expect(parse(null, present: false).deliveryCodeRequired, isNull);
      expect(parse('maybe').deliveryCodeRequired, isNull);
    });

    test('survives the cache round trip', () {
      final stop = parse(true);
      expect(RunStop.fromJson(stop.toJson()).deliveryCodeRequired, isTrue);
    });
  });

  group('RunRepository.markDelivered', () {
    late _CapturingTransport transport;
    late RunRepository repository;

    setUp(() {
      transport = _CapturingTransport();
      final queue = OfflineQueue.memoryOnly();
      repository = RunRepository(
        dio: Dio(),
        dispatcher: dispatch.ActionDispatcher(
          queue: queue,
          sync: OfflineSyncService(queue: queue, transport: transport),
        ),
        cache: JsonCache('test'),
      );
    });

    test('sends delivery_code together with the location fields', () async {
      await repository.markDelivered(
        invoiceId: 'SI-1',
        requestId: 'req-1',
        fix: _fix,
        deliveryCode: '4821',
      );

      final payload = transport.sent.single.payload;
      expect(payload['delivery_code'], '4821');
      expect(payload['latitude'], 30.04);
      expect(payload['longitude'], 31.23);
      expect(payload['accuracy_m'], 12);
      expect(payload['is_mocked'], isNotNull);
    });

    test('omits delivery_code when none was asked for', () async {
      await repository.markDelivered(invoiceId: 'SI-1', requestId: 'req-1');
      expect(transport.sent.single.payload.containsKey('delivery_code'), isFalse);
    });
  });

  group('ActionRefusalSheet', () {
    Future<List<bool?>> openSheet(
      WidgetTester tester,
      ApiFailure failure, {
      required bool native,
      FreshFixResult? pushResult,
      _FakePusher? pusher,
    }) async {
      final results = <bool?>[];
      await pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  results.add(await showActionRefusalSheet(context, failure));
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
        locale: const Locale('en'),
        overrides: <Override>[
          dutyTrackingServiceProvider
              .overrideWithValue(_FakeTracking(native: native)),
          freshFixPusherProvider.overrideWithValue(
            pusher ?? _FakePusher(pushResult ?? FreshFixResult(fix: _fix, uploaded: true)),
          ),
        ],
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return results;
    }

    const stale = ApiFailure(
      'Stale',
      statusCode: 417,
      excType: 'CourierTrackingStale',
    );

    testWidgets('stale on Android offers refresh-and-retry and retries after an upload',
        (tester) async {
      final pusher = _FakePusher(FreshFixResult(fix: _fix, uploaded: true));
      final results = await openSheet(tester, stale, native: true, pusher: pusher);

      expect(find.byKey(const ValueKey('gateRefreshButton')), findsOneWidget);
      expect(find.byKey(const ValueKey('gateOpenOwnTracksButton')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('gateRefreshButton')));
      await tester.pumpAndSettle();

      expect(pusher.calls, 1);
      expect(results, <bool?>[true]);
    });

    testWidgets('stale on Android stays open when no fix could be taken',
        (tester) async {
      final results = await openSheet(
        tester,
        stale,
        native: true,
        pushResult: const FreshFixResult(),
      );

      await tester.tap(find.byKey(const ValueKey('gateRefreshButton')));
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(find.byKey(const ValueKey('gateNote')), findsOneWidget);
    });

    testWidgets('stale on Android stays open when the fix did not reach the server',
        (tester) async {
      final results = await openSheet(
        tester,
        stale,
        native: true,
        pushResult: FreshFixResult(fix: _fix, uploaded: false),
      );

      await tester.tap(find.byKey(const ValueKey('gateRefreshButton')));
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(find.byKey(const ValueKey('gateNote')), findsOneWidget);
    });

    testWidgets('stale on web/iPhone offers OwnTracks and Send my location now',
        (tester) async {
      final pusher = _FakePusher(FreshFixResult(fix: _fix, uploaded: true));
      final results = await openSheet(tester, stale, native: false, pusher: pusher);

      expect(find.byKey(const ValueKey('gateOpenOwnTracksButton')), findsOneWidget);
      expect(find.byKey(const ValueKey('gateRefreshButton')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('gateSendNowButton')));
      await tester.pumpAndSettle();

      expect(pusher.calls, 1);
      expect(results, <bool?>[true]);
    });

    testWidgets('too far shows a message and a plain retry', (tester) async {
      final results = await openSheet(
        tester,
        const ApiFailure('Far', statusCode: 417, excType: 'CourierTooFar'),
        native: true,
      );

      expect(find.text('You are too far from the customer'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('gateRetryButton')));
      await tester.pumpAndSettle();
      expect(results, <bool?>[true]);
    });

    testWidgets('close resolves to false', (tester) async {
      final results = await openSheet(
        tester,
        const ApiFailure('Mock', statusCode: 417, excType: 'CourierMockLocation'),
        native: true,
      );

      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      expect(results, <bool?>[false]);
    });

    test('isGateRefusal covers exactly the four gate types', () {
      for (final type in <String>[
        'CourierTrackingStale',
        'CourierTooFar',
        'CourierLocationMismatch',
        'CourierMockLocation',
      ]) {
        expect(isGateRefusal(ApiFailure('x', excType: type)), isTrue, reason: type);
      }
      expect(isGateRefusal(const ApiFailure('x', excType: 'DeliveryCodeWrong')), isFalse);
      expect(isGateRefusal(null), isFalse);
    });
  });

  group('LocationGateBanner', () {
    Future<void> pumpBanner(
      WidgetTester tester, {
      required ActionGate gate,
      required DateTime? lastFix,
    }) async {
      await pumpApp(
        tester,
        const Scaffold(body: LocationGateBanner()),
        locale: const Locale('en'),
        overrides: <Override>[
          actionGateProvider.overrideWithValue(gate),
          lastFixReaderProvider.overrideWithValue(() async => lastFix),
        ],
      );
      await tester.pump();
    }

    testWidgets('shows when the gate is on and the last fix is too old',
        (tester) async {
      await pumpBanner(
        tester,
        gate: const ActionGate(enabled: true, maxFixAgeSec: 120),
        lastFix: DateTime.now().subtract(const Duration(minutes: 10)),
      );
      expect(find.byKey(const ValueKey('locationGateBanner')), findsOneWidget);
      expect(find.textContaining('delivery buttons will be refused'), findsOneWidget);
    });

    testWidgets('hidden when the fix is fresh', (tester) async {
      await pumpBanner(
        tester,
        gate: const ActionGate(enabled: true, maxFixAgeSec: 120),
        lastFix: DateTime.now().subtract(const Duration(seconds: 20)),
      );
      expect(find.byKey(const ValueKey('locationGateBanner')), findsNothing);
    });

    testWidgets('hidden when the gate is off', (tester) async {
      await pumpBanner(
        tester,
        gate: ActionGate.disabled,
        lastFix: DateTime.now().subtract(const Duration(hours: 2)),
      );
      expect(find.byKey(const ValueKey('locationGateBanner')), findsNothing);
    });

    testWidgets('hidden when there has been no fix yet', (tester) async {
      await pumpBanner(
        tester,
        gate: const ActionGate(enabled: true, maxFixAgeSec: 120),
        lastFix: null,
      );
      expect(find.byKey(const ValueKey('locationGateBanner')), findsNothing);
    });
  });
}
