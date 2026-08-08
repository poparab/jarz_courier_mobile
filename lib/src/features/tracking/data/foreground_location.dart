import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/diagnostics/error_reporter.dart';
import 'models/location_ping.dart';

/// One-shot, foreground GPS capture — the door pin.
///
/// This is the most valuable single thing the app does. Everything else about a
/// delivery (who signed, what photo, when) exists elsewhere in the business;
/// **where the door actually is** exists nowhere else, and once captured it
/// compounds for every future order to that address (COURIER_APP_SPEC.md §3, A4,
/// B5).
///
/// So it is treated differently from a background breadcrumb:
///
/// * It is captured in the foreground, with the courier standing still, at the
///   moment they confirm delivery — not sampled from the last background fix,
///   which could be 80 m back down the street.
/// * It is best-effort with a timeout. A courier in a stairwell with no sky must
///   still be able to complete the delivery; a missing pin is a lost data point,
///   a blocked delivery is a lost order.
/// * `isMocked` is carried through verbatim. A mocked fix is stored and flagged so
///   consensus (B5) can exclude it, rather than dropped — dropping it hides the
///   fraud.
class ForegroundLocationService {
  ForegroundLocationService();

  /// How long to wait for a fix before giving up. Long enough for a cold GPS lock
  /// outdoors, short enough that a courier does not stand at a door watching a
  /// spinner.
  static const Duration timeout = Duration(seconds: 12);

  /// Ensures permission, then takes one fix. Returns null when it cannot.
  Future<DeliveryFix?> capture() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        // While-in-use only. Nothing in this app asks for background location.
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return null;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.best,
          // No distance filter: this is a deliberate single sample, not a stream.
          distanceFilter: 0,
          timeLimit: timeout,
        ),
      );

      return DeliveryFix(
        latitude: position.latitude,
        longitude: position.longitude,
        // geolocator reports 0 when the platform gives no estimate. Keep the 0 —
        // it means "unknown" throughout this codebase and on the backend, and
        // inventing a number here would corrupt the consensus calculation.
        accuracyM: position.accuracy,
        capturedAt: position.timestamp,
        isMocked: position.isMocked,
      );
    } catch (error, stackTrace) {
      // Includes TimeoutException. Never rethrow: a delivery must be completable
      // without a fix.
      ErrorReporter.instance.capture(
        source: 'ForegroundLocationService.capture',
        summary: 'Could not capture a delivery fix; delivery proceeds without one',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }
}

final foregroundLocationServiceProvider =
    Provider<ForegroundLocationService>((ref) {
  return ForegroundLocationService();
});
