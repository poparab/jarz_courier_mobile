import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/env/app_build_identity.dart';
import '../../../core/network/app_upgrade_signal.dart';
import '../data/app_update_service.dart';

/// Resume checks are throttled to this. Start and "Check again" always ask.
const kAppUpdateResumeThrottle = Duration(minutes: 10);

/// Injectable so tests can supply a build number without a device.
final appBuildIdentityLoaderProvider = Provider<AppBuildIdentityLoader>(
  (ref) => loadAppBuildIdentity,
);

/// Injectable clock for the throttle.
final appUpdateClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final appBuildIdentityProvider = FutureProvider<AppBuildIdentity>((ref) {
  return ref.watch(appBuildIdentityLoaderProvider)();
});

class AppUpdateNotifier extends AsyncNotifier<AppUpdateRequirement> {
  bool _inFlight = false;
  DateTime? _lastCheck;

  @override
  Future<AppUpdateRequirement> build() async {
    AppUpgradeSignal.instance.refusal.addListener(_onRefusal);
    ref.onDispose(() {
      AppUpgradeSignal.instance.refusal.removeListener(_onRefusal);
    });
    return _resolve();
  }

  Future<void> _onRefusal() async {
    final refusal = AppUpgradeSignal.instance.refusal.value;
    if (refusal == null) return;
    // Web and iOS are never blocked, whatever a stray 426 says.
    final identity = await _identityOrNull();
    if (identity == null || !identity.isGatable) return;
    state = AsyncData(_fromRefusal(refusal));
  }

  /// Re-asks the server.
  ///
  /// [force] false is the throttled resume path: skipped when the last answer
  /// is under [kAppUpdateResumeThrottle] old, unless the device is currently
  /// blocked (a blocked courier who just installed or fixed something should
  /// not wait ten minutes). Never flips to loading, so a blocked device does
  /// not flash its barrier away mid-check.
  ///
  /// Drops a latched 426 first so the answer comes from the server and not
  /// from history; that is what lets an admin undo a floor set too high.
  Future<void> recheck({bool force = true}) async {
    if (_inFlight) return;
    final blocked = state.valueOrNull?.updateRequired ?? false;
    final last = _lastCheck;
    if (!force &&
        !blocked &&
        last != null &&
        ref.read(appUpdateClockProvider)().difference(last) <
            kAppUpdateResumeThrottle) {
      return;
    }
    _inFlight = true;
    try {
      AppUpgradeSignal.instance.clear();
      state = AsyncData(await _resolve());
    } catch (error, stackTrace) {
      // Keep the last answer: a transient outage must not drop a barrier that
      // was positively raised.
      ErrorReporter.instance.capture(
        source: 'AppUpdate.recheck',
        summary: 'App update check failed; keeping the last known answer',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _inFlight = false;
    }
  }

  Future<AppBuildIdentity?> _identityOrNull() async {
    try {
      return await ref.read(appBuildIdentityProvider.future);
    } catch (_) {
      return null;
    }
  }

  Future<AppUpdateRequirement> _resolve() async {
    _lastCheck = ref.read(appUpdateClockProvider)();

    final identity = await _identityOrNull();
    // No readable identity, or web/iOS: nothing to compare. Carry on.
    if (identity == null || !identity.isGatable) {
      return AppUpdateRequirement.none;
    }

    final refusal = AppUpgradeSignal.instance.refusal.value;
    if (refusal != null) return _fromRefusal(refusal);

    return ref
        .read(appUpdateServiceProvider)
        .fetchRequirement(
          platform: identity.platform,
          buildNumber: identity.buildNumber,
        );
  }

  AppUpdateRequirement _fromRefusal(AppUpgradeRefusal refusal) {
    return AppUpdateRequirement(
      updateRequired: true,
      updateAvailable: true,
      minimumBuild: refusal.minimumBuild,
      latestBuild: refusal.minimumBuild,
      downloadUrl: refusal.downloadUrl,
      message: refusal.message,
    );
  }
}

final appUpdateProvider =
    AsyncNotifierProvider<AppUpdateNotifier, AppUpdateRequirement>(
      AppUpdateNotifier.new,
    );

/// True only when the server has positively said this build may not run.
/// Loading and error both resolve to "not blocked".
final appUpdateBlockedProvider = Provider<bool>((ref) {
  return ref.watch(appUpdateProvider).valueOrNull?.updateRequired ?? false;
});
