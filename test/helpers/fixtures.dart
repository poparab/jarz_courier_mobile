import 'package:jarz_courier/src/core/offline/queued_action.dart';
import 'package:jarz_courier/src/features/account/data/models/courier_statement.dart';
import 'package:jarz_courier/src/features/run/data/models/run_stop.dart';

/// Builders for the objects most tests need, so a test that cares about one field
/// does not have to spell out ten.
QueuedAction queuedAction({
  String id = 'action-1',
  ActionKind kind = ActionKind.markArrived,
  String endpoint = '/api/method/jarz_courier.api.run.mark_arrived',
  Map<String, dynamic>? payload,
  String requestId = 'req-1',
  DateTime? createdAt,
  QueuedActionStatus status = QueuedActionStatus.pending,
  int attempts = 0,
  String? filePath,
  String? label,
}) {
  return QueuedAction(
    id: id,
    kind: kind,
    endpoint: endpoint,
    payload: payload ?? <String, dynamic>{'invoice_id': 'SI-0001'},
    requestId: requestId,
    createdAt: createdAt ?? DateTime(2026, 8, 8, 9),
    status: status,
    attempts: attempts,
    filePath: filePath,
    label: label,
  );
}

/// A run-sheet payload shaped the way `get_my_run` returns it.
Map<String, dynamic> runStopJson({
  String invoiceId = 'ACC-SINV-2026-00001',
  String? displayId = '16834',
  String customer = 'Ahmed Mahmoud',
  int sequence = 1,
  String? phone = '01012345678',
  double? latitude = 30.0444,
  double? longitude = 31.2357,
  double amount = 250,
  bool isPaid = false,
  String? arrivedAt,
  String? deliveredAt,
  int attemptNo = 0,
  String? failureReason,
}) {
  return <String, dynamic>{
    'invoice_id': invoiceId,
    'display_id': displayId,
    'customer_name': customer,
    'sequence': sequence,
    'phone': phone,
    'address_text': '12 Sharia Nasr, Heliopolis',
    'landmark': 'Next to the pharmacy',
    'latitude': latitude,
    'longitude': longitude,
    'amount_to_collect': amount,
    'is_paid': isPaid,
    'items': <Map<String, dynamic>>[
      <String, dynamic>{'item_name': 'Jar 500g', 'qty': 2},
    ],
    'notes': 'Ring the top bell',
    'arrived_at': arrivedAt,
    'delivered_at': deliveredAt,
    'attempt_no': attemptNo,
    'failure_reason': failureReason,
  };
}

RunStop runStop({
  String invoiceId = 'ACC-SINV-2026-00001',
  int sequence = 1,
  double amount = 250,
  bool isPaid = false,
  String? deliveredAt,
}) {
  return RunStop.fromJson(
    runStopJson(
      invoiceId: invoiceId,
      sequence: sequence,
      amount: amount,
      isPaid: isPaid,
      deliveredAt: deliveredAt,
    ),
  );
}

Map<String, dynamic> statementJson() => <String, dynamic>{
      'unsettled_balance': 1750.5,
      'collected_today': 980,
      'fees_earned': 145,
      'deductions': 20,
      'expected_cash': 1200,
      'as_of': '2026-08-08T14:00:00',
      'settlements': <Map<String, dynamic>>[
        <String, dynamic>{
          'reference': 'CT-0001',
          'amount': 500,
          'posted_on': '2026-08-07T18:00:00',
          'journal_entry': 'ACC-JV-2026-00042',
          'description': 'Cash handover',
        },
      ],
      'deposits': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'CDEP-00001',
          'amount': 500,
          'method': 'InstaPay',
          'status': 'Pending',
          'reference': 'IP-99887',
          'declared_on': '2026-08-08T13:00:00',
        },
      ],
    };

CourierStatement statement() => CourierStatement.fromJson(statementJson());
