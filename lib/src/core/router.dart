import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/presentation/my_account_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/state/auth_notifier.dart';
import '../features/cash/presentation/cash_screen.dart';
import '../features/cash/presentation/declare_deposit_screen.dart';
import '../features/consent/data/consent_store.dart';
import '../features/consent/presentation/consent_screen.dart';
import '../features/duty/presentation/duty_end_screen.dart';
import '../features/duty/presentation/duty_start_screen.dart';
import '../features/duty/state/duty_notifier.dart';
import '../features/pod/presentation/pod_capture_screen.dart';
import '../features/run/presentation/run_sheet_screen.dart';
import '../features/run/presentation/stop_detail_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/tracking/presentation/tracking_health_screen.dart';
import 'constants/app_routes.dart';
import 'localization/app_strings.dart';
import 'ui/brand_widgets.dart';
import 'ui/status_views.dart';

/// GoRouter with three sequential gates.
///
/// The order is deliberate and each gate is a product requirement, not plumbing:
///
/// 1. **Consent** — PDPL, and the app must not be usable at all before the courier
///    has been told what is tracked and when.
/// 2. **Auth** — phone + PIN, plus this handset bound as the active device.
/// 3. **Duty** — no run sheet without an open shift. This is what makes the consent
///    promise ("only while on duty") structurally true rather than a claim: there is
///    no route to a stop without a duty session.
///
/// Redirects are computed from providers rather than imperative navigation, so the
/// gates cannot be bypassed by a deeplink, a back gesture, or a push notification
/// tap.
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: _RouterRefresh(ref),
    redirect: (context, state) {
      final consent = ref.read(consentAcceptedProvider);
      final auth = ref.read(authNotifierProvider);
      final duty = ref.read(dutyNotifierProvider);

      final location = state.matchedLocation;

      // While anything is still resolving, sit on the splash. Redirecting on
      // half-known state produces a visible flash of the login screen for a
      // courier who is already signed in.
      if (consent.isLoading || auth.status == AuthStatus.unknown) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      // ── Gate 1: consent ────────────────────────────────────────────────
      if (consent.valueOrNull != true) {
        return location == AppRoutes.consent ? null : AppRoutes.consent;
      }

      // ── Gate 2: auth ───────────────────────────────────────────────────
      if (!auth.isSignedIn) {
        return location == AppRoutes.login ? null : AppRoutes.login;
      }

      // Signed in, so the consent and login screens are no longer destinations.
      if (location == AppRoutes.consent ||
          location == AppRoutes.login ||
          location == AppRoutes.splash) {
        return duty.isOpen ? AppRoutes.runSheet : AppRoutes.dutyStart;
      }

      // ── Gate 3: duty ───────────────────────────────────────────────────
      //
      // Only the *run* is duty-scoped. Three groups stay reachable off shift:
      //
      // * health and settings — precisely what a courier needs when the duty gate
      //   has just refused them;
      // * cash and the statement — a courier settles up *after* ending a shift,
      //   and locking them out of their own balance until they clock back on
      //   would be both useless and insulting.
      const alwaysAllowed = <String>{
        AppRoutes.dutyStart,
        AppRoutes.trackingHealth,
        AppRoutes.settings,
        AppRoutes.cash,
        AppRoutes.declareDeposit,
        AppRoutes.account,
      };

      if (!duty.isOpen && !alwaysAllowed.contains(location)) {
        // Do not bounce while duty state is still loading, or a cold start with a
        // cached open shift flashes the start-shift screen.
        return duty.loading ? null : AppRoutes.dutyStart;
      }

      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, _) => const _SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.consent,
        builder: (_, _) => const ConsentScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.dutyStart,
        builder: (_, _) => const DutyStartScreen(),
      ),
      GoRoute(
        path: AppRoutes.dutyEnd,
        builder: (_, _) => const DutyEndScreen(),
      ),
      GoRoute(
        path: AppRoutes.runSheet,
        builder: (_, _) => const RunSheetScreen(),
        routes: <RouteBase>[
          GoRoute(
            // Relative to /run — ':id' is the Sales Invoice name.
            path: ':id',
            builder: (_, state) => StopDetailScreen(
              invoiceId: state.pathParameters['id'] ?? '',
            ),
            routes: <RouteBase>[
              GoRoute(
                path: 'pod',
                builder: (_, state) => PodCaptureScreen(
                  invoiceId: state.pathParameters['id'] ?? '',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.cash,
        builder: (_, _) => const CashScreen(),
        routes: <RouteBase>[
          GoRoute(
            path: 'declare',
            builder: (_, _) => const DeclareDepositScreen(),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.account,
        builder: (_, _) => const MyAccountScreen(),
      ),
      GoRoute(
        path: AppRoutes.trackingHealth,
        builder: (_, _) => const TrackingHealthScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
      ),
    ],
  );
});

/// Bridges the three gate providers into something GoRouter will listen to.
///
/// Without this, a redirect is only recomputed on an explicit navigation — so
/// signing out from Settings would leave the courier looking at Settings, and
/// ending a shift would leave the run sheet on screen.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(consentAcceptedProvider, (_, _) => notifyListeners());
    ref.listen(authNotifierProvider, (_, _) => notifyListeners());
    ref.listen(dutyNotifierProvider, (_, _) => notifyListeners());
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    // Continues the native splash (logo on white) so a cold start reads as one
    // branded moment rather than a white flash and then a spinner.
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const JarzLogo(size: 128, elevated: false),
            const SizedBox(height: 28),
            LoadingView(message: AppStrings.of(context).commonLoading),
          ],
        ),
      ),
    );
  }
}
