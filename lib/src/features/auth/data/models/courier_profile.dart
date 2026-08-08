import 'package:flutter/foundation.dart';

/// Who the logged-in courier is, as the backend resolves them.
///
/// Identity is `Employee.user_id` → courier party (COURIER_APP_SPEC.md A5), so
/// the client never sends its own party: it reads back what the server decided.
/// Anything that *looks* like client-supplied identity here would be a security
/// hole and a second source of truth.
///
/// Hand-written `fromJson` — no Freezed, no build_runner. The payloads are small
/// and tolerant parsing (missing key → null, never a crash) matters more than
/// generated `==`.
@immutable
class CourierProfile {
  const CourierProfile({
    required this.user,
    required this.partyType,
    required this.party,
    this.courierName,
    this.branch,
    this.phone,
    this.deviceBound = false,
    this.deviceId,
  });

  /// Frappe user id (email) of the session.
  final String user;

  /// `Employee` or `Supplier` — matches `Sales Invoice.custom_courier_party_type`.
  final String partyType;

  /// The courier party name. Matches `Sales Invoice.custom_courier_party`.
  final String party;

  final String? courierName;

  /// POS Profile name. The courier's branch scope; also what
  /// `Courier Duty.branch` must be set to.
  final String? branch;

  final String? phone;

  /// Whether *this* handset is the active bound device.
  final bool deviceBound;
  final String? deviceId;

  String get displayName => courierName?.trim().isNotEmpty == true
      ? courierName!.trim()
      : party;

  CourierProfile copyWith({bool? deviceBound, String? deviceId}) {
    return CourierProfile(
      user: user,
      partyType: partyType,
      party: party,
      courierName: courierName,
      branch: branch,
      phone: phone,
      deviceBound: deviceBound ?? this.deviceBound,
      deviceId: deviceId ?? this.deviceId,
    );
  }

  static CourierProfile fromJson(Map<String, dynamic> json) {
    return CourierProfile(
      user: (json['user'] ?? '').toString(),
      partyType: (json['party_type'] ?? 'Employee').toString(),
      party: (json['party'] ?? '').toString(),
      courierName: json['courier_name']?.toString() ??
          json['employee_name']?.toString(),
      branch: json['branch']?.toString(),
      phone: json['phone']?.toString() ?? json['mobile_no']?.toString(),
      deviceBound: json['device_bound'] == true || json['is_active'] == 1,
      deviceId: json['device_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'user': user,
        'party_type': partyType,
        'party': party,
        if (courierName != null) 'courier_name': courierName,
        if (branch != null) 'branch': branch,
        if (phone != null) 'phone': phone,
        'device_bound': deviceBound,
        if (deviceId != null) 'device_id': deviceId,
      };
}

/// Why a sign-in attempt did not produce a usable session.
///
/// Each maps to a distinct sentence a courier can act on. "Login failed" for all
/// four is what generates support calls that end in "give me the phone".
enum AuthFailureKind {
  /// Wrong phone or PIN.
  badCredentials,

  /// Credentials were fine but the user is not a courier — no `Employee.user_id`
  /// link, or no `POS Profile User` row. The backend's onboarding validator names
  /// the missing record; we surface the localised version.
  notACourier,

  /// Another handset holds the active binding. Needs a force-unbind from Desk.
  deviceBoundElsewhere,

  /// Could not reach the server. Login is the one flow that genuinely cannot work
  /// offline — there is no session to replay against.
  offline,

  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.kind, {this.reason});

  final AuthFailureKind kind;

  /// English server reason, for logs only.
  final String? reason;

  @override
  String toString() => 'AuthFailure(${kind.name}): ${reason ?? '-'}';
}
