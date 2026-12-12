import 'package:flutter/foundation.dart';

/// The `route` block of `get_my_run` (topic courier-route-eta).
///
/// Every field is optional: an older server sends no block at all, and the
/// server sends `null` when its planner failed. The run sheet must never depend
/// on this being present.
@immutable
class RouteSummary {
  const RouteSummary({
    this.engine,
    this.totalDurationS,
    this.totalDistanceM,
    this.finishAt,
    this.savingS,
    this.originSource,
  });

  /// `osrm` (road matrix) or `haversine` (straight-line fallback, approximate).
  final String? engine;

  /// Driving plus handover time, origin to the last stop.
  final double? totalDurationS;
  final double? totalDistanceM;

  /// Null when the server had no origin (no live fix).
  final DateTime? finishAt;

  /// Seconds the optimised order saves over the list order. Never negative.
  final double? savingS;

  /// `live_fix` | `branch` | `none`.
  final String? originSource;

  bool get isApproximate => engine == 'haversine';

  static RouteSummary? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final origin = json['origin'];
    return RouteSummary(
      engine: json['engine']?.toString(),
      totalDurationS: _num(json['total_duration_s']),
      totalDistanceM: _num(json['total_distance_m']),
      finishAt: json['finish_at'] == null
          ? null
          : DateTime.tryParse(json['finish_at'].toString()),
      savingS: _num(json['saving_s']),
      originSource: origin is Map ? origin['source']?.toString() : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (engine != null) 'engine': engine,
        if (totalDurationS != null) 'total_duration_s': totalDurationS,
        if (totalDistanceM != null) 'total_distance_m': totalDistanceM,
        if (finishAt != null) 'finish_at': finishAt!.toIso8601String(),
        if (savingS != null) 'saving_s': savingS,
        if (originSource != null)
          'origin': <String, dynamic>{'source': originSource},
      };
}

double? _num(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}
