import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/env/env.dart';
import '../data/models/location_ping.dart';
import '../data/ping_buffer.dart';
import '../data/tracking_diagnostics.dart';
import '../data/tracking_repository.dart';
import 'duty_tracking_service_api.dart';

/// Web implementation: foreground-only reporting, honest about the rest.
///
/// A browser tab cannot track in the background. Safari suspends it the moment
/// the courier switches apps or locks the phone, and there is no foreground
/// service, no notification channel and no battery allow-list to ask about.
/// Background location for the web courier comes from **OwnTracks**, a separate
/// app on the App Store that POSTs to `jarz_courier.api.tracking.ingest_owntracks`.
///
/// What this *does* do is report while the tab is open. The web courier spends
/// real time looking at this app — the run sheet, navigating to a stop, the POD
/// screen — and during that time the browser's Geolocation API gives us a stream
/// at least as good as OwnTracks' Move mode. Two writers to the same position key
/// is acceptable: the server only ever moves the position forward in time and
/// dedupes the trail by second, so the worst case is a slightly denser trail.
/// The best case is coverage when OwnTracks was killed, throttled or never set
/// up. Redundancy beats purity for a signal this cheap.
///
/// It reuses the whole existing uplink — [PingBuffer] (memory-only on web) and
/// [TrackingRepository] — rather than posting on its own, so batching, the
/// `ingest_pings` wire shape and failure recording are the same code the Android
/// service runs.
///
/// Failing in the right direction:
///
/// * [supportsForegroundService] is `false`, so the health checker **omits** the
///   notification and battery rows rather than reporting them as failures. Those
///   two checks are `blocker` severity; a blocker that can never be satisfied
///   makes `canStartDuty` permanently false and no courier could ever start a
///   shift in the browser.
/// * [start] returns `true` even when the browser refuses location.
///   `DutyNotifier.startDuty` gates the server write on the tracking start
///   succeeding, and the duty is real work; only the location capture is
///   unavailable, and OwnTracks covers that.
class WebDutyTrackingService implements DutyTrackingService {
  WebDutyTrackingService(this._ref);

  final Ref _ref;

  /// Same cadence the server asks OwnTracks for, so the two sources agree on
  /// what "dense" means.
  static const int distanceFilterMeters = 25;
  static const Duration flushEvery = Duration(seconds: 30);

  StreamSubscription<Position>? _positions;
  Timer? _flushTimer;
  String? _dutyName;

  @override
  bool get supportsForegroundService => false;

  @override
  void configure() {}

  @override
  void initCommunicationPort() {}

  @override
  Future<bool> get isRunning async => _positions != null;

  @override
  Future<bool> start({
    required String dutyName,
    required String notificationTitle,
    required String notificationBody,
  }) async {
    _dutyName = dutyName;

    // The uplink resolves its base URL from the diagnostics store, exactly as
    // the service isolate does on Android. Without this the first flush logs
    // "No base URL in task data" and drops the batch.
    await TrackingDiagnostics.writeBootstrap(
      baseUrl: erpBaseUrl,
      siteName: frappeSiteName,
      dutyName: dutyName,
    );

    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        // The browser shows its own prompt; nothing to explain here.
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (kDebugMode) {
          debugPrint('TRACKING: web — location refused; OwnTracks only');
        }
        return true;
      }

      await _positions?.cancel();
      _positions = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterMeters,
        ),
      ).listen(
        (position) => unawaited(_onPosition(position)),
        onError: (Object error, StackTrace stackTrace) {
          ErrorReporter.instance.capture(
            source: 'WebDutyTrackingService',
            summary: 'Browser position stream error',
            error: error,
            stackTrace: stackTrace,
          );
        },
        cancelOnError: false,
      );

      _flushTimer?.cancel();
      _flushTimer = Timer.periodic(flushEvery, (_) => unawaited(_flush()));
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'WebDutyTrackingService.start',
        summary: 'Could not start browser location; OwnTracks only',
        error: error,
        stackTrace: stackTrace,
      );
    }
    return true;
  }

  Future<void> _onPosition(Position position) async {
    try {
      await _ref.read(pingBufferProvider).add(
            LocationPing(
              latitude: position.latitude,
              longitude: position.longitude,
              capturedAt: position.timestamp,
              accuracyM: position.accuracy,
              speedMps: position.speed,
              headingDeg: position.heading,
              // Always false on web: geolocator_web has no mock-provider signal.
              // Known weakness, documented on the server side too.
              isMocked: position.isMocked,
            ),
          );
      await TrackingDiagnostics.recordFix();
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'WebDutyTrackingService._onPosition',
        summary: 'Could not buffer a browser fix',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _flush() async {
    final duty = _dutyName;
    if (duty == null || duty.isEmpty) return;
    try {
      await _ref.read(trackingRepositoryProvider).flushOnce(dutyName: duty);
    } catch (error, stackTrace) {
      // flushOnce records its own failures; this only catches the unexpected.
      ErrorReporter.instance.capture(
        source: 'WebDutyTrackingService._flush',
        summary: 'Browser ping flush failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<void> stop() async {
    await _positions?.cancel();
    _positions = null;
    _flushTimer?.cancel();
    _flushTimer = null;
    // One last flush so the tail of the shift is not stranded in memory, then
    // clear the bootstrap — the consent promise, enforced in code.
    await _flush();
    _dutyName = null;
    await TrackingDiagnostics.clear();
  }

  @override
  void requestFlush() {
    unawaited(_flush());
  }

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

DutyTrackingService createDutyTrackingService(Ref ref) =>
    WebDutyTrackingService(ref);
