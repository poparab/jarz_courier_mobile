import 'package:flutter/foundation.dart';

/// One settled line in the courier's history.
@immutable
class SettlementEntry {
  const SettlementEntry({
    required this.reference,
    required this.amount,
    this.postedOn,
    this.journalEntry,
    this.description,
  });

  final String reference;
  final double amount;
  final DateTime? postedOn;

  /// The `Journal Entry` `jarz_pos` posted. Shown as an opaque reference the
  /// courier can quote — never as a link, and never interpreted client-side.
  final String? journalEntry;

  final String? description;

  static SettlementEntry fromJson(Map<String, dynamic> json) {
    return SettlementEntry(
      reference: (json['reference'] ?? json['name'] ?? '').toString(),
      amount: _number(json['amount']),
      postedOn: _date(json['posted_on'] ?? json['posting_date']),
      journalEntry: json['journal_entry']?.toString(),
      description: json['description']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'reference': reference,
        'amount': amount,
        if (postedOn != null) 'posted_on': postedOn!.toIso8601String(),
        if (journalEntry != null) 'journal_entry': journalEntry,
        if (description != null) 'description': description,
      };
}

/// A `Courier Deposit Declaration`.
@immutable
class DepositDeclaration {
  const DepositDeclaration({
    required this.name,
    required this.amount,
    required this.method,
    required this.status,
    this.reference,
    this.declaredOn,
    this.rejectionReason,
  });

  final String name;
  final double amount;

  /// `Cash Handover` | `InstaPay`.
  final String method;

  /// `Pending` | `Confirmed` | `Rejected`.
  final String status;

  final String? reference;
  final DateTime? declaredOn;
  final String? rejectionReason;

  static DepositDeclaration fromJson(Map<String, dynamic> json) {
    return DepositDeclaration(
      name: (json['name'] ?? '').toString(),
      amount: _number(json['amount']),
      method: (json['method'] ?? '').toString(),
      status: (json['status'] ?? 'Pending').toString(),
      reference: json['reference']?.toString(),
      declaredOn: _date(json['declared_on']),
      rejectionReason: json['rejection_reason']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'amount': amount,
        'method': method,
        'status': status,
        if (reference != null) 'reference': reference,
        if (declaredOn != null) 'declared_on': declaredOn!.toIso8601String(),
        if (rejectionReason != null) 'rejection_reason': rejectionReason,
      };
}

/// C7 — the courier's own statement.
///
/// ## Read-only, and nothing is computed here
///
/// Every figure is displayed exactly as `jarz_courier.api.statement.get_statement`
/// returns it. There is no client-side arithmetic anywhere in this class — not even
/// `unsettled = collected - settled`, which looks harmless and is not.
///
/// Two reasons. First, `Courier Transaction` is the settlement source of truth and
/// the ledger has rules the handset does not know (commission, VAT, freight,
/// partner splits, InstaPay timing). Second, a number on a courier's phone that
/// disagrees with the number in the office by five pounds destroys trust in the
/// whole app, and the courier is standing in front of a manager when it happens.
///
/// `jarz_courier` never writes GL — the deposit declaration is the only write on
/// the money path, and even that is a *claim* until a manager confirms it.
@immutable
class CourierStatement {
  const CourierStatement({
    this.unsettledBalance = 0,
    this.collectedToday = 0,
    this.feesEarned = 0,
    this.deductions = 0,
    this.expectedCash = 0,
    this.settlements = const <SettlementEntry>[],
    this.deposits = const <DepositDeclaration>[],
    this.asOf,
  });

  /// What the courier still owes the company (or is owed).
  final double unsettledBalance;

  final double collectedToday;

  /// Delivery fees the courier has earned.
  final double feesEarned;

  final double deductions;

  /// Cash the courier should be physically holding right now.
  final double expectedCash;

  final List<SettlementEntry> settlements;
  final List<DepositDeclaration> deposits;

  /// When the server produced these figures. Shown so a cached statement is never
  /// mistaken for a live one.
  final DateTime? asOf;

  List<DepositDeclaration> get pendingDeposits =>
      deposits.where((d) => d.status == 'Pending').toList();

  static CourierStatement fromJson(Map<String, dynamic> json) {
    return CourierStatement(
      unsettledBalance: _number(json['unsettled_balance']),
      collectedToday: _number(json['collected_today']),
      feesEarned: _number(json['fees_earned']),
      deductions: _number(json['deductions']),
      expectedCash: _number(json['expected_cash']),
      settlements: (json['settlements'] is List)
          ? (json['settlements'] as List)
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => SettlementEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <SettlementEntry>[],
      deposits: (json['deposits'] is List)
          ? (json['deposits'] as List)
              .whereType<Map<dynamic, dynamic>>()
              .map((e) =>
                  DepositDeclaration.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <DepositDeclaration>[],
      asOf: _date(json['as_of']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'unsettled_balance': unsettledBalance,
        'collected_today': collectedToday,
        'fees_earned': feesEarned,
        'deductions': deductions,
        'expected_cash': expectedCash,
        'settlements': settlements.map((e) => e.toJson()).toList(),
        'deposits': deposits.map((e) => e.toJson()).toList(),
        if (asOf != null) 'as_of': asOf!.toIso8601String(),
      };
}

/// Hand-over methods, matching `Courier Deposit Declaration.method`.
enum DepositMethod {
  cash('Cash Handover'),
  instapay('InstaPay');

  const DepositMethod(this.wireName);

  final String wireName;
}

DateTime? _date(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

double _number(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}
