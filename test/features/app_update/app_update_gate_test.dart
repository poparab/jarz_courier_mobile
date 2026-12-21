import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/env/app_build_identity.dart';
import 'package:jarz_courier/src/core/network/app_upgrade_signal.dart';
import 'package:jarz_courier/src/features/app_update/data/app_update_service.dart';
import 'package:jarz_courier/src/features/app_update/presentation/app_update_gate.dart';
import 'package:jarz_courier/src/features/app_update/state/app_update_provider.dart';

import '../../helpers/pump_app.dart';

const _android = AppBuildIdentity(
  platform: 'android',
  buildNumber: 104,
  version: '1.3.0+104',
);

/// A server whose answer the test can change between checks.
class _FakeService extends AppUpdateService {
  _FakeService(this.answer) : super(Dio());

  AppUpdateRequirement answer;
  int calls = 0;
  String? lastPlatform;
  int? lastBuild;

  @override
  Future<AppUpdateRequirement> fetchRequirement({
    required String platform,
    required int? buildNumber,
  }) async {
    calls++;
    lastPlatform = platform;
    lastBuild = buildNumber;
    return answer;
  }
}

const _blocking = AppUpdateRequirement(
  updateRequired: true,
  updateAvailable: true,
  minimumBuild: 110,
  latestBuild: 110,
  downloadUrl: 'https://erp.example/courier/download/',
  message: '',
);

Future<_FakeService> _pumpGate(
  WidgetTester tester, {
  required AppUpdateRequirement answer,
  AppBuildIdentity identity = _android,
  Locale locale = const Locale('ar'),
  DateTime Function()? clock,
}) async {
  final service = _FakeService(answer);
  await pumpApp(
    tester,
    const AppUpdateGate(child: Scaffold(body: Text('APP-CONTENT'))),
    locale: locale,
    overrides: <Override>[
      appBuildIdentityLoaderProvider.overrideWithValue(() async => identity),
      appUpdateServiceProvider.overrideWithValue(service),
      if (clock != null) appUpdateClockProvider.overrideWithValue(clock),
    ],
  );
  // Let the start-up check resolve.
  await tester.pump();
  await tester.pump();
  return service;
}

void main() {
  tearDown(AppUpgradeSignal.instance.clear);

  testWidgets('an unblocked build just shows the app', (tester) async {
    final service = await _pumpGate(tester, answer: AppUpdateRequirement.none);

    expect(find.text('APP-CONTENT'), findsOneWidget);
    expect(find.text('لازم تحدّث التطبيق'), findsNothing);
    expect(service.calls, 1);
    expect(service.lastPlatform, 'android');
    expect(service.lastBuild, 104);
  });

  testWidgets('update_required raises the Arabic blocking page', (
    tester,
  ) async {
    await _pumpGate(tester, answer: _blocking);

    expect(find.text('لازم تحدّث التطبيق'), findsOneWidget);
    expect(find.text('نزّل التحديث'), findsOneWidget);
    expect(find.text('اتأكد تاني'), findsOneWidget);
    expect(find.textContaining('104'), findsOneWidget);
    expect(find.textContaining('110'), findsOneWidget);
    // The app stays mounted underneath but is hidden from the user.
    expect(find.text('APP-CONTENT'), findsNothing);
    expect(find.text('APP-CONTENT', skipOffstage: false), findsOneWidget);
  });

  testWidgets('English locale shows the English page', (tester) async {
    await _pumpGate(tester, answer: _blocking, locale: const Locale('en'));

    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Download update'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
  });

  testWidgets('a server message replaces the generic body', (tester) async {
    await _pumpGate(
      tester,
      locale: const Locale('en'),
      answer: const AppUpdateRequirement(
        updateRequired: true,
        updateAvailable: true,
        minimumBuild: 110,
        latestBuild: 110,
        downloadUrl: '',
        message: 'Security fix, update now',
      ),
    );

    expect(find.text('Security fix, update now'), findsOneWidget);
  });

  testWidgets('Check again lifts the block once the server allows the build', (
    tester,
  ) async {
    final service = await _pumpGate(
      tester,
      answer: _blocking,
      locale: const Locale('en'),
    );
    expect(find.text('Update required'), findsOneWidget);

    service.answer = AppUpdateRequirement.none;
    await tester.tap(find.text('Check again'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Update required'), findsNothing);
    expect(find.text('APP-CONTENT'), findsOneWidget);
  });

  testWidgets('any 426 from any call raises the same page', (tester) async {
    await _pumpGate(
      tester,
      answer: AppUpdateRequirement.none,
      locale: const Locale('en'),
    );
    expect(find.text('APP-CONTENT'), findsOneWidget);

    AppUpgradeSignal.instance.report(
      const AppUpgradeRefusal(
        minimumBuild: 150,
        downloadUrl: 'https://erp.example/courier/download/',
        message: '',
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Update required'), findsOneWidget);
    expect(find.textContaining('150'), findsOneWidget);
  });

  testWidgets('web is never blocked, even by a 426', (tester) async {
    // Safari on an iPhone reports `web`, so the iPhone web build is covered too.
    for (final platform in <String>['web']) {
      final service = await _pumpGate(
        tester,
        answer: _blocking,
        identity: AppBuildIdentity(
          platform: platform,
          buildNumber: 104,
          version: '1.3.0+104',
        ),
      );
      AppUpgradeSignal.instance.report(
        const AppUpgradeRefusal(
          minimumBuild: 150,
          downloadUrl: '',
          message: '',
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('APP-CONTENT'), findsOneWidget, reason: platform);
      expect(service.calls, 0, reason: '$platform must not even ask');
      AppUpgradeSignal.instance.clear();
    }
  });

  testWidgets('the native iPhone app is gated like Android', (tester) async {
    final service = await _pumpGate(
      tester,
      answer: _blocking,
      identity: const AppBuildIdentity(
        platform: 'ios',
        buildNumber: 104,
        version: '1.3.0+104',
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(service.calls, greaterThan(0));
    expect(find.text('APP-CONTENT'), findsNothing);
  });

  testWidgets('an unreadable build lets the user in', (tester) async {
    final service = _FakeService(_blocking);
    await pumpApp(
      tester,
      const AppUpdateGate(child: Scaffold(body: Text('APP-CONTENT'))),
      overrides: <Override>[
        appBuildIdentityLoaderProvider.overrideWithValue(
          () async => throw StateError('no plugin'),
        ),
        appUpdateServiceProvider.overrideWithValue(service),
      ],
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('APP-CONTENT'), findsOneWidget);
    expect(service.calls, 0);
  });

  testWidgets('resume checks are throttled to once per 10 minutes', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 10, 9);
    final service = await _pumpGate(
      tester,
      answer: AppUpdateRequirement.none,
      clock: () => now,
    );
    expect(service.calls, 1);

    Future<void> resume() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
    }

    now = now.add(const Duration(minutes: 3));
    await resume();
    expect(service.calls, 1, reason: 'inside the throttle window');

    now = now.add(const Duration(minutes: 8));
    await resume();
    expect(service.calls, 2, reason: 'past the throttle window');
  });
}
