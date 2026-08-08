import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/localization/strings_ar.dart';
import 'package:jarz_courier/src/core/localization/strings_en.dart';
import 'package:jarz_courier/src/features/run/data/models/run_stop.dart';
import 'package:jarz_courier/src/features/run/presentation/widgets/stop_card.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';

void main() {
  group('StopCard', () {
    testWidgets('shows the customer and the Woo order id, not the invoice name', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(stop: RunStop.fromJson(runStopJson()), onTap: () {}),
        ),
      );

      expect(find.text('Ahmed Mahmoud'), findsOneWidget);
      // The number the customer quotes on the phone.
      expect(find.text('16834'), findsOneWidget);
      expect(find.text('ACC-SINV-2026-00001'), findsNothing);
    });

    testWidgets('shows the amount to collect for an unpaid stop', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(runStopJson(amount: 250)),
            onTap: () {},
          ),
        ),
        locale: const Locale('en'),
      );

      expect(find.textContaining('250'), findsOneWidget);
    });

    testWidgets('shows a Paid pill instead of an amount for a paid stop', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(runStopJson(isPaid: true, amount: 250)),
            onTap: () {},
          ),
        ),
        locale: const Locale('en'),
      );

      expect(find.text(const EnglishStrings().stopPaid), findsOneWidget);
      expect(find.textContaining('250'), findsNothing);
    });

    testWidgets('shows the delivered status once delivered', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(
              runStopJson(deliveredAt: '2026-08-08T12:00:00'),
            ),
            onTap: () {},
          ),
        ),
        locale: const Locale('en'),
      );

      expect(
        find.text(const EnglishStrings().stopAlreadyDelivered),
        findsOneWidget,
      );
    });

    testWidgets('shows the attempt count on a repeat visit', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(
              runStopJson(attemptNo: 2, failureReason: 'WRONG_ADDRESS'),
            ),
            onTap: () {},
          ),
        ),
        locale: const Locale('en'),
      );

      expect(find.textContaining('2'), findsWidgets);
      expect(find.text(const EnglishStrings().stopFailed), findsOneWidget);
    });

    testWidgets('the whole card is the tap target', (tester) async {
      var taps = 0;
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(runStopJson()),
            onTap: () => taps++,
          ),
        ),
      );

      // Tapping the customer name — not a button — must still open the stop.
      await tester.tap(find.text('Ahmed Mahmoud'));
      expect(taps, 1);
    });

    testWidgets('renders in Arabic without overflowing', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(stop: RunStop.fromJson(runStopJson()), onTap: () {}),
        ),
      );

      // A RenderFlex overflow is reported as a Flutter error; the pump would have
      // recorded one.
      expect(tester.takeException(), isNull);
      expect(find.text(const ArabicStrings().stopUnpaid), findsNothing);
    });

    testWidgets('a long customer name is truncated, not overflowed', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(
              runStopJson(customer: 'اسم عميل طويل جدا ' * 8),
            ),
            onTap: () {},
          ),
        ),
        surfaceSize: const Size(320, 700),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
