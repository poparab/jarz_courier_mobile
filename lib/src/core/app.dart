import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/app_update/presentation/app_update_gate.dart';
import '../features/auth/state/auth_notifier.dart';
import '../features/push/data/push_service.dart';
import '../features/run/state/run_notifier.dart';
import '../features/tracking/service/duty_tracking_service.dart';
import 'connectivity/connectivity_service.dart';
import 'localization/app_strings.dart';
import 'localization/locale_notifier.dart';
import 'router.dart';
import 'sync/offline_sync_service.dart';
import 'ui/courier_theme.dart';

class JarzCourierApp extends ConsumerWidget {
  const JarzCourierApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final locale = ref.watch(localeNotifierProvider);

    return MaterialApp.router(
      onGenerateTitle: (context) => AppStrings.of(context).appTitle,
      locale: locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppStrings.delegate,
        // These supply the Arabic Material/Cupertino strings *and* the RTL
        // directionality. Without them the app renders LTR with English tooltips
        // even when the locale is `ar`.
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Ignore the device locale entirely: cheap handsets sold in Egypt often ship
      // set to English, and a courier who cannot read the UI has no way to find the
      // language switch. `ar` unless the courier chooses otherwise.
      localeResolutionCallback: (_, _) => locale,
      theme: CourierTheme.build(),
      // No dark theme. An OLED-black UI is unreadable in direct sun, which is
      // where this app is used.
      themeMode: ThemeMode.light,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      builder: (context, child) {
        return MediaQuery.withClampedTextScaling(
          // Respect the courier's font-size preference, but not so far that the
          // action buttons stop fitting. Many couriers run the system font at 1.3×.
          minScaleFactor: 1,
          maxScaleFactor: 1.4,
          child: AppUpdateGate(
            child: _AuthenticatedServices(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

/// Starts the background services that only make sense once signed in, and stops
/// them again on sign-out.
///
/// Placed in the shell rather than in `main` because a signed-out courier must not
/// have a replay loop hammering endpoints that will 401 — that is how a session
/// gets rate-limited before login even succeeds.
class _AuthenticatedServices extends ConsumerStatefulWidget {
  const _AuthenticatedServices({required this.child});

  final Widget child;

  @override
  ConsumerState<_AuthenticatedServices> createState() =>
      _AuthenticatedServicesState();
}

class _AuthenticatedServicesState
    extends ConsumerState<_AuthenticatedServices> with WidgetsBindingObserver {
  bool _servicesStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_servicesStarted) return;

    // Coming back to the foreground is the single most likely moment for a courier
    // to have regained signal, so sweep the queue and refresh the run rather than
    // waiting for the next timer tick.
    ref.read(offlineSyncServiceProvider).sync();
    ref.read(runProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(authNotifierProvider).isSignedIn;

    if (signedIn && !_servicesStarted) {
      _servicesStarted = true;
      // Deferred to after this frame: starting timers and platform channels inside
      // build is how you get "setState during build" and a plugin call on a
      // half-built tree.
      WidgetsBinding.instance.addPostFrameCallback((_) => _startServices());
    } else if (!signedIn && _servicesStarted) {
      _servicesStarted = false;
      ref.read(offlineSyncServiceProvider).stopPeriodicSync();
    }

    if (signedIn) {
      // Keep these alive for the whole authenticated session.
      ref.watch(connectivityServiceProvider);
      ref.watch(queueSnapshotProvider);
    }

    return widget.child;
  }

  Future<void> _startServices() async {
    if (!mounted) return;

    ref.read(offlineSyncServiceProvider).startPeriodicSync();

    // The isolate port must be initialised in the UI isolate before the foreground
    // service can send it anything. Routed through the service rather than called
    // on the plugin directly: importing `flutter_foreground_task` here would drag
    // `dart:isolate` into the app shell and fail the web build outright.
    ref.read(dutyTrackingServiceProvider).initCommunicationPort();

    // Re-register the FCM token on every launch. A token rotates on the device and
    // a stale one means the courier silently stops receiving assignments — a
    // failure that is completely invisible from the handset.
    final token = await ref.read(pushServiceProvider).initialize(
          onTokenRefresh: (refreshed) => ref
              .read(authNotifierProvider.notifier)
              .refreshPushToken(refreshed),
        );
    if (token != null && mounted) {
      await ref.read(authNotifierProvider.notifier).refreshPushToken(token);
    }
  }
}
