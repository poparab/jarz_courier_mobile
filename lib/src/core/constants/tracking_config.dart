/// Tuning constants for C9 background tracking.
///
/// These are the numbers §6.4 of COURIER_APP_SPEC.md calls out as hard to
/// retrofit, so they live in one named place rather than inline at the call site.
abstract final class TrackingConfig {
  /// Notification channel for the persistent foreground-service notification.
  /// Android requires the notification; there is no silent option, and trying to
  /// hide it is exactly what gets an app pulled.
  static const channelId = 'courier_duty_tracking';
  static const channelName = 'Duty tracking';

  /// Service id for `FlutterForegroundTask.startService`.
  static const serviceId = 4711;

  /// **Motion-based, not timer-based.** The stream only emits after the handset
  /// has moved this far, so a parked bike costs nothing. 80 m is a compromise:
  /// tight enough to reconstruct a route through Cairo side streets, loose
  /// enough that GPS jitter at a traffic light does not spam the buffer.
  static const distanceFilterMeters = 80;

  /// Floor on how often the OS is even asked for a fix. Combined with
  /// [distanceFilterMeters] this is what keeps the battery alive for a 10-hour
  /// shift.
  static const minIntervalBetweenFixes = Duration(seconds: 20);

  /// A fix worse than this is recorded but flagged: it is good enough to say
  /// "the courier is in this neighbourhood", not good enough to pin a door.
  static const poorAccuracyMeters = 60.0;

  /// Stationary detection. If no fix has cleared [distanceFilterMeters] for this
  /// long, the courier is parked; we emit one keep-alive fix and go quiet.
  static const stationaryAfter = Duration(minutes: 5);

  /// Keep-alive cadence once stationary — proves the service is alive without
  /// pretending the courier is moving.
  static const stationaryKeepAlive = Duration(minutes: 10);

  /// Keep-alive cadence while a **trip leg is open**, i.e. while a customer is
  /// watching this courier on a live map.
  ///
  /// The 10-minute figure above is right for a whole shift and wrong for the
  /// one window that is on screen. Cairo traffic makes a courier "parked" by
  /// the 80 m filter within [stationaryAfter] while they are very much en
  /// route, and the tracking page dims a marker that has not moved for two
  /// minutes — so the customer most likely to be watching sees a stale dot for
  /// most of a jam. 25 s keeps it live and comfortably inside the 20-30 s the
  /// tracking page expects.
  ///
  /// Scoped to the open leg on purpose: one courier drives toward one customer
  /// at a time, so this is a few minutes per stop, not a ten-hour drain on the
  /// battery this profile was tuned to protect.
  static const legStationaryKeepAlive = Duration(seconds: 25);

  /// Hard cap on the local buffer. A courier with no data for a whole shift must
  /// not fill the device; oldest fixes are dropped first because the most recent
  /// position is the one dispatch actually needs.
  static const maxBufferedPings = 2000;

  /// Pings per `ingest_pings` call. Small enough to succeed on a bad link.
  static const flushBatchSize = 100;

  /// Tracking is considered unhealthy if nothing has reached the server in this
  /// long while a duty session is open.
  static const staleAfter = Duration(minutes: 20);

  /// Consent text version recorded alongside the acceptance timestamp.
  /// **Bump this when the wording changes** — an old acceptance is not consent
  /// to new terms.
  static const consentVersion = 'v1-2026-08';
}
