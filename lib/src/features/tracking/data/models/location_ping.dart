import 'package:flutter/foundation.dart';

/// One buffered location fix.
///
/// Ping ingest is Redis-only server-side (COURIER_APP_SPEC.md B7) — no ORM
/// writes — so the payload is deliberately tiny and flat.
///
/// [capturedAt] is the handset clock at the moment of the fix, **not** the moment
/// of upload. A courier who crosses a dead zone flushes an hour of fixes at once;
/// stamping them on arrival would draw a straight line through the desert.
@immutable
class LocationPing {
  const LocationPing({
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
    this.accuracyM = 0,
    this.speedMps,
    this.headingDeg,
    this.isMocked = false,
    this.batteryPct,
    this.stationary = false,
  });

  final double latitude;
  final double longitude;
  final DateTime capturedAt;

  /// Metres. `0` means "not reported" — never "accurate to 0 m". Same convention
  /// as `Address.custom_geo_accuracy_m` (COURIER_CONTRACTS.md §3), so a consumer
  /// that trusts the number does not silently corrupt a distance calculation.
  final double accuracyM;

  final double? speedMps;
  final double? headingDeg;

  /// The handset reported a mock provider. Stored, flagged, never trusted.
  final bool isMocked;

  final int? batteryPct;

  /// A keep-alive emitted while parked rather than a real movement fix.
  final bool stationary;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'latitude': latitude,
        'longitude': longitude,
        'captured_at': capturedAt.toUtc().toIso8601String(),
        'accuracy_m': accuracyM,
        if (speedMps != null) 'speed_mps': speedMps,
        if (headingDeg != null) 'heading_deg': headingDeg,
        'is_mocked': isMocked,
        if (batteryPct != null) 'battery_pct': batteryPct,
        'stationary': stationary,
      };

  static LocationPing fromJson(Map<String, dynamic> json) {
    return LocationPing(
      latitude: _num(json['latitude']),
      longitude: _num(json['longitude']),
      capturedAt: DateTime.tryParse((json['captured_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      accuracyM: _num(json['accuracy_m']),
      speedMps: json['speed_mps'] == null ? null : _num(json['speed_mps']),
      headingDeg: json['heading_deg'] == null ? null : _num(json['heading_deg']),
      isMocked: json['is_mocked'] == true,
      batteryPct: (json['battery_pct'] as num?)?.toInt(),
      stationary: json['stationary'] == true,
    );
  }

  static double _num(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}

/// A point captured at the door, at the moment of delivery.
///
/// This is the door-pin database and the single most valuable thing the app
/// produces, so it is a distinct type from [LocationPing]: a POD fix is captured
/// in the **foreground**, synchronously, with the courier standing still, and it
/// carries stricter expectations than a background breadcrumb.
@immutable
class DeliveryFix {
  const DeliveryFix({
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.capturedAt,
    this.isMocked = false,
  });

  final double latitude;
  final double longitude;
  final double accuracyM;
  final DateTime capturedAt;
  final bool isMocked;

  /// `0` means unknown, so it can never be read as "perfect". Mirrors
  /// `services.geo_resolution.accuracy_is_known()` on the backend.
  bool get accuracyIsKnown => accuracyM > 0;

  Map<String, dynamic> toPayload() => <String, dynamic>{
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_m': accuracyM,
        'is_mocked': isMocked,
      };
}
