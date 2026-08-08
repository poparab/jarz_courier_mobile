import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../core/constants/storage_keys.dart';
import '../../../core/constants/tracking_config.dart';
import '../../../core/diagnostics/error_reporter.dart';

/// A recorded acceptance of the location-sharing notice.
@immutable
class ConsentRecord {
  const ConsentRecord({required this.acceptedAt, required this.version});

  final DateTime acceptedAt;
  final String version;

  /// An acceptance of *older wording* is not consent to the current wording.
  /// Bump [TrackingConfig.consentVersion] and every courier is asked again.
  bool get isCurrent => version == TrackingConfig.consentVersion;
}

/// Stores the PDPL consent acceptance.
///
/// Egypt's PDPL requires informed consent for processing location data, and the
/// labour side matters at least as much: fleets that are caught tracking riders
/// off shift get sabotaged handsets and mysteriously flat batteries. So the notice
/// makes a specific, checkable promise — location only while a duty session is
/// open — and the app is built so that promise is true.
///
/// Recording *when* and *which version* is the part that makes it a defence
/// rather than a claim.
class ConsentStore {
  Future<Box<dynamic>?> _open() async {
    try {
      if (Hive.isBoxOpen(HiveBoxes.appSettings)) {
        return Hive.box(HiveBoxes.appSettings);
      }
      await Hive.initFlutter();
      return await Hive.openBox(HiveBoxes.appSettings);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'ConsentStore',
        summary: 'Consent storage unavailable; the notice will show every launch',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<ConsentRecord?> read() async {
    final box = await _open();
    final at = box?.get(HiveKeys.consentAcceptedAt);
    final version = box?.get(HiveKeys.consentVersion);
    if (at is! String || version is! String) return null;
    final parsed = DateTime.tryParse(at);
    if (parsed == null) return null;
    return ConsentRecord(acceptedAt: parsed, version: version);
  }

  Future<void> accept() async {
    final box = await _open();
    // If storage is unavailable the notice reappears next launch. That is the
    // right failure direction: showing it twice is harmless, skipping it is not.
    await box?.put(
      HiveKeys.consentAcceptedAt,
      DateTime.now().toIso8601String(),
    );
    await box?.put(HiveKeys.consentVersion, TrackingConfig.consentVersion);
  }

  @visibleForTesting
  Future<void> revoke() async {
    final box = await _open();
    await box?.delete(HiveKeys.consentAcceptedAt);
    await box?.delete(HiveKeys.consentVersion);
  }
}

final consentStoreProvider = Provider<ConsentStore>((ref) => ConsentStore());

/// Whether the current wording has been accepted. The router gates on this.
final consentAcceptedProvider = FutureProvider<bool>((ref) async {
  final record = await ref.watch(consentStoreProvider).read();
  return record?.isCurrent ?? false;
});
