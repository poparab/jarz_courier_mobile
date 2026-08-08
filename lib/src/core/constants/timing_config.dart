/// Centralised timeout / polling / debounce durations.
///
/// Every `Duration(…)` literal in the app lives here, so tuning for a courier on
/// EDGE is a one-line change rather than an archaeology exercise.
abstract final class NetworkTimeouts {
  /// Deliberately shorter than the POS app's 30 s. A courier standing at a door
  /// must not watch a spinner for half a minute — the action is queued anyway,
  /// so failing fast and replaying in the background is strictly better UX.
  static const httpConnect = Duration(seconds: 15);
  static const httpReceive = Duration(seconds: 20);
  static const httpSend = Duration(seconds: 20);

  /// Photo uploads get a longer leash: the payload is bigger and the courier is
  /// not blocked on it.
  static const uploadSend = Duration(seconds: 90);
  static const uploadReceive = Duration(seconds: 90);
}

abstract final class PollingIntervals {
  static const connectivity = Duration(seconds: 15);

  /// Replay sweep. Frequent because a courier crossing back into coverage
  /// should not have to wait a minute for their deliveries to land.
  static const offlineSync = Duration(seconds: 30);

  /// Ping batch flush. Pings are *buffered by motion* and *flushed by time*;
  /// the two are separate concerns.
  static const pingFlush = Duration(minutes: 2);

  /// Same value in milliseconds, because `ForegroundTaskEventAction.repeat`
  /// takes an int rather than a Duration.
  static const int pingFlushMillis = 2 * 60 * 1000;

  /// Run-sheet background refresh while the screen is open.
  static const runSheetRefresh = Duration(minutes: 2);
}

abstract final class RetryBackoff {
  /// Delay applied before replay attempt N (1-based). Capped, because a
  /// courier's shift is finite — an action that has not landed within a few
  /// minutes needs a human, not more patience.
  static const schedule = <Duration>[
    Duration(seconds: 20),
    Duration(seconds: 90),
    Duration(minutes: 5),
  ];

  static Duration forAttempt(int attempts) {
    if (attempts <= 0) return Duration.zero;
    final index = attempts - 1;
    if (index >= schedule.length) return schedule.last;
    return schedule[index];
  }
}

abstract final class UiDebounce {
  static const search = Duration(milliseconds: 300);

  /// How long a destructive confirmation stays armed before it resets. Long
  /// enough for a gloved thumb, short enough that a pocket tap cannot land it.
  static const confirmArmed = Duration(seconds: 6);
}
