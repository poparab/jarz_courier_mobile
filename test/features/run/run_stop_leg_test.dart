import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/run/data/models/run_stop.dart';

/// The client half of the trip leg.
///
/// `isLegOpen` decides which button the courier sees, and it has to agree with
/// `jarz_pos.services.delivery_leg.is_leg_open` exactly — including the tie,
/// where equal timestamps mean a leg opened and closed in the same save. If the
/// two ever disagree, the app offers "Start delivery" on a stop the server
/// thinks is already sharing, or hides it on one that is not.
void main() {
  final early = DateTime.utc(2026, 8, 26, 18, 0);
  final later = DateTime.utc(2026, 8, 26, 18, 30);

  RunStop stop({DateTime? started, DateTime? ended, DateTime? delivered}) {
    return RunStop(
      invoiceId: 'ACC-SINV-2026-00001',
      customerName: 'Customer',
      legStartedAt: started,
      legEndedAt: ended,
      deliveredAt: delivered,
    );
  }

  group('isLegOpen', () {
    test('no start means closed', () {
      expect(stop().isLegOpen, isFalse);
    });

    test('a start with no end is open', () {
      expect(stop(started: early).isLegOpen, isTrue);
    });

    test('an end after the start closes it', () {
      expect(stop(started: early, ended: later).isLegOpen, isFalse);
    });

    test('a restart after an end reopens it', () {
      // The skipped stop the courier comes back to.
      expect(stop(started: later, ended: early).isLegOpen, isTrue);
    });

    test('equal timestamps count as closed', () {
      // What a delivered or failed outcome writes: both stamps in one save.
      expect(stop(started: early, ended: early).isLegOpen, isFalse);
    });
  });

  group('optimistic local updates', () {
    test('starting a leg opens it with no signal', () {
      final opened = stop().withLocalLegStart(later);
      expect(opened.isLegOpen, isTrue);
      expect(opened.legStartedAt, later);
    });

    test('starting clears a previous end rather than leaving it', () {
      // Without clearing, a stop delivered earlier and re-started would still
      // read as closed and the button would not flip.
      final reopened = stop(started: early, ended: later).withLocalLegStart(
        later.add(const Duration(minutes: 5)),
      );
      expect(reopened.isLegOpen, isTrue);
    });

    test('ending a leg closes it', () {
      expect(stop(started: early).withLocalLegEnd(later).isLegOpen, isFalse);
    });

    test('delivering closes the leg as well as the stop', () {
      final done = stop(started: early).withLocalDelivery(later);
      expect(done.isDelivered, isTrue);
      expect(
        done.isLegOpen,
        isFalse,
        reason: 'a delivered stop must never still offer to stop sharing',
      );
    });

    test('an unrelated local update leaves the leg alone', () {
      final arrived = stop(started: early).withLocalArrival(later);
      expect(
        arrived.isLegOpen,
        isTrue,
        reason: 'arriving at the door does not end the drive to it',
      );
    });
  });

  group('json', () {
    test('leg timestamps survive a cache round trip', () {
      // The run sheet is cached for offline use; a stop that loses its leg on
      // reload shows the wrong button after the app restarts.
      final original = stop(started: early, ended: later);
      final restored = RunStop.fromJson(original.toJson());
      expect(restored.legStartedAt, early);
      expect(restored.legEndedAt, later);
      expect(restored.isLegOpen, isFalse);
    });

    test('a payload with no leg keys parses to a closed leg', () {
      final restored = RunStop.fromJson(<String, dynamic>{
        'invoice_id': 'ACC-SINV-2026-00002',
        'customer_name': 'Customer',
      });
      expect(restored.legStartedAt, isNull);
      expect(restored.isLegOpen, isFalse);
    });

    test('server field names are read as sent', () {
      final restored = RunStop.fromJson(<String, dynamic>{
        'invoice_id': 'ACC-SINV-2026-00003',
        'customer_name': 'Customer',
        'leg_started_at': '2026-08-26T18:04:00Z',
      });
      expect(restored.isLegOpen, isTrue);
    });
  });
}
