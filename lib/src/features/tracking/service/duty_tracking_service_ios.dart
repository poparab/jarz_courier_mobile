import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/constants/storage_keys.dart';
import '../../../core/constants/tracking_config.dart';
import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/env/env.dart';
import '../data/models/location_ping.dart';
import '../data/ping_buffer.dart';
import '../data/tracking_diagnostics.dart';
import '../data/tracking_repository.dart';
import 'duty_tracking_service_api.dart';

/// Native iPhone implementation.
///
/// iOS has no foreground service and no notification channel to keep alive. What
/// keeps a location app running is a location stream started in the foreground
/// with `allowBackgroundLocationUpdates` (and `UIBackgroundModes: location` in
/// Info.plist): the system then lets the process live while fixes keep arriving
/// and shows the blue "location in use" indicator, which is the iOS equivalent
/// of Android's persistent notification and keeps the consent promise visible.
///
/// Unlike Android the work happens in the **UI isolate**, so this reuses the
/// exact upload code the Android service runs — [PingBuffer] for durability,
/// [TrackingRepository.flushOnce] for the `ingest_pings` batch — with no second
/// wire format. The same motion-based [TrackingConfig.distanceFilterMeters] and
/// the same stationary keep-alive rules apply.
///
/// Honest limits, stated rather than hidden:
///
/// * Tracking starts only from [start] (on duty) and ends in [stop] (off duty).
///   If the courier force-quits the app mid-shift iOS does not relaunch it for
///   plain location updates; `DutyNotifier` restarts tracking the next time the
///   app opens with a duty still open.
/// * A "While Using" grant still tracks in the background once the stream was
///   started in the foreground; "Always" only adds relaunch robustness.
class IosDutyTrackingService implements DutyTrackingService {
  IosDutyTrackingService(this._ref);

  final Ref _ref;

  static const Duration flushEvery = Duration(seconds: 30);

  StreamSubscription<Position>? _positions;
  Timer? _timer;
  String? _dutyName;
  Position? _lastPosition;
  DateTime? _lastFixAt;
  DateTime? _lastKeepAliveAt;

  /// iOS has no foreground service, battery allow-list or notification channel
  /// to diagnose, so the health checker omits those rows (same contract as web).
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
    // the Android service isolate does.
    try {
      await TrackingDiagnostics.writeBootstrap(
        baseUrl: erpBaseUrl,
        siteName: frappeSiteName,
        dutyName: dutyName,
      );
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'IosDutyTrackingService.start',
        summary: 'Could not write the tracking bootstrap',
        error: error,
        stackTrace: stackTrace,
      );
    }

    if (_positions != null) return true;

    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return false;
      }

      _positions = Geolocator.getPositionStream(
        locationSettings: AppleSettings(
          accuracy: LocationAccuracy.high,
          activityType: ActivityType.automotiveNavigation,
          distanceFilter: TrackingConfig.distanceFilterMeters,
          // The courier stops at doors; iOS must not pause the stream when it
          // decides they are stationary, or the trail goes silent mid-shift.
          pauseLocationUpdatesAutomatically: false,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
        ),
      ).listen(
        (position) => unawaited(_onPosition(position)),
        onError: (Object error, StackTrace stackTrace) {
          ErrorReporter.instance.capture(
            source: 'IosDutyTrackingService',
            summary: 'Position stream error',
            error: error,
            stackTrace: stackTrace,
          );
        },
        cancelOnError: false,
      );

      _timer?.cancel();
      _timer = Timer.periodic(flushEvery, (_) => unawaited(_tick()));
      return true;
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'IosDutyTrackingService.start',
        summary: 'Could not start iPhone location tracking',
        error: error,
        stackTrace: stackTrace,
      );
      await _positions?.cancel();
      _positions = null;
      return false;
    }
  }

  Future<void> _onPosition(Position position) async {
    _lastFixAt = DateTime.now();
    _lastPosition = position;
    _lastKeepAliveAt = null;
    try {
      await _ref.read(pingBufferProvider).add(
            LocationPing(
              latitude: position.latitude,
              longitude: position.longitude,
              capturedAt: position.timestamp,
              accuracyM: position.accuracy,
              speedMps: position.speed,
              headingDeg: position.heading,
              isMocked: position.isMocked,
            ),
          );
      await TrackingDiagnostics.recordFix();
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'IosDutyTrackingService._onPosition',
        summary: 'Could not buffer an iPhone fix',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _tick() async {
    try {
      await _emitStationaryKeepAliveIfParked();
      await _flush();
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'IosDutyTrackingService._tick',
        summary: 'Tick failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Same rule as the Android handler: while parked the distance filter emits
  /// nothing, so one flagged keep-alive tells "parked" from "stalled".
  Future<void> _emitStationaryKeepAliveIfParked() async {
    final position = _lastPosition;
    final lastFix = _lastFixAt;
    if (position == null || lastFix == null) return;

    final now = DateTime.now();
    if (now.difference(lastFix) < TrackingConfig.stationaryAfter) return;

    final legOpen =
        await FlutterForegroundTask.getData<String>(key: TaskDataKeys.legOpen);
    final cadence = legOpen == '1'
        ? TrackingConfig.legStationaryKeepAlive
        : TrackingConfig.stationaryKeepAlive;

    final lastKeepAlive = _lastKeepAliveAt;
    if (lastKeepAlive != null && now.difference(lastKeepAlive) < cadence) {
      return;
    }

    _lastKeepAliveAt = now;
    await _ref.read(pingBufferProvider).add(
          LocationPing(
            latitude: position.latitude,
            longitude: position.longitude,
            capturedAt: now,
            accuracyM: position.accuracy,
            isMocked: position.isMocked,
            stationary: true,
          ),
        );
  }

  Future<void> _flush() async {
    final duty = _dutyName;
    if (duty == null || duty.isEmpty) return;
    // A fresh repository per flush: it resolves the session cookie when built,
    // so a re-login mid-run cannot leave a stale sid cached for the whole shift.
    await TrackingRepository(buffer: _ref.read(pingBufferProvider))
        .flushOnce(dutyName: duty);
  }

  @override
  Future<void> stop() async {
    await _positions?.cancel();
    _positions = null;
    _timer?.cancel();
    _timer = null;
    _lastPosition = null;
    _lastFixAt = null;
    _lastKeepAliveAt = null;
    // One last flush so the tail of the route is not stranded, then clear the
    // bootstrap: the consent promise, enforced in code and never conditional on
    // the network.
    try {
      await _flush();
    } catch (_) {}
    _dutyName = null;
    await TrackingDiagnostics.clear();
  }

  @override
  void requestFlush() {
    if (kDebugMode) debugPrint('TRACKING: iOS flush requested');
    unawaited(_tick());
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
