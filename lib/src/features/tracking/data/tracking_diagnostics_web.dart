/// Web implementation of the tracking diagnostics store.
///
/// In-memory, and that is sufficient rather than a shortcut. Every value here
/// exists to cross an isolate boundary or to survive a sticky service restart —
/// both of which are foreground-service concepts. The web build runs no service:
/// its positions come from OwnTracks, a separate app this one cannot see.
///
/// So these values have exactly one reader in a browser (the diagnostics screen)
/// and one writer (nothing). Persisting them would imply a pipeline that is not
/// there. The health checker already omits the rows that depend on them, so a
/// courier is never shown a stale or invented figure.
abstract final class TrackingDiagnostics {
  static final Map<String, Object?> _store = <String, Object?>{};

  static Future<void> writeBootstrap({
    required String baseUrl,
    required String siteName,
    required String dutyName,
  }) async {
    _store['baseUrl'] = baseUrl;
    _store['siteName'] = siteName;
    _store['dutyName'] = dutyName;
  }

  static Future<String> readBaseUrl() async => (_store['baseUrl'] as String?) ?? '';

  static Future<String> readSiteName() async =>
      (_store['siteName'] as String?) ?? '';

  static Future<String> readDutyName() async =>
      (_store['dutyName'] as String?) ?? '';

  static Future<void> recordFlushSuccess({required int depth}) async {
    _store['lastPingAt'] = DateTime.now();
    _store.remove('lastPingError');
    _store['bufferDepth'] = depth;
  }

  static Future<void> recordFlushFailure(String reason, {int? depth}) async {
    _store['lastPingError'] = reason;
    if (depth != null) {
      _store['bufferDepth'] = depth;
    }
  }

  static Future<void> recordFix() async {
    _store['lastFixAt'] = DateTime.now();
  }

  static Future<DateTime?> lastFlushAt() async => _store['lastPingAt'] as DateTime?;

  static Future<DateTime?> lastFixAt() async => _store['lastFixAt'] as DateTime?;

  static Future<String?> lastFlushError() async =>
      _store['lastPingError'] as String?;

  static Future<int> bufferDepth() async => (_store['bufferDepth'] as int?) ?? 0;

  static Future<void> clear() async => _store.clear();

  /// No-op on web: there is no second isolate, and Safari cannot report a
  /// position in the background at all, so there is no cadence to switch.
  static Future<void> writeLegOpen(bool open) async {}
}
