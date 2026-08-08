import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/sync/offline_sync_service.dart';
import '../data/oem_autostart.dart';
import '../health/tracking_health.dart';
import '../service/duty_tracking_service.dart';

/// Whether a duty session is currently open.
///
/// Injected as a plain provider so the health checker can be exercised in tests
/// without dragging in the whole duty feature, and so the two features do not
/// import each other.
final dutyOpenForHealthProvider = StateProvider<bool>((ref) => false);

/// Runs the diagnosis on demand.
///
/// A `FutureProvider` rather than a stream: every check is a one-shot platform
/// query, and re-running them on a timer would ask Android for the battery
/// exemption state several times a second while the screen is open.
final trackingHealthProvider = FutureProvider<TrackingHealth>((ref) async {
  final dutyOpen = ref.watch(dutyOpenForHealthProvider);
  // Recompute when the queue changes, so the queue row is never stale.
  ref.watch(queueSnapshotProvider);
  return ref.watch(trackingHealthCheckerProvider).diagnose(dutyOpen: dutyOpen);
});

final trackingServiceRunningProvider = FutureProvider<bool>((ref) {
  return ref.watch(dutyTrackingServiceProvider).isRunning;
});

/// Applies a [HealthFixAction].
///
/// Each fix either changes something or reports that it could not — a fix button
/// that silently does nothing is worse than no button, because the courier
/// concludes the app is lying and stops reading the screen.
class HealthFixer {
  HealthFixer(this._ref);

  final Ref _ref;

  Future<bool> apply(HealthFixAction action, {String manufacturer = ''}) async {
    try {
      switch (action) {
        case HealthFixAction.none:
          return false;

        case HealthFixAction.requestLocationPermission:
          // Deliberately `requestPermission`, which on Android asks for
          // while-in-use only. Nothing in this app ever asks for
          // ACCESS_BACKGROUND_LOCATION.
          final result = await Geolocator.requestPermission();
          return result == LocationPermission.whileInUse ||
              result == LocationPermission.always;

        case HealthFixAction.openLocationSettings:
          return Geolocator.openLocationSettings();

        case HealthFixAction.requestNotificationPermission:
          final permission = await _ref
              .read(dutyTrackingServiceProvider)
              .requestNotificationPermission();
          return permission.name == 'granted';

        case HealthFixAction.requestBatteryExemption:
          return _ref
              .read(dutyTrackingServiceProvider)
              .requestBatteryExemption();

        case HealthFixAction.openOemAutostart:
          // Anything other than `failed` counts as success: landing on this
          // app's settings entry is a usable destination, and on Samsung it is
          // the better one, since One UI's background-usage list only contains
          // apps the system has already classified — a new install is simply not
          // in it, which is the "I can't find the app in the list" dead end.
          final result = await OemAutostart.openFor(manufacturer);
          return result != OemAutostartResult.failed;

        case HealthFixAction.openAppSettings:
          return Geolocator.openAppSettings();

        case HealthFixAction.flushQueue:
          await _ref.read(offlineSyncServiceProvider).sync();
          _ref.read(dutyTrackingServiceProvider).requestFlush();
          return true;
      }
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'HealthFixer',
        summary: 'Fix action ${action.name} failed',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    } finally {
      _ref.invalidate(trackingHealthProvider);
    }
  }
}

final healthFixerProvider = Provider<HealthFixer>(HealthFixer.new);
