import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/constants/tracking_config.dart';
import '../../../core/device/device_identity.dart';
import '../../../core/offline/offline_queue.dart';
import '../../../core/platform/native_platform.dart';
import '../data/oem_autostart.dart';
import '../data/ping_buffer.dart';
import '../data/tracking_diagnostics.dart';
import '../service/duty_tracking_service.dart';

/// Which diagnostic a row represents. The UI maps these to localised labels; the
/// enum never carries display text.
enum HealthCheckId {
  locationPermission,
  locationServices,
  notificationPermission,
  batteryExemption,
  oemAutostart,
  lastPing,
  queueDepth,
  storage,
}

enum HealthSeverity {
  /// Tracking cannot work. Blocks starting a duty session.
  blocker,

  /// Tracking works now but will probably die. Does not block.
  warning,

  /// Informational.
  info,
}

/// What can be done about a failing check.
enum HealthFixAction {
  none,
  requestLocationPermission,
  openLocationSettings,
  requestNotificationPermission,
  requestBatteryExemption,
  openOemAutostart,
  openAppSettings,
  flushQueue,
}

@immutable
class HealthCheck {
  const HealthCheck({
    required this.id,
    required this.ok,
    required this.severity,
    this.fix = HealthFixAction.none,
    this.detail,
  });

  final HealthCheckId id;
  final bool ok;
  final HealthSeverity severity;
  final HealthFixAction fix;

  /// Extra English detail for the log. The UI renders its own localised text.
  final String? detail;

  bool get blocksDuty => !ok && severity == HealthSeverity.blocker;
}

@immutable
class TrackingHealth {
  const TrackingHealth({
    required this.checks,
    required this.manufacturer,
    this.lastPingAt,
    this.queueDepth = 0,
    this.bufferDepth = 0,
  });

  final List<HealthCheck> checks;
  final String manufacturer;
  final DateTime? lastPingAt;
  final int queueDepth;
  final int bufferDepth;

  static const TrackingHealth unknown = TrackingHealth(
    checks: <HealthCheck>[],
    manufacturer: '',
  );

  List<HealthCheck> get problems => checks.where((c) => !c.ok).toList();

  List<HealthCheck> get blockers => checks.where((c) => c.blocksDuty).toList();

  bool get isHealthy => problems.isEmpty;

  /// The duty gate. C2 says a courier cannot start a shift when tracking is
  /// broken — but only for the checks that genuinely break it. Blocking on a
  /// battery-optimisation warning would strand a whole fleet on the first OEM
  /// firmware update that changes a settings path.
  bool get canStartDuty => blockers.isEmpty;

  HealthCheck? checkFor(HealthCheckId id) =>
      checks.where((c) => c.id == id).firstOrNull;
}

/// Runs the diagnosis.
///
/// The reason this exists at all: a courier cannot debug a foreground service. The
/// failure modes — a revoked permission, a battery optimiser, an OEM app killer,
/// a stale ping — are all invisible from the run sheet, and the symptom is always
/// "the app is broken". So the app diagnoses itself and says, in Arabic, exactly
/// which switch to flip.
class TrackingHealthChecker {
  TrackingHealthChecker({
    required OfflineQueue queue,
    required PingBuffer buffer,
    required DeviceIdentityService device,
    required DutyTrackingService service,
  })  : _queue = queue,
        _buffer = buffer,
        _device = device,
        _service = service;

  final OfflineQueue _queue;
  final PingBuffer _buffer;
  final DeviceIdentityService _device;
  final DutyTrackingService _service;

  Future<TrackingHealth> diagnose({bool dutyOpen = false}) async {
    final checks = <HealthCheck>[];

    // ── Location permission ───────────────────────────────────────────────
    //
    // `whileInUse` is the target and `always` is NOT requested anywhere: the
    // foreground service is started from the foreground, which is exactly the
    // pattern that avoids needing ACCESS_BACKGROUND_LOCATION. Asking for
    // "always" triggers a Play Store review of the whole app and, in practice,
    // a majority denial rate — so `whileInUse` counts as fully healthy here.
    final permission = await _safe(
      Geolocator.checkPermission,
      LocationPermission.denied,
    );
    final permissionOk = permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
    checks.add(
      HealthCheck(
        id: HealthCheckId.locationPermission,
        ok: permissionOk,
        severity: HealthSeverity.blocker,
        detail: permission.name,
        fix: permission == LocationPermission.deniedForever
            // Permanently denied cannot be re-prompted; only the settings page
            // can fix it.
            ? HealthFixAction.openAppSettings
            : HealthFixAction.requestLocationPermission,
      ),
    );

    // ── Location services (the OS master switch) ──────────────────────────
    final servicesOn =
        await _safe(Geolocator.isLocationServiceEnabled, false);
    checks.add(
      HealthCheck(
        id: HealthCheckId.locationServices,
        ok: servicesOn,
        severity: HealthSeverity.blocker,
        fix: HealthFixAction.openLocationSettings,
      ),
    );

    // ── Foreground-service checks ─────────────────────────────────────────
    //
    // Omitted entirely where there is no foreground service — the web build —
    // rather than reported as failing or quietly passed.
    //
    // Reporting them as failing would be catastrophic rather than merely untidy:
    // both are `blocker` severity, `canStartDuty` is false while any blocker is
    // unresolved, and `DutyStartScreen._trackingGate` refuses to start a shift
    // when `canStartDuty` is false. A browser has no notification channel and no
    // battery allow-list, so those blockers could never be cleared and no courier
    // could ever start a shift on the web — while the screen told them to change a
    // battery setting their phone does not have.
    //
    // Reporting them as passing would be a different lie: a green row for a
    // question that was never asked.
    if (_service.supportsForegroundService) {
      // A blocker, and not only for Android's sake: the persistent notification is
      // the *promise* made on the consent screen made visible. Tracking with no
      // visible indicator is precisely the thing that gets handsets sabotaged.
      final notificationPermission = await _safe(
        _service.notificationPermissionState,
        TrackingPermissionState.unknown,
      );
      checks.add(
        HealthCheck(
          id: HealthCheckId.notificationPermission,
          ok: notificationPermission == TrackingPermissionState.granted,
          severity: HealthSeverity.blocker,
          detail: notificationPermission.name,
          fix: notificationPermission == TrackingPermissionState.permanentlyDenied
              ? HealthFixAction.openAppSettings
              : HealthFixAction.requestNotificationPermission,
        ),
      );

      checks.add(await _batteryExemptionCheck());
    }

    // ── OEM autostart ─────────────────────────────────────────────────────
    //
    // Undetectable — there is no API that reports whether MIUI's app killer is
    // armed. So it is reported as unresolved on the OEMs that have one and
    // omitted entirely on the ones that do not. An unfixable "problem" row on a
    // stock Pixel would just teach couriers to ignore the screen.
    final identity = await _device.resolve();
    final aggressive = OemAutostart.isAggressive(identity.manufacturer);
    if (aggressive) {
      checks.add(
        HealthCheck(
          id: HealthCheckId.oemAutostart,
          ok: false,
          severity: HealthSeverity.warning,
          fix: HealthFixAction.openOemAutostart,
          detail: identity.manufacturer,
        ),
      );
    }

    // ── Last successful ping ──────────────────────────────────────────────
    //
    // Also foreground-service-only. This row reports on *this app's* ping
    // pipeline, and the web build has none — its positions come from OwnTracks,
    // which this app cannot see. Showing "never" to a courier who is in fact being
    // tracked would be a false alarm, and the fix it implies does not exist.
    final lastPing = await _safe(TrackingDiagnostics.lastFlushAt, null);
    final bufferDepth = await _safe(_buffer.depth, 0);
    // The native iPhone app has no foreground service but does run this app's
    // own ping pipeline, so it shows the row too.
    if (_service.supportsForegroundService || isNativeIos) {
      final stale = dutyOpen &&
          (lastPing == null ||
              DateTime.now().difference(lastPing) > TrackingConfig.staleAfter);
      checks.add(
        HealthCheck(
          id: HealthCheckId.lastPing,
          // Only meaningful while on duty. Off duty there are no pings by design,
          // and flagging that as a fault would contradict the consent notice.
          ok: !dutyOpen || !stale,
          severity: HealthSeverity.warning,
          detail: lastPing?.toIso8601String() ??
              await _safe(TrackingDiagnostics.lastFlushError, null) ??
              'never',
        ),
      );
    }

    // ── Action queue ──────────────────────────────────────────────────────
    final failed = await _queue.failedCount();
    final pending = await _queue.pendingCount();
    checks.add(
      HealthCheck(
        id: HealthCheckId.queueDepth,
        ok: failed == 0,
        severity: failed == 0 ? HealthSeverity.info : HealthSeverity.warning,
        fix: HealthFixAction.flushQueue,
        detail: 'pending=$pending failed=$failed',
      ),
    );

    // ── Durable storage ───────────────────────────────────────────────────
    checks.add(
      HealthCheck(
        id: HealthCheckId.storage,
        ok: !_queue.isEphemeral,
        severity: HealthSeverity.warning,
      ),
    );

    return TrackingHealth(
      checks: checks,
      manufacturer: identity.manufacturer,
      lastPingAt: lastPing,
      queueDepth: pending + failed,
      bufferDepth: bufferDepth,
    );
  }

  Future<HealthCheck> _batteryExemptionCheck() async {
    final exempt = await _safe(_service.isIgnoringBatteryOptimizations, false);
    return HealthCheck(
      id: HealthCheckId.batteryExemption,
      ok: exempt,
      severity: HealthSeverity.warning,
      fix: HealthFixAction.requestBatteryExemption,
    );
  }

  /// A probe that throws must not take the whole diagnosis down — a broken check
  /// is itself a finding, and the courier needs the other seven rows.
  Future<T> _safe<T>(Future<T> Function() probe, T fallback) async {
    try {
      return await probe();
    } catch (_) {
      return fallback;
    }
  }
}

final trackingHealthCheckerProvider = Provider<TrackingHealthChecker>((ref) {
  return TrackingHealthChecker(
    queue: ref.watch(offlineQueueProvider),
    buffer: ref.watch(pingBufferProvider),
    device: ref.watch(deviceIdentityServiceProvider),
    service: ref.watch(dutyTrackingServiceProvider),
  );
});
