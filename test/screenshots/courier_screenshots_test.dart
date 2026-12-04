// Screenshot harness for the courier app's main screens.
//
// Pumps each screen with fake data at phone size (390 x 844) in Arabic (RTL)
// and English and writes PNGs, so the look can be reviewed without a device.
// Skipped unless COURIER_SHOTS_DIR is set, so a plain `flutter test` stays fast
// and writes nothing:
//
//   COURIER_SHOTS_DIR=C:/path/to/shots flutter test test/screenshots
//
// The fakes are inert: screens read state at build time and only call notifier
// methods from tap handlers, which never run to completion here.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/connectivity/connectivity_service.dart';
import 'package:jarz_courier/src/core/device/device_identity.dart';
import 'package:jarz_courier/src/core/localization/app_strings.dart';
import 'package:jarz_courier/src/core/localization/locale_notifier.dart';
import 'package:jarz_courier/src/core/offline/offline_queue.dart';
import 'package:jarz_courier/src/core/sync/offline_sync_service.dart';
import 'package:jarz_courier/src/core/ui/courier_theme.dart';
import 'package:jarz_courier/src/features/account/data/models/courier_statement.dart';
import 'package:jarz_courier/src/features/account/presentation/my_account_screen.dart';
import 'package:jarz_courier/src/features/account/state/statement_notifier.dart';
import 'package:jarz_courier/src/features/auth/data/models/courier_profile.dart';
import 'package:jarz_courier/src/features/auth/presentation/login_screen.dart';
import 'package:jarz_courier/src/features/auth/state/auth_notifier.dart';
import 'package:jarz_courier/src/features/cash/presentation/cash_screen.dart';
import 'package:jarz_courier/src/features/consent/data/consent_store.dart';
import 'package:jarz_courier/src/features/consent/presentation/consent_screen.dart';
import 'package:jarz_courier/src/features/duty/data/models/duty_session.dart';
import 'package:jarz_courier/src/features/duty/presentation/duty_end_screen.dart';
import 'package:jarz_courier/src/features/duty/presentation/duty_start_screen.dart';
import 'package:jarz_courier/src/features/duty/state/duty_notifier.dart';
import 'package:jarz_courier/src/features/run/data/models/action_gate.dart';
import 'package:jarz_courier/src/features/run/data/models/run_stop.dart';
import 'package:jarz_courier/src/features/run/presentation/run_sheet_screen.dart';
import 'package:jarz_courier/src/features/run/presentation/stop_detail_screen.dart';
import 'package:jarz_courier/src/features/run/presentation/widgets/courier_status_bar.dart';
import 'package:jarz_courier/src/features/run/presentation/widgets/location_gate_banner.dart';
import 'package:jarz_courier/src/features/run/state/run_notifier.dart';
import 'package:jarz_courier/src/features/settings/presentation/settings_screen.dart';
import 'package:jarz_courier/src/features/tracking/data/iphone_setup_repository.dart';
import 'package:jarz_courier/src/features/tracking/health/tracking_health.dart';
import 'package:jarz_courier/src/features/tracking/presentation/tracking_health_screen.dart';
import 'package:jarz_courier/src/features/tracking/service/duty_tracking_service.dart';
import 'package:jarz_courier/src/features/tracking/state/tracking_notifier.dart';

import '../helpers/fixtures.dart';

final String? _outDir = Platform.environment['COURIER_SHOTS_DIR'];

const Size _phone = Size(390, 844);
const double _dpr = 2;
final GlobalKey _boundaryKey = GlobalKey();

// ── Fonts ───────────────────────────────────────────────────────────────────

/// `flutter test` ships no fonts, so text renders as boxes without this.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final sep = Platform.pathSeparator;
  final sdk = '$root${sep}bin${sep}cache${sep}artifacts${sep}material_fonts';

  Future<void> load(String family, List<String> paths) async {
    final present = paths.where((p) => File(p).existsSync()).toList();
    if (present.isEmpty) return;
    final loader = FontLoader(family);
    for (final path in present) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('Tajawal', <String>[
    'assets/fonts/Tajawal-Regular.ttf',
    'assets/fonts/Tajawal-Bold.ttf',
  ]);
  await load('Roboto', <String>[
    '$sdk${sep}roboto-regular.ttf',
    '$sdk${sep}roboto-bold.ttf',
  ]);
  await load('MaterialIcons', <String>['$sdk${sep}materialicons-regular.otf']);
}

// ── Fakes ───────────────────────────────────────────────────────────────────

class _FakeAuth extends StateNotifier<AuthState> implements AuthNotifier {
  _FakeAuth(super.state);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeDuty extends StateNotifier<DutyState> implements DutyNotifier {
  _FakeDuty(super.state, {this.fakeSummary});
  final DutySummary? fakeSummary;
  @override
  Future<DutySummary?> summary() async => fakeSummary;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeLocale extends StateNotifier<Locale> implements LocaleNotifier {
  _FakeLocale(super.state);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeRun extends RunNotifier {
  _FakeRun(this.stops, {this.hang = false});
  final List<RunStop> stops;
  final bool hang;
  @override
  Future<List<RunStop>> build() =>
      hang ? Completer<List<RunStop>>().future : Future.value(stops);
}

class _FakeStatement extends StatementNotifier {
  @override
  Future<CourierStatement> build() async => statement();
}

class _FakeTracking implements DutyTrackingService {
  _FakeTracking({this.foreground = true});
  final bool foreground;
  @override
  bool get supportsForegroundService => foreground;
  @override
  Future<bool> get isRunning async => true;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeConsentStore implements ConsentStore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

// ── Data ────────────────────────────────────────────────────────────────────

const _profile = CourierProfile(
  user: 'courier@jarz.test',
  partyType: 'Employee',
  party: 'HR-EMP-0007',
  courierName: 'Mahmoud Adel',
  branch: 'Heliopolis',
  phone: '01012345678',
  deviceBound: true,
);

final _duty = DutySession(
  name: 'DUTY-0001',
  status: 'Open',
  branch: 'Heliopolis',
  startTime: DateTime(2026, 12, 4, 9, 30),
  openingFloat: 200,
);

List<RunStop> _stops() => <RunStop>[
      RunStop.fromJson(runStopJson(
        invoiceId: 'SI-1',
        displayId: '16834',
        customer: 'Ahmed Mahmoud',
        sequence: 1,
        amount: 250,
      )),
      RunStop.fromJson(runStopJson(
        invoiceId: 'SI-2',
        displayId: '16841',
        customer: 'سارة حسن',
        sequence: 2,
        isPaid: true,
        arrivedAt: '2026-12-04T11:05:00',
      )),
      RunStop.fromJson(runStopJson(
        invoiceId: 'SI-3',
        displayId: '16852',
        customer: 'Omar Khaled',
        sequence: 3,
        amount: 1250.5,
        attemptNo: 2,
        failureReason: 'NO_ANSWER',
      )),
      RunStop.fromJson(runStopJson(
        invoiceId: 'SI-4',
        displayId: '16860',
        customer: 'منى إبراهيم عبد الرحمن',
        sequence: 4,
        amount: 480,
      )),
      RunStop.fromJson(runStopJson(
        invoiceId: 'SI-5',
        displayId: '16801',
        customer: 'Youssef Ali',
        sequence: 5,
        amount: 320,
        deliveredAt: '2026-12-04T10:15:00',
      )),
    ];

TrackingHealth _health({bool healthy = true}) => TrackingHealth(
      manufacturer: 'Xiaomi',
      lastPingAt: DateTime.now().subtract(const Duration(minutes: 2)),
      queueDepth: 0,
      checks: <HealthCheck>[
        HealthCheck(
          id: HealthCheckId.locationPermission,
          ok: healthy,
          severity: HealthSeverity.blocker,
          fix: HealthFixAction.requestLocationPermission,
        ),
        const HealthCheck(
          id: HealthCheckId.locationServices,
          ok: true,
          severity: HealthSeverity.blocker,
        ),
        HealthCheck(
          id: HealthCheckId.batteryExemption,
          ok: healthy,
          severity: HealthSeverity.warning,
          fix: HealthFixAction.requestBatteryExemption,
        ),
        const HealthCheck(
          id: HealthCheckId.lastPing,
          ok: true,
          severity: HealthSeverity.warning,
        ),
      ],
    );

List<Override> _base(
  String lang, {
  List<RunStop>? stops,
  bool runLoading = false,
  bool dutyOpen = true,
  DutySummary? summary,
  TrackingHealth? health,
  bool foreground = true,
}) {
  return <Override>[
    localeNotifierProvider.overrideWith((ref) => _FakeLocale(Locale(lang))),
    authNotifierProvider.overrideWith(
      (ref) => _FakeAuth(
        const AuthState(status: AuthStatus.signedIn, profile: _profile),
      ),
    ),
    lastPhoneProvider.overrideWith((ref) async => '01012345678'),
    dutyNotifierProvider.overrideWith(
      (ref) => _FakeDuty(
        DutyState(duty: dutyOpen ? _duty : null, loading: false),
        fakeSummary: summary,
      ),
    ),
    runProvider.overrideWith(
      () => _FakeRun(stops ?? _stops(), hang: runLoading),
    ),
    statementProvider.overrideWith(_FakeStatement.new),
    isOnlineProvider.overrideWith((ref) => Stream<bool>.value(true)),
    queueSnapshotProvider.overrideWith(
      (ref) => Stream<QueueSnapshot>.value(const QueueSnapshot()),
    ),
    actionGateProvider.overrideWithValue(ActionGate.disabled),
    lastFixReaderProvider.overrideWithValue(() async => DateTime.now()),
    dutyTrackingServiceProvider.overrideWithValue(
      _FakeTracking(foreground: foreground),
    ),
    statusTrackingRunningProvider.overrideWith((ref) async => true),
    trackingHealthProvider.overrideWith((ref) async => health ?? _health()),
    offlineQueueProvider.overrideWithValue(OfflineQueue.memoryOnly()),
    deviceIdentityProvider.overrideWith(
      (ref) async => const DeviceIdentity(
        deviceId: '8f2c1a9e-4b7d-4e21-9c3a-1f0e5d6b7a88',
        deviceModel: 'Xiaomi Redmi 12',
        osVersion: 'Android 14 (SDK 34)',
        appVersion: '1.1.0+2',
        manufacturer: 'Xiaomi',
      ),
    ),
    consentStoreProvider.overrideWithValue(_FakeConsentStore()),
    failureReasonsProvider.overrideWith(
      (ref) async => const <FailureReason>[
        FailureReason(
          name: 'NO_ANSWER',
          code: 'NO_ANSWER',
          labelEn: 'Customer not answering',
          labelAr: 'العميل مش بيرد',
        ),
        FailureReason(
          name: 'WRONG_ADDRESS',
          code: 'WRONG_ADDRESS',
          labelEn: 'Wrong address',
          labelAr: 'العنوان غلط',
        ),
        FailureReason(
          name: 'REFUSED',
          code: 'REFUSED',
          labelEn: 'Customer refused the order',
          labelAr: 'العميل رفض الأوردر',
        ),
      ],
    ),
    owntracksSetupProvider.overrideWith(
      (ref) async => const OwnTracksSetup(
        inlineUrl: 'owntracks:///config?inline=abc',
        appStoreUrl: 'https://apps.apple.com/app/owntracks/id692424691',
        ingestUrl: 'https://erp.example/courier/ingest',
        trackerId: 'MA',
      ),
    ),
    trackingStatusProvider.overrideWith(
      (ref) async => const TrackingStatus(
        lastPositionAgeSec: 42,
        deviceMode: TrackingStatus.modeMove,
        desiredMode: TrackingStatus.modeMove,
        openStops: 3,
        pinnedStops: 1,
        dutyOpen: true,
      ),
    ),
  ];
}

// ── Harness ─────────────────────────────────────────────────────────────────

Future<void> _shoot(
  WidgetTester tester,
  String lang,
  String name,
  Widget screen, {
  required List<Override> overrides,
  Future<void> Function(WidgetTester tester)? interact,
}) async {
  tester.view.physicalSize = _phone * _dpr;
  tester.view.devicePixelRatio = _dpr;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    RepaintBoundary(
      key: _boundaryKey,
      child: ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(lang),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object>>[
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: CourierTheme.build(fontFamilyFallback: const <String>['Roboto']),
          home: screen,
        ),
      ),
    ),
  );

  // Let assets (the logo) and fake futures resolve on the real event loop,
  // then draw. Bounded pumps: a skeleton pulse or a map would never settle.
  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  await settle();
  if (interact != null) {
    await interact(tester);
    await settle();
    await tester.pump(const Duration(milliseconds: 400));
  }

  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundaryKey),
  );
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: _dpr));
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  final file = File('$_outDir${Platform.pathSeparator}${name}_$lang.png');
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes!.buffer.asUint8List());

  // Unmount so periodic timers (status bar, gate banner) are cancelled.
  await tester.pumpWidget(const SizedBox.shrink());
}

void main() {
  final skip = _outDir == null || _outDir!.isEmpty;

  setUpAll(() async {
    if (!skip) await _loadFonts();
  });

  for (final lang in const <String>['ar', 'en']) {
    group('shots $lang', () {
      testWidgets('login', skip: skip, (tester) async {
        await _shoot(tester, lang, '01_login', const LoginScreen(),
            overrides: _base(lang));
      });

      testWidgets('consent', skip: skip, (tester) async {
        await _shoot(tester, lang, '02_consent', const ConsentScreen(),
            overrides: _base(lang));
      });

      testWidgets('duty start', skip: skip, (tester) async {
        await _shoot(tester, lang, '03_duty_start', const DutyStartScreen(),
            overrides: _base(lang, dutyOpen: false));
      });

      testWidgets('duty start blocked', skip: skip, (tester) async {
        await _shoot(
          tester,
          lang,
          '04_duty_start_blocked',
          const DutyStartScreen(),
          overrides:
              _base(lang, dutyOpen: false, health: _health(healthy: false)),
        );
      });

      testWidgets('run sheet', skip: skip, (tester) async {
        await _shoot(tester, lang, '05_run_sheet', const RunSheetScreen(),
            overrides: _base(lang));
      });

      testWidgets('run sheet loading', skip: skip, (tester) async {
        await _shoot(tester, lang, '06_run_loading', const RunSheetScreen(),
            overrides: _base(lang, runLoading: true));
      });

      testWidgets('run sheet empty', skip: skip, (tester) async {
        await _shoot(tester, lang, '07_run_empty', const RunSheetScreen(),
            overrides: _base(lang, stops: const <RunStop>[]));
      });

      testWidgets('stop detail', skip: skip, (tester) async {
        await _shoot(
          tester,
          lang,
          '08_stop_detail',
          const StopDetailScreen(invoiceId: 'SI-4'),
          overrides: _base(lang),
        );
      });

      testWidgets('stop detail actions', skip: skip, (tester) async {
        // Scrolled to the bottom so the items, notes and amount show.
        await _shoot(
          tester,
          lang,
          '09_stop_detail_scrolled',
          const StopDetailScreen(invoiceId: 'SI-1'),
          overrides: _base(lang),
          interact: (tester) async {
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -600),
            );
          },
        );
      });

      testWidgets('stop with live leg', skip: skip, (tester) async {
        final leg = RunStop.fromJson(<String, dynamic>{
          ...runStopJson(
            invoiceId: 'SI-9',
            displayId: '16870',
            customer: 'Karim Fathy',
            sequence: 6,
            amount: 610,
          ),
          'leg_started_at': '2026-12-04T11:40:00',
        });
        await _shoot(
          tester,
          lang,
          '09b_stop_leg_open',
          const StopDetailScreen(invoiceId: 'SI-9'),
          overrides: _base(lang, stops: <RunStop>[..._stops(), leg]),
        );
      });

      testWidgets('arrived confirm', skip: skip, (tester) async {
        final s = AppStrings.forLocale(Locale(lang));
        await _shoot(
          tester,
          lang,
          '10_confirm_arrived',
          const StopDetailScreen(invoiceId: 'SI-1'),
          overrides: _base(lang),
          interact: (tester) async {
            await tester.tap(find.text(s.stopArrived));
          },
        );
      });

      testWidgets('failure reasons', skip: skip, (tester) async {
        final s = AppStrings.forLocale(Locale(lang));
        await _shoot(
          tester,
          lang,
          '11_failure_reasons',
          const StopDetailScreen(invoiceId: 'SI-1'),
          overrides: _base(lang),
          interact: (tester) async {
            await tester.tap(find.text(s.stopFailed));
          },
        );
      });

      testWidgets('duty end', skip: skip, (tester) async {
        await _shoot(
          tester,
          lang,
          '12_duty_end',
          const DutyEndScreen(),
          overrides: _base(
            lang,
            summary: const DutySummary(
              stopsTotal: 5,
              stopsDelivered: 3,
              stopsFailed: 1,
              expectedCash: 1450,
              declaredCash: 500,
              openingFloat: 200,
            ),
          ),
        );
      });

      testWidgets('cash', skip: skip, (tester) async {
        await _shoot(tester, lang, '13_cash', const CashScreen(),
            overrides: _base(lang));
      });

      testWidgets('account', skip: skip, (tester) async {
        await _shoot(tester, lang, '14_account', const MyAccountScreen(),
            overrides: _base(lang));
      });

      testWidgets('settings', skip: skip, (tester) async {
        await _shoot(tester, lang, '15_settings', const SettingsScreen(),
            overrides: _base(lang));
      });

      testWidgets('tracking health', skip: skip, (tester) async {
        await _shoot(
          tester,
          lang,
          '16_health',
          const TrackingHealthScreen(),
          overrides: _base(lang, health: _health(healthy: false)),
        );
      });

      testWidgets('tracking health iphone', skip: skip, (tester) async {
        await _shoot(
          tester,
          lang,
          '17_health_iphone',
          const TrackingHealthScreen(),
          overrides: _base(lang, foreground: false),
        );
      });
    });
  }
}
