import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/run/data/models/run_stop.dart';

import '../../helpers/fixtures.dart';

void main() {
  group('RunStop.fromJson', () {
    test('parses the full run-sheet payload', () {
      final stop = RunStop.fromJson(runStopJson());

      expect(stop.invoiceId, 'ACC-SINV-2026-00001');
      expect(stop.displayId, '16834');
      expect(stop.customerName, 'Ahmed Mahmoud');
      expect(stop.sequence, 1);
      expect(stop.phone, '01012345678');
      expect(stop.latitude, closeTo(30.0444, 0.0001));
      expect(stop.longitude, closeTo(31.2357, 0.0001));
      expect(stop.amountToCollect, 250);
      expect(stop.isPaid, isFalse);
      expect(stop.items, hasLength(1));
      expect(stop.items.first.description, 'Jar 500g');
      expect(stop.items.first.qty, 2);
      expect(stop.hasPin, isTrue);
    });

    test('label prefers the WooCommerce order id over the invoice name', () {
      // The customer only ever knows the Woo number; the invoice name means
      // nothing to them or to the courier reading it out on the phone.
      expect(RunStop.fromJson(runStopJson()).label, '16834');
    });

    test('label falls back to the invoice name when there is no Woo id', () {
      final stop = RunStop.fromJson(runStopJson(displayId: null));
      expect(stop.label, 'ACC-SINV-2026-00001');
    });

    test('a 0/0 pin is treated as no pin, not the Gulf of Guinea', () {
      // Frappe creates Float columns as NOT NULL DEFAULT 0, so an unpinned
      // address arrives as 0/0. Navigating there would send a courier 5,000 km
      // out to sea.
      final stop = RunStop.fromJson(runStopJson(latitude: 0, longitude: 0));
      expect(stop.latitude, isNull);
      expect(stop.longitude, isNull);
      expect(stop.hasPin, isFalse);
    });

    test('a null pin is no pin', () {
      final stop = RunStop.fromJson(runStopJson(latitude: null, longitude: null));
      expect(stop.hasPin, isFalse);
    });

    test('missing keys degrade instead of throwing', () {
      // Adding or removing a field server-side must not brick an installed app.
      final stop = RunStop.fromJson(<String, dynamic>{'invoice_id': 'SI-1'});
      expect(stop.invoiceId, 'SI-1');
      expect(stop.customerName, '');
      expect(stop.amountToCollect, 0);
      expect(stop.items, isEmpty);
      expect(stop.hasPin, isFalse);
    });

    test('accepts the raw Sales Invoice field names as aliases', () {
      final stop = RunStop.fromJson(<String, dynamic>{
        'name': 'SI-9',
        'customer': 'Walk-in',
        'custom_delivery_sequence': 4,
        'custom_delivery_attempt_no': 2,
        'outstanding_amount': 99,
      });
      expect(stop.invoiceId, 'SI-9');
      expect(stop.customerName, 'Walk-in');
      expect(stop.sequence, 4);
      expect(stop.attemptNo, 2);
      expect(stop.amountToCollect, 99);
    });

    test('a failure reason does NOT imply a state change', () {
      // COURIER_CONTRACTS.md §5 invariant 4: a failed stop stays Out for Delivery.
      // The model therefore has no state field at all — only a reason and a count.
      final stop = RunStop.fromJson(
        runStopJson(failureReason: 'CUSTOMER_UNREACHABLE', attemptNo: 1),
      );
      expect(stop.hasFailed, isTrue);
      expect(stop.isDelivered, isFalse);
      expect(stop.attemptNo, 1);
    });

    test('round-trips through JSON for the offline cache', () {
      final original = RunStop.fromJson(runStopJson());
      final restored = RunStop.fromJson(original.toJson());

      expect(restored.invoiceId, original.invoiceId);
      expect(restored.displayId, original.displayId);
      expect(restored.amountToCollect, original.amountToCollect);
      expect(restored.latitude, original.latitude);
      expect(restored.items.first.description, original.items.first.description);
      expect(restored.notes, original.notes);
    });
  });

  group('local echo of a transition', () {
    test('withLocalArrival marks arrival without touching delivery', () {
      final stop = RunStop.fromJson(runStopJson());
      final at = DateTime(2026, 8, 8, 15);

      final updated = stop.withLocalArrival(at);

      expect(updated.hasArrived, isTrue);
      expect(updated.arrivedAt, at);
      expect(updated.isDelivered, isFalse);
      // The original is untouched — the model is immutable.
      expect(stop.hasArrived, isFalse);
    });

    test('withLocalDelivery marks delivery', () {
      final updated = RunStop.fromJson(runStopJson())
          .withLocalDelivery(DateTime(2026, 8, 8, 15));
      expect(updated.isDelivered, isTrue);
    });

    test('withLocalFailure bumps the attempt count', () {
      final stop = RunStop.fromJson(runStopJson(attemptNo: 1));
      final updated = stop.withLocalFailure('WRONG_ADDRESS');

      expect(updated.failureReason, 'WRONG_ADDRESS');
      expect(updated.attemptNo, 2);
      expect(updated.isDelivered, isFalse);
    });
  });

  group('RunStop.compare — run order', () {
    test('sequenced stops come in sequence order', () {
      final stops = <RunStop>[
        runStop(invoiceId: 'c', sequence: 3),
        runStop(invoiceId: 'a', sequence: 1),
        runStop(invoiceId: 'b', sequence: 2),
      ]..sort(RunStop.compare);

      expect(stops.map((s) => s.invoiceId).toList(), <String>['a', 'b', 'c']);
    });

    test('unsequenced stops sort after sequenced ones', () {
      // sequence 0 means "the dispatcher did not order this one", not "first".
      final stops = <RunStop>[
        runStop(invoiceId: 'unsequenced', sequence: 0),
        runStop(invoiceId: 'second', sequence: 2),
      ]..sort(RunStop.compare);

      expect(
        stops.map((s) => s.invoiceId).toList(),
        <String>['second', 'unsequenced'],
      );
    });

    test('delivered stops sink to the bottom so the next job is on top', () {
      final stops = <RunStop>[
        runStop(
          invoiceId: 'done',
          sequence: 1,
          deliveredAt: '2026-08-08T12:00:00',
        ),
        runStop(invoiceId: 'todo', sequence: 5),
      ]..sort(RunStop.compare);

      expect(stops.first.invoiceId, 'todo');
      expect(stops.last.invoiceId, 'done');
    });

    test('the sort is stable for identical sequences', () {
      final stops = <RunStop>[
        runStop(invoiceId: 'b', sequence: 1),
        runStop(invoiceId: 'a', sequence: 1),
      ]..sort(RunStop.compare);

      expect(stops.map((s) => s.invoiceId).toList(), <String>['a', 'b']);
    });
  });

  group('FailureReason', () {
    final reason = FailureReason.fromJson(<String, dynamic>{
      'name': 'CUSTOMER_UNREACHABLE',
      'code': 'CUSTOMER_UNREACHABLE',
      'label_en': 'Customer unreachable',
      'label_ar': 'العميل لا يرد',
      'next_action': 'Reschedule',
    });

    test('parses the seeded shape from COURIER_CONTRACTS.md §6', () {
      expect(reason.name, 'CUSTOMER_UNREACHABLE');
      expect(reason.nextAction, 'Reschedule');
    });

    test('labelFor picks the locale label', () {
      expect(reason.labelFor('ar'), 'العميل لا يرد');
      expect(reason.labelFor('en'), 'Customer unreachable');
    });

    test('a reason seeded without an Arabic label is still selectable', () {
      // Degrading to English beats rendering a blank row the courier cannot pick.
      final partial = FailureReason.fromJson(<String, dynamic>{
        'name': 'X',
        'label_en': 'Something',
        'label_ar': '',
      });
      expect(partial.labelFor('ar'), 'Something');
    });

    test('a reason with no labels at all falls back to the code', () {
      final bare = FailureReason.fromJson(<String, dynamic>{'name': 'X'});
      expect(bare.labelFor('ar'), 'X');
    });
  });

  // The exact shape jarz_courier get_my_run / get_stop_detail send (staging,
  // 2026-12-12): the id is `invoice`, the address is a map, notes are rows.
  test('parses the server stop shape: invoice id, address map, note rows', () {
    final stop = RunStop.fromJson(<String, dynamic>{
      'invoice': 'ACC-SINV-2026-18663',
      'display_id': '17382',
      'customer_name': 'Factory Trial',
      'address': <String, dynamic>{
        'name': 'Factory Trial-Shipping',
        'line1': 'Factory - test trip',
        'line2': '',
        'city': 'Giza',
        'latitude': 30.06054,
        'longitude': 31.05374,
        'geo_source': 'manual_override',
      },
      'notes': <Map<String, dynamic>>[
        <String, dynamic>{'name': 'N1', 'note': 'Ring twice'},
      ],
    });
    expect(stop.invoiceId, 'ACC-SINV-2026-18663');
    expect(stop.addressText, 'Factory - test trip، Giza');
    expect(stop.latitude, 30.06054);
    expect(stop.notes, 'Ring twice');
  });
}
