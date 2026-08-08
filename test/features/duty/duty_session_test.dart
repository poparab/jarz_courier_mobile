import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/duty/data/models/duty_session.dart';

void main() {
  group('DutySession', () {
    Map<String, dynamic> json() => <String, dynamic>{
          'name': 'CDUTY-00001',
          'status': 'Open',
          'branch': 'Sheikh Zayed',
          'start_time': '2026-08-08T08:00:00',
          'vehicle': 'Motorcycle',
          'vehicle_plate': 'ABC 123',
          'opening_float': 200,
        };

    test('parses the Courier Duty payload', () {
      final duty = DutySession.fromJson(json());

      expect(duty.name, 'CDUTY-00001');
      expect(duty.status, 'Open');
      expect(duty.branch, 'Sheikh Zayed');
      expect(duty.startTime, DateTime(2026, 8, 8, 8));
      expect(duty.vehicle, 'Motorcycle');
      expect(duty.vehiclePlate, 'ABC 123');
      expect(duty.openingFloat, 200);
      expect(duty.isOpen, isTrue);
    });

    test('branch is a POS Profile name — the courier never picks it', () {
      // Letting a courier choose a branch would show them another branch's orders,
      // and the backend rejects it anyway. The field is read, never offered.
      expect(DutySession.fromJson(json()).branch, 'Sheikh Zayed');
    });

    test('a closed or cancelled duty is not open', () {
      expect(
        DutySession.fromJson(<String, dynamic>{'status': 'Closed'}).isOpen,
        isFalse,
      );
      expect(
        DutySession.fromJson(<String, dynamic>{'status': 'Cancelled'}).isOpen,
        isFalse,
      );
    });

    test('closing cash stays null until it is declared', () {
      // Null and 0 are different facts here: "not counted yet" versus "counted, and
      // it was nothing".
      expect(DutySession.fromJson(json()).closingCash, isNull);
      final closed = DutySession.fromJson(<String, dynamic>{
        ...json(),
        'closing_cash': 0,
      });
      expect(closed.closingCash, 0);
    });

    test('round-trips through JSON for the offline cache', () {
      final restored = DutySession.fromJson(DutySession.fromJson(json()).toJson());
      expect(restored.name, 'CDUTY-00001');
      expect(restored.branch, 'Sheikh Zayed');
      expect(restored.openingFloat, 200);
      expect(restored.startTime, DateTime(2026, 8, 8, 8));
    });

    test('toJson uses the DocType fieldnames', () {
      // Frappe drops unrecognised form keys without raising, so a rename here shows
      // up as a silently unset column rather than an error.
      final json2 = DutySession.fromJson(json()).toJson();
      expect(
        json2.keys,
        containsAll(<String>[
          'branch',
          'status',
          'start_time',
          'vehicle',
          'vehicle_plate',
          'opening_float',
        ]),
      );
    });

    test('an empty payload defaults to an Open session, not a crash', () {
      final duty = DutySession.fromJson(<String, dynamic>{});
      expect(duty.status, 'Open');
      expect(duty.openingFloat, 0);
    });
  });

  group('DutySummary', () {
    test('parses the reconciliation figures', () {
      final summary = DutySummary.fromJson(<String, dynamic>{
        'stops_total': 12,
        'stops_delivered': 9,
        'stops_failed': 2,
        'expected_cash': 2400.5,
        'declared_cash': 1000,
        'opening_float': 200,
      });

      expect(summary.stopsTotal, 12);
      expect(summary.stopsDelivered, 9);
      expect(summary.stopsFailed, 2);
      expect(summary.expectedCash, closeTo(2400.5, 0.001));
      expect(summary.declaredCash, 1000);
      expect(summary.openingFloat, 200);
    });

    test('every figure comes from the server; none is derived', () {
      // Deliberately inconsistent input: delivered + failed does not equal total.
      // The model must report exactly what the ledger said rather than "correcting"
      // it, because the client does not know about returns or amendments.
      final summary = DutySummary.fromJson(<String, dynamic>{
        'stops_total': 5,
        'stops_delivered': 9,
        'stops_failed': 9,
      });
      expect(summary.stopsTotal, 5);
      expect(summary.stopsDelivered, 9);
    });

    test('a missing summary yields zeros rather than throwing', () {
      final summary = DutySummary.fromJson(<String, dynamic>{});
      expect(summary.stopsTotal, 0);
      expect(summary.expectedCash, 0);
    });
  });

  group('VehicleOptions', () {
    test('offers suggestions without being exhaustive', () {
      // The DocType field is free-text Data, so a courier on a borrowed tuk-tuk can
      // still type something else.
      expect(VehicleOptions.all, contains('Motorcycle'));
      expect(VehicleOptions.all, isNotEmpty);
    });
  });
}
