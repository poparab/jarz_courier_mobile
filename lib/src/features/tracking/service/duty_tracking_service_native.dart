import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/constants/storage_keys.dart';
import '../../../core/constants/timing_config.dart';
import '../../../core/constants/tracking_config.dart';
import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/env/env.dart';
import '../../../core/platform/native_platform.dart';
import '../data/models/location_ping.dart';
import '../data/ping_buffer.dart';
import '../data/tracking_diagnostics.dart';
import '../data/tracking_repository.dart';
import 'duty_tracking_service_api.dart';
import 'duty_tracking_service_ios.dart';

/// Entry point for the foreground-service isolate.
///
/// Must be a top-level function with `@pragma('vm:entry-point')` or the AOT
/// compiler tree-shakes it and the service starts into nothing.
@pragma('vm:entry-point')
void startCourierTrackingTask() {
  FlutterForegroundTask.setTaskHandler(CourierTrackingHandler());
}

/// Captures motion-based location fixes for the length of a duty session.
///
/// ## Motion-based, not timed
///
/// The fix source is `Geolocator.getPositionStream` with a
/// [TrackingConfig.distanceFilterMeters] filter. The OS only wakes us when the
/// handset has actually moved that far, which is both far more battery-efficient
/// than a timer and produces a better route: a timer at 30 s intervals burns the
/// same power parked outside a building as it does crossing the ring road, and
/// still misses the corner taken between two ticks.
///
/// `onRepeatEvent` is used **only** to flush the buffer and to emit a stationary
/// keep-alive — never to sample position.
///
/// ## Why there is no ACCESS_BACKGROUND_LOCATION
///
/// The service is started from the foreground, while the app is visible, in
/// response to the courier tapping "Start shift". Android grants a
/// `foregroundServiceType="location"` service continued access on the
/// `while-in-use` grant alone in that case. Declaring background location would
/// trigger a Play Store policy review of the entire app and, in the field, a
/// majority of couriers deny it outright — so the app is architected never to need
/// it.
class CourierTrackingHandler extends TaskHandler {
  final PingBuffer _buffer = PingBuffer();
  late final TrackingRepository _uplink = TrackingRepository(buffer: _buffer);

  StreamSubscription<Position>? _positionSub;
  DateTime? _lastFixAt;
  DateTime? _lastStationaryKeepAliveAt;
  Position? _lastPosition;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    if (starter == TaskStarter.system) {
      // Restarted by the boot receiver or a sticky restart. The bootstrap values
      // persist in SharedPreferences, so the duty name survives — that is the
      // whole reason they live there and not in memory.
      final duty = await TrackingDiagnostics.readDutyName();
      if (duty.isEmpty) {
        // No open duty: the service must not resurrect tracking after a shift
        // ended. This is the consent promise, enforced in code.
        await FlutterForegroundTask.stopService();
        return;
      }
    }

    await _subscribe();
  }

  Future<void> _subscribe() async {
    await _positionSub?.cancel();

    try {
      _positionSub = Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: TrackingConfig.distanceFilterMeters,
          intervalDuration: TrackingConfig.minIntervalBetweenFixes,
        ),
      ).listen(
        _onPosition,
        onError: (Object error, StackTrace stackTrace) {
          ErrorReporter.instance.capture(
            source: 'CourierTrackingHandler',
            summary: 'Position stream error',
            error: error,
            stackTrace: stackTrace,
          );
        },
        cancelOnError: false,
      );
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'CourierTrackingHandler._subscribe',
        summary: 'Could not subscribe to the position stream',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _onPosition(Position position) async {
    _lastFixAt = DateTime.now();
    _lastPosition = position;
    _lastStationaryKeepAliveAt = null;

    await _buffer.add(
      LocationPing(
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: position.timestamp,
        // geolocator reports 0 when the platform gives no estimate; keep the 0
        // rather than inventing a number. `0` means unknown everywhere in this
        // codebase and on the backend.
        accuracyM: position.accuracy,
        speedMps: position.speed,
        headingDeg: position.heading,
        isMocked: position.isMocked,
      ),
    );

    await TrackingDiagnostics.recordFix();

    // Let the UI draw a live position when it happens to be open. Best effort —
    // if the UI isolate is gone this is a no-op, which is why durability lives in
    // the file buffer instead.
    FlutterForegroundTask.sendDataToMain(<String, dynamic>{
      'type': 'fix',
      'latitude': position.latitude,
      'longitude': position.longitude,
      'accuracy_m': position.accuracy,
    });
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // Fire and forget: `onRepeatEvent` is synchronous by contract, and a slow
    // network call must not stall the service's event loop.
    _tick().catchError((Object error, StackTrace stackTrace) {
      ErrorReporter.instance.capture(
        source: 'CourierTrackingHandler.onRepeatEvent',
        summary: 'Tick failed',
        error: error,
        stackTrace: stackTrace,
      );
    });
  }

  Future<void> _tick() async {
    await _emitStationaryKeepAliveIfParked();
    await _uplink.flushOnce();
  }

  /// While parked, the distance filter correctly emits nothing — but then a
  /// stalled service and a stationary courier look identical from the office. One
  /// low-frequency keep-alive, explicitly flagged `stationary`, tells them apart
  /// without pretending the courier moved.
  Future<void> _emitStationaryKeepAliveIfParked() async {
    final position = _lastPosition;
    final lastFix = _lastFixAt;
    if (position == null || lastFix == null) return;

    final sinceFix = DateTime.now().difference(lastFix);
    if (sinceFix < TrackingConfig.stationaryAfter) return;

    // While a leg is open a customer is watching this courier on a live map,
    // and the ten-minute shift cadence would leave that marker dimmed through
    // most of a traffic jam — the moment they are most likely to be looking.
    final legOpen =
        await FlutterForegroundTask.getData<String>(key: TaskDataKeys.legOpen);
    final cadence = legOpen == '1'
        ? TrackingConfig.legStationaryKeepAlive
        : TrackingConfig.stationaryKeepAlive;

    final lastKeepAlive = _lastStationaryKeepAliveAt;
    if (lastKeepAlive != null &&
        DateTime.now().difference(lastKeepAlive) < cadence) {
      return;
    }

    _lastStationaryKeepAliveAt = DateTime.now();
    await _buffer.add(
      LocationPing(
        latitude: position.latitude,
        longitude: position.longitude,
        capturedAt: DateTime.now(),
        accuracyM: position.accuracy,
        isMocked: position.isMocked,
        stationary: true,
      ),
    );
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _positionSub?.cancel();
    _positionSub = null;
    // One last flush attempt so a clean shift-end does not leave the tail of the
    // route stranded on the handset.
    await _uplink.flushOnce();
  }

  @override
  void onReceiveData(Object data) {
    if (data is Map && data['type'] == 'flush') {
      _uplink.flushOnce();
    }
  }
}

/// Android/iOS implementation, backed by `flutter_foreground_task`.
///
/// Behaviour is unchanged from before the web split: this file was the whole
/// service, and it was renamed rather than rewritten so the Android path has no
/// new code in it to regress.
class NativeDutyTrackingService implements DutyTrackingService {
  NativeDutyTrackingService();

  bool _initialized = false;

  @override
  bool get supportsForegroundService => true;

  @override
  void initCommunicationPort() {
    FlutterForegroundTask.initCommunicationPort();
  }

  /// Registers the notification channel and task options. Idempotent.
  @override
  void configure() {
    if (_initialized) return;
    _initialized = true;

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: TrackingConfig.channelId,
        channelName: TrackingConfig.channelName,
        // LOW importance: persistent and always visible, but silent. A buzzing
        // notification every shift teaches couriers to disable notifications,
        // which is the one thing that must not happen.
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
        playSound: false,
        enableVibration: false,
        showWhen: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        // The repeat event drives the batch flush and the stationary keep-alive.
        // Position sampling is motion-driven and never comes from here.
        eventAction: ForegroundTaskEventAction.repeat(
          PollingIntervals.pingFlushMillis,
        ),
        // Resume mid-shift after a reboot. `onStart` refuses to run when no duty
        // name is stored, so this cannot resurrect tracking after a shift ended.
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: false,
        // Sticky restart when Android kills the process — the failure this whole
        // module exists to survive.
        allowAutoRestart: true,
        // Explicitly false: swiping the app away must NOT end tracking mid-shift.
        stopWithTask: false,
      ),
    );
  }

  @override
  Future<bool> get isRunning => FlutterForegroundTask.isRunningService;

  /// Starts tracking for [dutyName].
  ///
  /// Called from the foreground, immediately after the courier taps "Start shift".
  /// That ordering is load-bearing: it is what makes
  /// `ACCESS_BACKGROUND_LOCATION` unnecessary.
  @override
  Future<bool> start({
    required String dutyName,
    required String notificationTitle,
    required String notificationBody,
  }) async {
    configure();

    await TrackingDiagnostics.writeBootstrap(
      baseUrl: erpBaseUrl,
      siteName: frappeSiteName,
      dutyName: dutyName,
    );

    if (await FlutterForegroundTask.isRunningService) {
      final updated = await FlutterForegroundTask.updateService(
        notificationTitle: notificationTitle,
        notificationText: notificationBody,
      );
      return updated is ServiceRequestSuccess;
    }

    final result = await FlutterForegroundTask.startService(
      serviceId: TrackingConfig.serviceId,
      serviceTypes: const <ForegroundServiceTypes>[
        ForegroundServiceTypes.location,
      ],
      notificationTitle: notificationTitle,
      notificationText: notificationBody,
      callback: startCourierTrackingTask,
    );

    if (result is ServiceRequestFailure) {
      ErrorReporter.instance.capture(
        source: 'DutyTrackingService.start',
        summary: 'Foreground service refused to start',
        error: result.error,
      );
      return false;
    }
    return true;
  }

  /// Stops tracking. Called on duty end — and this is the code that makes the
  /// consent notice true, so it must never be conditional on a network call
  /// succeeding.
  @override
  Future<void> stop() async {
    await TrackingDiagnostics.clear();
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }

  /// Nudge the service to flush now (used when the app regains connectivity).
  @override
  void requestFlush() {
    if (kDebugMode) {
      debugPrint('TRACKING: requesting flush');
    }
    FlutterForegroundTask.sendDataToTask(<String, dynamic>{'type': 'flush'});
  }

  @override
  Future<bool> requestBatteryExemption() {
    return FlutterForegroundTask.requestIgnoreBatteryOptimization();
  }

  @override
  Future<bool> openBatteryOptimizationSettings() {
    return FlutterForegroundTask.openIgnoreBatteryOptimizationSettings();
  }

  @override
  Future<bool> requestNotificationPermission() async {
    final result = await FlutterForegroundTask.requestNotificationPermission();
    return result == NotificationPermission.granted;
  }

  @override
  Future<TrackingPermissionState> notificationPermissionState() async {
    return _toState(await FlutterForegroundTask.checkNotificationPermission());
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() {
    return FlutterForegroundTask.isIgnoringBatteryOptimizations;
  }

  static TrackingPermissionState _toState(NotificationPermission permission) {
    return switch (permission) {
      NotificationPermission.granted => TrackingPermissionState.granted,
      NotificationPermission.denied => TrackingPermissionState.denied,
      NotificationPermission.permanently_denied =>
        TrackingPermissionState.permanentlyDenied,
    };
  }
}

/// Android: [ref] is unused, the work happens in the foreground service isolate,
/// which has no provider container.
///
/// iPhone has no foreground service, so the native iOS app gets its own
/// implementation (location stream + background-location mode, same uplink).
/// Android keeps [NativeDutyTrackingService] untouched.
DutyTrackingService createDutyTrackingService(Ref ref) =>
    isNativeIos ? IosDutyTrackingService(ref) : NativeDutyTrackingService();
