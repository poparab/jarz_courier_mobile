/// The tracking service's platform-independent surface.
///
/// Split out so the UI, the health checker and the duty notifier can talk about
/// tracking without importing `flutter_foreground_task`. That package pulls in
/// `dart:isolate`, which does not exist under dart2js — so a single import of it
/// anywhere in the reachable graph fails the entire web build, and no `kIsWeb`
/// guard can rescue that because the failure is at compile time, not run time.
///
/// Nothing here mentions a plugin type. `requestNotificationPermission` returning
/// `bool` rather than the plugin's `NotificationPermission` is the concrete reason
/// this file exists at all: that one leaked type was the only thing forcing every
/// caller to depend on the package.
library;

/// Tri-state permission answer.
///
/// Not a `bool`, because "denied" and "permanently denied" need different
/// remedies — the first is a prompt, the second can only be fixed in system
/// settings, and offering a prompt that can no longer appear is a dead button.
enum TrackingPermissionState {
  granted,
  denied,
  permanentlyDenied,

  /// The platform could not be asked. Distinct from `denied` on purpose: a failed
  /// probe is a broken check, not a refusal, and the UI must not tell a courier to
  /// grant something they may already have.
  unknown,
}

/// UI-isolate control surface for background location tracking.
abstract interface class DutyTrackingService {
  /// Whether this platform can run a foreground location service at all.
  ///
  /// False on web. Callers use it to **omit** foreground-service health checks
  /// rather than to soften them: a browser has no notification channel and no
  /// battery-optimisation allow-list, so reporting those rows as "OK" would be a
  /// green tick for a question nobody asked. Worse, reporting them as failing
  /// makes `canStartDuty` permanently false and no courier can ever start a shift.
  bool get supportsForegroundService;

  /// Registers the notification channel and task options. Idempotent.
  void configure();

  /// Opens the UI-isolate port the service isolate sends fixes back through.
  ///
  /// Must run in the UI isolate before the service starts.
  void initCommunicationPort();

  Future<bool> get isRunning;

  Future<bool> start({
    required String dutyName,
    required String notificationTitle,
    required String notificationBody,
  });

  Future<void> stop();

  /// Nudge the service to flush now (used when the app regains connectivity).
  void requestFlush();

  Future<bool> requestBatteryExemption();

  Future<bool> openBatteryOptimizationSettings();

  /// Prompts for notification permission. True when it ends up granted.
  Future<bool> requestNotificationPermission();

  Future<TrackingPermissionState> notificationPermissionState();

  Future<bool> isIgnoringBatteryOptimizations();
}
