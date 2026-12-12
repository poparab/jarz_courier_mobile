import 'package:flutter/foundation.dart';

/// One line of the item summary shown at the door.
@immutable
class StopItem {
  const StopItem({required this.description, required this.qty});

  final String description;
  final double qty;

  static StopItem fromJson(Map<String, dynamic> json) {
    return StopItem(
      description: (json['item_name'] ?? json['description'] ?? json['item_code'] ?? '')
          .toString(),
      qty: _number(json['qty']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'item_name': description,
        'qty': qty,
      };
}

/// One stop on today's run.
///
/// Backed by a **Sales Invoice**, not a trip line: the courier is assigned on
/// `Sales Invoice.custom_courier_party`, so the run sheet is a query over
/// submitted invoices in state `Out for Delivery`, branch-scoped
/// (COURIER_APP_SPEC.md §3). There is no stop document, no `Courier Run` in P1,
/// and `Delivery Trip` is not involved.
@immutable
class RunStop {
  const RunStop({
    required this.invoiceId,
    required this.customerName,
    this.displayId,
    this.sequence = 0,
    this.phone,
    this.addressText,
    this.landmark,
    this.latitude,
    this.longitude,
    this.amountToCollect = 0,
    this.isPaid = false,
    this.items = const <StopItem>[],
    this.notes,
    this.arrivedAt,
    this.deliveredAt,
    this.legStartedAt,
    this.legEndedAt,
    this.attemptNo = 0,
    this.failureReason,
    this.deliveryCodeRequired,
    this.pinSource,
    this.routePosition,
    this.eta,
    this.etaMinutes,
    this.lateBySec = 0,
  });

  /// Sales Invoice `name`. The id every API call is keyed on.
  final String invoiceId;

  /// The number staff and customers actually say out loud — the WooCommerce order
  /// id where there is one. Never show the raw invoice name to a courier if this
  /// is present; the two do not match and the customer only knows this one.
  final String? displayId;

  final String customerName;

  /// `custom_delivery_sequence`. 0 means unsequenced; those sort last.
  final int sequence;

  final String? phone;
  final String? addressText;
  final String? landmark;

  /// Resolved address pin, from the confidence ladder (COURIER_CONTRACTS.md §4).
  /// Null when the address has never been pinned — which is exactly the gap the
  /// door-pin database closes.
  final double? latitude;
  final double? longitude;

  /// What to collect at the door. **The server's figure**, never derived here.
  final double amountToCollect;

  /// Already paid online, so nothing to collect.
  final bool isPaid;

  final List<StopItem> items;
  final String? notes;

  final DateTime? arrivedAt;
  final DateTime? deliveredAt;

  /// `custom_leg_started_at` / `custom_leg_ended_at` — when the courier set off
  /// toward THIS customer, and when that drive ended.
  ///
  /// Not a delivery state. The leg exists only to decide who may watch the
  /// courier move: dispatch sends a whole trip Out for Delivery at once, so
  /// without it every customer in the slot would see the courier drive to the
  /// others first.
  final DateTime? legStartedAt;
  final DateTime? legEndedAt;

  /// `custom_delivery_attempt_no` — incremented on every failure.
  final int attemptNo;

  /// `custom_delivery_failure_reason`; a `Delivery Failure Reason` name. Present
  /// means the last attempt failed. Note the invoice **stays** in
  /// `Out for Delivery` — a failed delivery is not a state change
  /// (COURIER_CONTRACTS.md §5 invariant 4).
  final String? failureReason;

  /// The customer's 4-digit code must be entered to mark this delivered.
  ///
  /// **Tri-state on purpose.** `null` means the server did not say — an older
  /// `jarz_courier` that predates the delivery code. The UI shows no field in
  /// that case and relies on the server answering `DeliveryCodeRequired` if it
  /// turns out to be needed, so an old server can never lock a courier out.
  final bool? deliveryCodeRequired;

  /// `custom_geo_source` of the saved pin (`customer_pin`, `pos_link`, …). Null
  /// from an older server.
  final String? pinSource;

  /// 1-based place in the server's recommended route (`route_position`). Null
  /// when the order has no usable pin, or from a server that predates routing.
  final int? routePosition;

  /// Predicted arrival (`eta`, site-local, no zone) and minutes from the time the
  /// server computed it (`eta_minutes`). Null when the server had no start point.
  final DateTime? eta;
  final int? etaMinutes;

  /// Seconds the ETA runs past the order's delivery slot (`late_by_s`); 0 = on time.
  final int lateBySec;

  bool get isLate => lateBySec > 0;

  /// A copy without the predicted times, for a run sheet served from the cache:
  /// an ETA computed an hour ago is worse than none.
  RunStop withoutEta() => _copy(clearEta: true);

  bool get hasPin => latitude != null && longitude != null;
  bool get hasArrived => arrivedAt != null;
  bool get isDelivered => deliveredAt != null;

  /// Mirrors `jarz_pos.services.delivery_leg.is_leg_open`, including the tie:
  /// equal timestamps mean a leg opened and closed in the same save, which is
  /// what a delivered or failed outcome writes. Never `isAfter`-or-equal.
  bool get isLegOpen {
    final started = legStartedAt;
    if (started == null) return false;
    final ended = legEndedAt;
    if (ended == null) return true;
    return started.isAfter(ended);
  }
  bool get hasFailed => failureReason != null && failureReason!.isNotEmpty;

  /// What a courier calls the order.
  String get label => (displayId?.trim().isNotEmpty ?? false)
      ? displayId!.trim()
      : invoiceId;

  /// The server sends the address as a map (name, line1, line2, city, pin...);
  /// older payloads sent a plain string. Never print the map itself.
  static String? _addressText(Object? raw) {
    if (raw == null) return null;
    if (raw is Map) {
      final parts = <String>[
        for (final key in const <String>['line1', 'line2', 'city'])
          if ((raw[key]?.toString().trim() ?? '').isNotEmpty)
            raw[key].toString().trim(),
      ];
      return parts.isEmpty ? null : parts.join('، ');
    }
    final text = raw.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// Notes arrive as a list of rows (`{note|content|text: ...}`) or a string.
  static String? _notesText(Object? raw) {
    if (raw == null) return null;
    if (raw is List) {
      final lines = <String>[
        for (final row in raw)
          if (row is Map)
            (row['note'] ?? row['content'] ?? row['text'] ?? '').toString().trim()
          else
            row.toString().trim(),
      ]..removeWhere((line) => line.isEmpty);
      return lines.isEmpty ? null : lines.join('\n');
    }
    final text = raw.toString().trim();
    return text.isEmpty ? null : text;
  }

  static RunStop fromJson(Map<String, dynamic> json) {
    return RunStop(
      // get_my_run / get_stop_detail send the Sales Invoice name as `invoice`.
      // Reading only `invoice_id` / `name` left every stop with an empty id, so a
      // tap pushed `/run/` - the list itself - and the order never opened.
      invoiceId:
          (json['invoice_id'] ?? json['invoice'] ?? json['name'] ?? '').toString(),
      displayId: json['display_id']?.toString() ??
          json['woo_order_id']?.toString() ??
          json['order_id']?.toString(),
      customerName:
          (json['customer_name'] ?? json['customer'] ?? '').toString(),
      sequence: _int(json['sequence'] ?? json['custom_delivery_sequence']),
      phone: json['phone']?.toString() ?? json['mobile_no']?.toString(),
      addressText: json['address_text']?.toString() ?? _addressText(json['address']),
      landmark: json['landmark']?.toString(),
      latitude: _nullableNumber(json['latitude'] ??
          (json['address'] is Map ? (json['address'] as Map)['latitude'] : null)),
      longitude: _nullableNumber(json['longitude'] ??
          (json['address'] is Map ? (json['address'] as Map)['longitude'] : null)),
      amountToCollect:
          _number(json['amount_to_collect'] ?? json['outstanding_amount']),
      isPaid: json['is_paid'] == true || json['is_paid'] == 1,
      items: (json['items'] is List)
          ? (json['items'] as List)
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => StopItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <StopItem>[],
      notes: _notesText(json['notes']),
      arrivedAt: _date(json['arrived_at']),
      deliveredAt: _date(json['delivered_at']),
      legStartedAt: _date(json['leg_started_at']),
      legEndedAt: _date(json['leg_ended_at']),
      attemptNo: _int(json['attempt_no'] ?? json['custom_delivery_attempt_no']),
      failureReason: json['failure_reason']?.toString(),
      routePosition: _nullableInt(json['route_position']),
      eta: _date(json['eta']),
      etaMinutes: _nullableInt(json['eta_minutes']),
      lateBySec: _int(json['late_by_s']),
      pinSource: json['pin_source']?.toString() ??
          (json['address'] is Map
              ? ((json['address'] as Map)['pin_source'] ??
                      (json['address'] as Map)['geo_source'])
                  ?.toString()
              : null),
      deliveryCodeRequired: switch (json['delivery_code_required']) {
        true || 1 => true,
        false || 0 => false,
        _ => null,
      },
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'invoice_id': invoiceId,
        if (displayId != null) 'display_id': displayId,
        'customer_name': customerName,
        'sequence': sequence,
        if (phone != null) 'phone': phone,
        if (addressText != null) 'address_text': addressText,
        if (landmark != null) 'landmark': landmark,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        'amount_to_collect': amountToCollect,
        'is_paid': isPaid,
        'items': items.map((e) => e.toJson()).toList(),
        if (notes != null) 'notes': notes,
        if (arrivedAt != null) 'arrived_at': arrivedAt!.toIso8601String(),
        if (deliveredAt != null) 'delivered_at': deliveredAt!.toIso8601String(),
        if (legStartedAt != null)
          'leg_started_at': legStartedAt!.toIso8601String(),
        if (legEndedAt != null) 'leg_ended_at': legEndedAt!.toIso8601String(),
        'attempt_no': attemptNo,
        if (failureReason != null) 'failure_reason': failureReason,
        if (deliveryCodeRequired != null)
          'delivery_code_required': deliveryCodeRequired,
        if (pinSource != null) 'pin_source': pinSource,
        if (routePosition != null) 'route_position': routePosition,
        if (eta != null) 'eta': eta!.toIso8601String(),
        if (etaMinutes != null) 'eta_minutes': etaMinutes,
        'late_by_s': lateBySec,
      };

  /// Local echo of a transition, so the card updates the instant the courier taps
  /// even when the write is queued. The server remains the source of truth on the
  /// next refresh.
  RunStop withLocalArrival(DateTime at) => _copy(arrivedAt: at);

  /// Optimistic open, so the button flips the moment the courier taps it even
  /// with no signal. The queued `start_leg` is what actually opens the map.
  RunStop withLocalLegStart(DateTime at) =>
      _copy(legStartedAt: at, legEndedAt: DateTime.fromMillisecondsSinceEpoch(0));

  RunStop withLocalLegEnd(DateTime at) => _copy(legEndedAt: at);

  RunStop withLocalDelivery(DateTime at) =>
      _copy(deliveredAt: at, legEndedAt: at);

  RunStop withLocalFailure(String reason) =>
      _copy(failureReason: reason, attemptNo: attemptNo + 1);

  RunStop _copy({
    DateTime? arrivedAt,
    DateTime? deliveredAt,
    DateTime? legStartedAt,
    DateTime? legEndedAt,
    String? failureReason,
    int? attemptNo,
    bool clearEta = false,
  }) {
    return RunStop(
      invoiceId: invoiceId,
      displayId: displayId,
      customerName: customerName,
      sequence: sequence,
      phone: phone,
      addressText: addressText,
      landmark: landmark,
      latitude: latitude,
      longitude: longitude,
      amountToCollect: amountToCollect,
      isPaid: isPaid,
      items: items,
      notes: notes,
      arrivedAt: arrivedAt ?? this.arrivedAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      legStartedAt: legStartedAt ?? this.legStartedAt,
      legEndedAt: legEndedAt ?? this.legEndedAt,
      attemptNo: attemptNo ?? this.attemptNo,
      failureReason: failureReason ?? this.failureReason,
      deliveryCodeRequired: deliveryCodeRequired,
      pinSource: pinSource,
      routePosition: routePosition,
      eta: clearEta ? null : eta,
      etaMinutes: clearEta ? null : etaMinutes,
      lateBySec: clearEta ? 0 : lateBySec,
    );
  }

  /// Run order: delivered ones pushed to the bottom so the next job is always at
  /// the top. Among the rest, the server's route order (`route_position`) wins
  /// when present, with unroutable stops after it; otherwise sequenced stops
  /// first in sequence order, unsequenced after.
  static int compare(RunStop a, RunStop b) {
    if (a.isDelivered != b.isDelivered) return a.isDelivered ? 1 : -1;
    final aPos = a.routePosition;
    final bPos = b.routePosition;
    if (aPos != null && bPos != null) {
      if (aPos != bPos) return aPos.compareTo(bPos);
    } else if (aPos != null || bPos != null) {
      return aPos != null ? -1 : 1;
    }
    final aSeq = a.sequence == 0 ? 1 << 30 : a.sequence;
    final bSeq = b.sequence == 0 ? 1 << 30 : b.sequence;
    if (aSeq != bSeq) return aSeq.compareTo(bSeq);
    return a.invoiceId.compareTo(b.invoiceId);
  }
}

/// A seeded `Delivery Failure Reason` (COURIER_CONTRACTS.md §6).
///
/// **Always fetched, never hardcoded.** The seed set is create-only on
/// `after_migrate` and changes without an app release; a baked-in list would drift
/// and `_resolve_failure_reason` would reject the stale codes with an error the
/// courier cannot act on.
@immutable
class FailureReason {
  const FailureReason({
    required this.name,
    required this.code,
    required this.labelEn,
    required this.labelAr,
    this.nextAction,
  });

  /// The DocType `name` — this is the value written to
  /// `custom_delivery_failure_reason`.
  final String name;

  final String code;
  final String labelEn;
  final String labelAr;

  /// `Reschedule` | `Return` | `Cancel`. Informational for the courier; the
  /// consequence is decided by the office.
  final String? nextAction;

  /// The label for the given locale, with a graceful fall-through: a reason seeded
  /// without an Arabic label must still be selectable.
  String labelFor(String localeName) {
    if (localeName == 'ar' && labelAr.trim().isNotEmpty) return labelAr;
    if (labelEn.trim().isNotEmpty) return labelEn;
    return code;
  }

  static FailureReason fromJson(Map<String, dynamic> json) {
    return FailureReason(
      name: (json['name'] ?? json['code'] ?? '').toString(),
      code: (json['code'] ?? json['name'] ?? '').toString(),
      labelEn: (json['label_en'] ?? '').toString(),
      labelAr: (json['label_ar'] ?? '').toString(),
      nextAction: json['next_action']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'code': code,
        'label_en': labelEn,
        'label_ar': labelAr,
        if (nextAction != null) 'next_action': nextAction,
      };
}

DateTime? _date(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

double _number(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

double? _nullableNumber(Object? value) {
  if (value == null) return null;
  if (value is num) {
    // A literal 0/0 pin is Frappe's Float default, not a location in the Gulf of
    // Guinea. Treat it as "no pin".
    return value == 0 ? null : value.toDouble();
  }
  final parsed = double.tryParse(value.toString());
  if (parsed == null || parsed == 0) return null;
  return parsed;
}

int? _nullableInt(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
