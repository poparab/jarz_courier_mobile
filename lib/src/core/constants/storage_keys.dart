/// Persistent-storage key strings (FlutterSecureStorage, Hive, SharedPreferences)
/// collected in one place to prevent typos and key collisions.
library;

// ── FlutterSecureStorage ────────────────────────────────────────────────
abstract final class SecureStorageKeys {
  static const sessionId = 'courier_session_id';
  static const sessionCookies = 'courier_session_cookies';

  /// Stable per-install id sent as `Courier Device.device_id`. Generated once
  /// and kept in secure storage so a cache wipe does not silently rebind the
  /// courier to a "new" device.
  static const deviceId = 'courier_device_id';

  /// The phone number the courier logged in with, so the login screen can
  /// prefill it and only ask for the PIN. Never the PIN itself.
  static const lastPhone = 'courier_last_phone';
}

// ── Hive box names ──────────────────────────────────────────────────────
abstract final class HiveBoxes {
  /// The replay queue. Every write the courier makes lands here first.
  static const offlineQueue = 'courier_offline_queue';

  /// Last-known-good server payloads so the run sheet renders with no network.
  static const runCache = 'courier_run_cache';

  /// Locale, consent acceptance, tracking diagnostics.
  static const appSettings = 'courier_app_settings';
}

// ── Hive keys (within their boxes) ──────────────────────────────────────
abstract final class HiveKeys {
  static const preferredLocale = 'preferred_locale';

  /// PDPL consent. Stores the accepted-at ISO timestamp and the text version,
  /// because "we told them" is only a defence if you can say *what* you told
  /// them and *when*.
  static const consentAcceptedAt = 'consent_accepted_at';
  static const consentVersion = 'consent_version';

  static const runSheet = 'run_sheet';
  static const failureReasons = 'failure_reasons';
  static const statement = 'statement';
  static const activeDuty = 'active_duty';
}

/// Keys inside `FlutterForegroundTask`'s own SharedPreferences namespace.
///
/// These are the **only** channel between the foreground-service isolate and the
/// UI isolate, because SharedPreferences (with an explicit `reload()`) is safe
/// across isolates while a Hive box is not.
abstract final class TaskDataKeys {
  // ── written by the UI isolate, read by the service isolate ────────────
  static const baseUrl = 'base_url';
  static const siteName = 'site_name';
  static const dutyName = 'duty_name';

  /// `'1'` while this courier has an open trip leg — i.e. is driving toward one
  /// customer who is watching a live map. The service isolate reads it to pick
  /// its keep-alive cadence; see [TrackingConfig.legStationaryKeepAlive].
  static const legOpen = 'leg_open';

  // ── written by the service isolate, read by the UI isolate ────────────
  static const lastPingAt = 'last_ping_at';
  static const lastPingError = 'last_ping_error';
  static const lastFixAt = 'last_fix_at';
  static const bufferDepth = 'buffer_depth';
}
