import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../../../core/constants/storage_keys.dart';

/// The isolate-crossing bridge for tracking state.
///
/// The foreground service runs in its own isolate with its own memory; there is no
/// shared object graph with the UI. `FlutterForegroundTask`'s data store is backed
/// by SharedPreferences and calls `reload()` on every read, which makes it the one
/// mechanism here that is safe in both directions. Hive is not (a box cannot be
/// open twice) and `sendDataToMain` is not durable (the UI isolate may not exist).
///
/// Only scalars, and only facts the other side genuinely needs.
abstract final class TrackingDiagnostics {
  // ── UI isolate → service isolate ───────────────────────────────────────

  /// Must be called **before** starting the service: the task isolate has no
  /// `dotenv`, so it cannot resolve the base URL by itself.
  static Future<void> writeBootstrap({
    required String baseUrl,
    required String siteName,
    required String dutyName,
  }) async {
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.baseUrl,
      value: baseUrl,
    );
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.siteName,
      value: siteName,
    );
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.dutyName,
      value: dutyName,
    );
  }

  static Future<String> readBaseUrl() async =>
      await FlutterForegroundTask.getData<String>(key: TaskDataKeys.baseUrl) ?? '';

  static Future<String> readSiteName() async =>
      await FlutterForegroundTask.getData<String>(key: TaskDataKeys.siteName) ??
          '';

  static Future<String> readDutyName() async =>
      await FlutterForegroundTask.getData<String>(key: TaskDataKeys.dutyName) ??
          '';

  // ── service isolate → UI isolate ───────────────────────────────────────

  static Future<void> recordFlushSuccess({required int depth}) async {
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.lastPingAt,
      value: DateTime.now().toIso8601String(),
    );
    await FlutterForegroundTask.removeData(key: TaskDataKeys.lastPingError);
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.bufferDepth,
      value: depth,
    );
  }

  static Future<void> recordFlushFailure(String reason, {int? depth}) async {
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.lastPingError,
      value: reason,
    );
    if (depth != null) {
      await FlutterForegroundTask.saveData(
        key: TaskDataKeys.bufferDepth,
        value: depth,
      );
    }
  }

  static Future<void> recordFix() async {
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.lastFixAt,
      value: DateTime.now().toIso8601String(),
    );
  }

  /// When a batch last reached the server. `null` means never — which is a
  /// different and much worse fact than "a while ago", so the health screen says
  /// so explicitly.
  static Future<DateTime?> lastFlushAt() async {
    final raw =
        await FlutterForegroundTask.getData<String>(key: TaskDataKeys.lastPingAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// When the handset last produced a GPS fix, whether or not it was uploaded.
  /// Distinguishes "no signal" from "no GPS", which are fixed in different places.
  static Future<DateTime?> lastFixAt() async {
    final raw =
        await FlutterForegroundTask.getData<String>(key: TaskDataKeys.lastFixAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<String?> lastFlushError() async {
    return FlutterForegroundTask.getData<String>(key: TaskDataKeys.lastPingError);
  }

  static Future<int> bufferDepth() async {
    return await FlutterForegroundTask.getData<int>(
          key: TaskDataKeys.bufferDepth,
        ) ??
        0;
  }

  /// Called when duty ends, so a closed shift does not leave the health screen
  /// reporting a stale ping as a live fault.
  static Future<void> clear() async {
    await FlutterForegroundTask.removeData(key: TaskDataKeys.dutyName);
    await FlutterForegroundTask.removeData(key: TaskDataKeys.lastPingError);
  }

  /// Tell the service isolate whether a trip leg is open.
  ///
  /// The service uses it to choose its stationary keep-alive cadence: while a
  /// customer is watching a live map, a courier stuck in traffic must keep
  /// reporting or the marker dims. Written from the UI isolate the moment the
  /// courier taps "Start delivery", so it is correct before the next tick.
  static Future<void> writeLegOpen(bool open) async {
    await FlutterForegroundTask.saveData(
      key: TaskDataKeys.legOpen,
      value: open ? '1' : '0',
    );
  }
}
