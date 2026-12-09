import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide ActionDispatcher;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/network/frappe_envelope.dart';
import 'package:jarz_courier/src/core/offline/action_dispatcher.dart';
import 'package:jarz_courier/src/core/offline/json_cache.dart';
import 'package:jarz_courier/src/core/offline/offline_queue.dart';
import 'package:jarz_courier/src/core/offline/queued_action.dart';
import 'package:jarz_courier/src/core/sync/action_transport.dart';
import 'package:jarz_courier/src/core/sync/offline_sync_service.dart';
import 'package:jarz_courier/src/features/pod/data/pod_capture_service.dart';
import 'package:jarz_courier/src/features/pod/data/pod_repository.dart';
import 'package:jarz_courier/src/features/pod/presentation/pod_capture_screen.dart';
import 'package:jarz_courier/src/features/run/data/models/run_settings.dart';
import 'package:jarz_courier/src/features/run/data/models/run_stop.dart';
import 'package:jarz_courier/src/features/run/data/run_repository.dart';
import 'package:jarz_courier/src/features/run/presentation/widgets/failure_reason_sheet.dart';
import 'package:jarz_courier/src/features/run/state/run_notifier.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';

/// Records every send; each step is scripted (null = lands, Exception = throws).
class _RecordingTransport implements ActionTransport {
  _RecordingTransport([this.steps = const <Object?>[]]);

  final List<Object?> steps;
  final List<QueuedAction> sent = <QueuedAction>[];
  Map<String, dynamic> response = <String, dynamic>{'success': true};

  @override
  Future<Map<String, dynamic>> send(QueuedAction action) async {
    final index = sent.length;
    sent.add(action);
    final step = index < steps.length ? steps[index] : null;
    if (step is Exception) throw step;
    return response;
  }
}

class _FakeCapture implements PodCaptureService {
  int calls = 0;

  @override
  Future<CapturedFile?> capturePhoto() async {
    calls += 1;
    return CapturedFile(data: Uint8List.fromList(<int>[1, 2, 3]), bytes: 3);
  }

  @override
  Future<CapturedFile?> storeSignature(Uint8List pngBytes) async => null;

  @override
  Future<void> discard(CapturedFile? file) async {}
}

(RunRepository, PodRepository, OfflineQueue, _RecordingTransport) _stack([
  List<Object?> steps = const <Object?>[],
]) {
  final queue = OfflineQueue.memoryOnly();
  final transport = _RecordingTransport(steps);
  final dispatcher = ActionDispatcher(
    queue: queue,
    sync: OfflineSyncService(queue: queue, transport: transport),
  );
  return (
    RunRepository(
      dio: Dio(),
      dispatcher: dispatcher,
      cache: JsonCache('test'),
    ),
    PodRepository(dispatcher: dispatcher),
    queue,
    transport,
  );
}

void main() {
  group('RunSettings.fromPayload', () {
    test('defaults to 150 m and photo optional when the keys are absent', () {
      final settings = RunSettings.fromPayload(<String, dynamic>{
        'stops': <dynamic>[],
      });
      expect(settings.farFromPinM, 150);
      expect(settings.requireFailedPhoto, isFalse);
      expect(settings, RunSettings.defaults);
    });

    test('reads the top-level keys', () {
      final settings = RunSettings.fromPayload(<String, dynamic>{
        'far_from_pin_m': 200,
        'require_failed_photo': true,
      });
      expect(settings.farFromPinM, 200);
      expect(settings.requireFailedPhoto, isTrue);
    });

    test('also reads them from the action_gate / settings blocks', () {
      expect(
        RunSettings.fromPayload(<String, dynamic>{
          'action_gate': <String, dynamic>{'far_from_pin_m': 90},
          'settings': <String, dynamic>{'require_failed_photo': 1},
        }),
        const RunSettings(farFromPinM: 90, requireFailedPhoto: true),
      );
    });

    test('ignores nonsense values', () {
      final settings = RunSettings.fromPayload(<String, dynamic>{
        'far_from_pin_m': 0,
        'require_failed_photo': 'maybe',
      });
      expect(settings, RunSettings.defaults);
    });
  });

  group('RunStop.pinSource', () {
    test('parsed when present, absent from an older server', () {
      final withSource = RunStop.fromJson(<String, dynamic>{
        ...runStopJson(),
        'pin_source': 'pos_link',
      });
      expect(withSource.pinSource, 'pos_link');
      expect(RunStop.fromJson(withSource.toJson()).pinSource, 'pos_link');
      expect(RunStop.fromJson(runStopJson()).pinSource, isNull);
    });

    test('read from the nested address object (pin_source or geo_source)', () {
      final base = runStopJson(latitude: null, longitude: null);
      final nested = RunStop.fromJson(<String, dynamic>{
        ...base,
        'address': <String, dynamic>{
          'pin_source': 'customer_pin',
          'latitude': 30.1,
          'longitude': 31.2,
        },
      });
      expect(nested.pinSource, 'customer_pin');
      expect(nested.latitude, 30.1);
      final alias = RunStop.fromJson(<String, dynamic>{
        ...base,
        'address': <String, dynamic>{'geo_source': 'pos_link'},
      });
      expect(alias.pinSource, 'pos_link');
    });
  });

  group('offline queue', () {
    test('customer_location_differs rides the queued mark_delivered call',
        () async {
      // Offline: the send fails transiently, so the call stays queued.
      final (runRepo, _, queue, _) = _stack(<Object?>[
        const ApiFailure('offline', statusCode: 503),
      ]);

      final result = await runRepo.markDelivered(
        invoiceId: 'SI-1',
        requestId: 'r1',
        customerLocationDiffers: true,
      );

      expect(result.outcome, DispatchOutcome.queued);
      final queued = (await queue.pending()).single;
      expect(queued.kind, ActionKind.markDelivered);
      expect(queued.payload['customer_location_differs'], true);
    });

    test('the flag is omitted when not raised', () async {
      final (runRepo, _, _, transport) = _stack();
      await runRepo.markDelivered(invoiceId: 'SI-1', requestId: 'r1');
      expect(
        transport.sent.single.payload.containsKey('customer_location_differs'),
        isFalse,
      );
    });

    test('the server answer (location_report) comes back on a sent delivery',
        () async {
      final (runRepo, _, _, transport) = _stack();
      transport.response = <String, dynamic>{
        'success': true,
        'location_report': 'no_fix',
      };
      final result = await runRepo.markDelivered(
        invoiceId: 'SI-1',
        requestId: 'r1',
        customerLocationDiffers: true,
      );
      expect(result.sent, isTrue);
      expect(result.response?['location_report'], 'no_fix');
    });

    test('Failed Attempt proof is queued before mark_failed', () async {
      // Offline for both, so both sit in the queue and we can read replay order.
      final (runRepo, podRepo, queue, _) = _stack(<Object?>[
        const ApiFailure('offline', statusCode: 503),
        const ApiFailure('offline', statusCode: 503),
      ]);

      await podRepo.uploadProof(
        invoiceId: 'SI-1',
        requestId: 'proof-1',
        proofType: ProofType.failedAttempt,
        capturedAt: DateTime.now(),
        file: CapturedFile(data: Uint8List.fromList(<int>[1]), bytes: 1),
        notes: 'CUSTOMER_UNREACHABLE',
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await runRepo.markFailed(
        invoiceId: 'SI-1',
        failureReason: 'CUSTOMER_UNREACHABLE',
      );

      final order = (await queue.pending()).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      expect(order.map((a) => a.kind), <ActionKind>[
        ActionKind.uploadProof,
        ActionKind.markFailed,
      ]);
      expect(order.first.payload['proof_type'], 'Failed Attempt');
    });

    test('FailedDeliveryPhotoRequired is an actionable refusal, not parked',
        () async {
      final (runRepo, _, queue, _) = _stack(<Object?>[
        const ApiFailure(
          'Photo required',
          statusCode: 417,
          excType: ApiFailure.failedPhotoRequired,
        ),
      ]);

      final result = await runRepo.markFailed(
        invoiceId: 'SI-1',
        failureReason: 'CUSTOMER_UNREACHABLE',
      );

      expect(result.refused, isTrue);
      expect(result.failure!.excType, 'FailedDeliveryPhotoRequired');
      expect(await queue.pendingCount(), 0);
    });
  });

  group('failure sheet photo', () {
    final reasons = <FailureReason>[
      const FailureReason(
        name: 'CUSTOMER_UNREACHABLE',
        code: 'CUSTOMER_UNREACHABLE',
        labelEn: 'Unreachable',
        labelAr: 'مش بيرد',
      ),
    ];

    Future<FailureSelection?> openSheet(
      WidgetTester tester, {
      required bool requirePhoto,
      required _FakeCapture capture,
    }) async {
      FailureSelection? picked;
      await pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  picked = await showFailureReasonSheet(
                    context,
                    requirePhoto: requirePhoto,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
        locale: const Locale('en'),
        overrides: <Override>[
          failureReasonsProvider.overrideWith((ref) async => reasons),
          podCaptureServiceProvider.overrideWithValue(capture),
        ],
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return picked;
    }

    bool submitEnabled(WidgetTester tester) {
      final button = find.byKey(const ValueKey<String>('failureSubmitButton'));
      return tester
              .widget<ElevatedButton>(
                find.descendant(
                  of: button,
                  matching: find.byType(ElevatedButton),
                ),
              )
              .onPressed !=
          null;
    }

    testWidgets('required: Submit stays off until a photo is taken',
        (tester) async {
      final capture = _FakeCapture();
      await openSheet(tester, requirePhoto: true, capture: capture);

      await tester.tap(find.text('Unreachable'));
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('failedPhotoRequiredHint')),
        findsOneWidget,
      );
      expect(submitEnabled(tester), isFalse);

      await tester.tap(find.byKey(const ValueKey<String>('failedPhotoButton')));
      await tester.pumpAndSettle();

      expect(capture.calls, 1);
      expect(
        find.byKey(const ValueKey<String>('failedPhotoRequiredHint')),
        findsNothing,
      );
      expect(submitEnabled(tester), isTrue);
    });

    testWidgets('optional: Submit works with no photo', (tester) async {
      final capture = _FakeCapture();
      await openSheet(tester, requirePhoto: false, capture: capture);

      await tester.tap(find.text('Unreachable'));
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('failedPhotoRequiredHint')),
        findsNothing,
      );
      expect(submitEnabled(tester), isTrue);
      expect(capture.calls, 0);
    });
  });

  group('far-from-pin sheet', () {
    Future<bool?> run(WidgetTester tester, String key) async {
      bool? answer;
      var done = false;
      await pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  answer = await showFarFromPinSheet(context, 320);
                  done = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
        locale: const Locale('en'),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('about 320 m'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey<String>(key)));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      return answer;
    }

    testWidgets('"customer is here" resolves true', (tester) async {
      expect(await run(tester, 'pinFarYes'), isTrue);
    });

    testWidgets('"just deliver" resolves false', (tester) async {
      expect(await run(tester, 'pinFarNo'), isFalse);
    });
  });
}
