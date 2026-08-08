import 'package:flutter/foundation.dart';

/// Mirrors the `Courier Duty` DocType.
///
/// Field names are the DocType's fieldnames verbatim, because those *are* the
/// wire contract — Frappe drops form keys it does not recognise without raising,
/// so a "close enough" name here shows up as a silently unset column.
@immutable
class DutySession {
  const DutySession({
    required this.name,
    required this.status,
    required this.branch,
    this.startTime,
    this.endTime,
    this.vehicle,
    this.vehiclePlate,
    this.openingFloat = 0,
    this.closingCash,
    this.notes,
  });

  final String name;

  /// `Open` | `Closed` | `Cancelled`.
  final String status;

  /// POS Profile name.
  final String branch;

  final DateTime? startTime;
  final DateTime? endTime;
  final String? vehicle;
  final String? vehiclePlate;
  final double openingFloat;
  final double? closingCash;
  final String? notes;

  bool get isOpen => status == 'Open';

  static DutySession fromJson(Map<String, dynamic> json) {
    return DutySession(
      name: (json['name'] ?? '').toString(),
      status: (json['status'] ?? 'Open').toString(),
      branch: (json['branch'] ?? '').toString(),
      startTime: _date(json['start_time']),
      endTime: _date(json['end_time']),
      vehicle: json['vehicle']?.toString(),
      vehiclePlate: json['vehicle_plate']?.toString(),
      openingFloat: _number(json['opening_float']),
      closingCash:
          json['closing_cash'] == null ? null : _number(json['closing_cash']),
      notes: json['notes']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'status': status,
        'branch': branch,
        if (startTime != null) 'start_time': startTime!.toIso8601String(),
        if (endTime != null) 'end_time': endTime!.toIso8601String(),
        if (vehicle != null) 'vehicle': vehicle,
        if (vehiclePlate != null) 'vehicle_plate': vehiclePlate,
        'opening_float': openingFloat,
        if (closingCash != null) 'closing_cash': closingCash,
        if (notes != null) 'notes': notes,
      };
}

/// The reconciliation figures shown when closing a shift.
///
/// **Every number here is the server's.** Nothing is added up on the handset —
/// a courier's phone must never be a source of truth for money, and a
/// client-computed total that disagrees with the ledger is worse than no total.
@immutable
class DutySummary {
  const DutySummary({
    this.stopsTotal = 0,
    this.stopsDelivered = 0,
    this.stopsFailed = 0,
    this.expectedCash = 0,
    this.declaredCash = 0,
    this.openingFloat = 0,
  });

  final int stopsTotal;
  final int stopsDelivered;
  final int stopsFailed;

  /// What the ledger says the courier should be holding.
  final double expectedCash;

  /// What the courier has already declared as handed over.
  final double declaredCash;

  final double openingFloat;

  static DutySummary fromJson(Map<String, dynamic> json) {
    return DutySummary(
      stopsTotal: _int(json['stops_total']),
      stopsDelivered: _int(json['stops_delivered']),
      stopsFailed: _int(json['stops_failed']),
      expectedCash: _number(json['expected_cash']),
      declaredCash: _number(json['declared_cash']),
      openingFloat: _number(json['opening_float']),
    );
  }
}

/// Vehicle presets. Free text on the DocType (`Data`), so these are only
/// suggestions — a courier on a borrowed tuk-tuk can still type something else.
abstract final class VehicleOptions {
  static const List<String> all = <String>[
    'Motorcycle',
    'Bicycle',
    'Car',
    'Van',
    'On foot',
  ];
}

DateTime? _date(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

double _number(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
