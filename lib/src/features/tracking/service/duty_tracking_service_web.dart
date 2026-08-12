import 'package:flutter/foundation.dart';

import 'duty_tracking_service_api.dart';

/// Web implementation: does nothing, and says so.
///
/// A browser tab cannot track in the background at all. Safari suspends it the
/// moment the courier switches apps or locks the phone, and there is no
/// foreground service, no notification channel and no battery allow-list to ask
/// about. Background location for the web courier comes from **OwnTracks**, a
/// separate app on the App Store that POSTs to
/// `jarz_courier.api.tracking.ingest_owntracks`.
///
/// So this is not a degraded implementation waiting to be filled in — there is
/// nothing here to implement. What matters is that it fails in the right
/// direction:
///
/// * [supportsForegroundService] is `false`, so the health checker **omits** the
///   notification and battery rows rather than reporting them as failures. That
///   distinction is load-bearing: those two checks are `blocker` severity, and a
///   blocker that can never be satisfied makes `canStartDuty` permanently false —
///   no courier could ever start a shift in the browser, and the screen would say
///   "fix your battery settings" on a device with no such setting.
/// * [start] returns `true`. `DutyNotifier.startDuty` gates the server write on
///   the tracking start succeeding, so returning `false` would block the duty
///   itself. The duty is real work; only the location capture is unavailable.
/// * [isRunning] returns `false`, which is honest — nothing is running.
class WebDutyTrackingService implements DutyTrackingService {
  WebDutyTrackingService();

  @override
  bool get supportsForegroundService => false;

  @override
  void configure() {}

  @override
  void initCommunicationPort() {}

  @override
  Future<bool> get isRunning async => false;

  @override
  Future<bool> start({
    required String dutyName,
    required String notificationTitle,
    required String notificationBody,
  }) async {
    if (kDebugMode) {
      debugPrint(
        'TRACKING: web build — duty $dutyName started without device tracking; '
        'positions come from OwnTracks',
      );
    }
    return true;
  }

  @override
  Future<void> stop() async {}

  @override
  void requestFlush() {}

  @override
  Future<bool> requestBatteryExemption() async => false;

  @override
  Future<bool> openBatteryOptimizationSettings() async => false;

  @override
  Future<bool> requestNotificationPermission() async => false;

  @override
  Future<TrackingPermissionState> notificationPermissionState() async =>
      TrackingPermissionState.unknown;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;
}

DutyTrackingService createDutyTrackingService() => WebDutyTrackingService();
