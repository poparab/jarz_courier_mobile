import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/account/data/models/courier_statement.dart';

import '../../helpers/fixtures.dart';

void main() {
  group('CourierStatement', () {
    test('parses every figure verbatim from the server payload', () {
      final s = statement();

      expect(s.unsettledBalance, 1750.5);
      expect(s.collectedToday, 980);
      expect(s.feesEarned, 145);
      expect(s.deductions, 20);
      expect(s.expectedCash, 1200);
      expect(s.asOf, isNotNull);
    });

    test('does NOT derive unsettled from collected minus settled', () {
      // The one invariant that matters most in this feature. `Courier Transaction`
      // is the settlement source of truth and the ledger applies rules the handset
      // does not know (commission, VAT, freight, partner splits, InstaPay timing).
      // A figure computed here that disagrees with the office by five pounds
      // destroys trust in the whole app.
      final s = CourierStatement.fromJson(<String, dynamic>{
        'unsettled_balance': 999,
        'collected_today': 100,
        'fees_earned': 10,
        'deductions': 5,
        'expected_cash': 50,
      });

      expect(s.unsettledBalance, 999);
      expect(s.unsettledBalance, isNot(100 - 10 - 5));
      expect(s.unsettledBalance, isNot(100 + 10 - 5));
    });

    test('parses settlement history including the journal entry reference', () {
      final entry = statement().settlements.single;
      expect(entry.reference, 'CT-0001');
      expect(entry.amount, 500);
      expect(entry.journalEntry, 'ACC-JV-2026-00042');
      expect(entry.postedOn, isNotNull);
    });

    test('parses deposit declarations and their status', () {
      final deposit = statement().deposits.single;
      expect(deposit.name, 'CDEP-00001');
      expect(deposit.amount, 500);
      expect(deposit.method, 'InstaPay');
      expect(deposit.status, 'Pending');
      expect(deposit.reference, 'IP-99887');
    });

    test('pendingDeposits filters to Pending only', () {
      final s = CourierStatement.fromJson(<String, dynamic>{
        'deposits': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'a', 'amount': 1, 'status': 'Pending'},
          <String, dynamic>{'name': 'b', 'amount': 2, 'status': 'Confirmed'},
          <String, dynamic>{'name': 'c', 'amount': 3, 'status': 'Rejected'},
        ],
      });
      expect(s.pendingDeposits.map((d) => d.name), <String>['a']);
    });

    test('an empty payload yields zeros, not nulls or a crash', () {
      final s = CourierStatement.fromJson(<String, dynamic>{});
      expect(s.unsettledBalance, 0);
      expect(s.settlements, isEmpty);
      expect(s.deposits, isEmpty);
      // asOf is stamped locally so the UI can always say how fresh the figures are.
      expect(s.asOf, isNotNull);
    });

    test('numeric strings from the server are coerced', () {
      // Frappe returns Currency as a string in some serialisation paths.
      final s = CourierStatement.fromJson(<String, dynamic>{
        'unsettled_balance': '1234.56',
        'collected_today': '10',
      });
      expect(s.unsettledBalance, closeTo(1234.56, 0.001));
      expect(s.collectedToday, 10);
    });

    test('round-trips through JSON for the offline cache', () {
      final restored = CourierStatement.fromJson(statement().toJson());
      expect(restored.unsettledBalance, 1750.5);
      expect(restored.settlements, hasLength(1));
      expect(restored.deposits, hasLength(1));
      expect(restored.deposits.single.method, 'InstaPay');
    });
  });

  group('DepositMethod', () {
    test('wire names match Courier Deposit Declaration.method options', () {
      // These are Select options on the DocType; a mismatch is rejected on save
      // with an error the courier cannot act on.
      expect(DepositMethod.cash.wireName, 'Cash Handover');
      expect(DepositMethod.instapay.wireName, 'InstaPay');
    });
  });
}
