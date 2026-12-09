import 'package:latlong2/latlong.dart';

/// Metres between two coordinates (great-circle).
double metresBetween(double lat1, double lng1, double lat2, double lng2) {
  return const Distance().as(
    LengthUnit.Meter,
    LatLng(lat1, lng1),
    LatLng(lat2, lng2),
  );
}

/// Whether the courier should be asked "is the customer somewhere else?".
///
/// Returns the rounded distance in metres when the current fix is farther than
/// [thresholdM] from the saved pin, and null otherwise — including whenever
/// there is nothing trustworthy to compare: no pin, no fix, or a mocked fix.
/// It only ever *asks*; it never blocks a delivery.
int? farFromPinMetres({
  required double? pinLat,
  required double? pinLng,
  required double? fixLat,
  required double? fixLng,
  required int thresholdM,
  bool fixIsMocked = false,
}) {
  if (fixIsMocked) return null;
  if (pinLat == null || pinLng == null || fixLat == null || fixLng == null) {
    return null;
  }
  if (pinLat == 0 && pinLng == 0) return null;
  final metres = metresBetween(pinLat, pinLng, fixLat, fixLng);
  return metres > thresholdM ? metres.round() : null;
}
