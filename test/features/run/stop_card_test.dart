import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/localization/strings_ar.dart';
import 'package:jarz_courier/src/core/localization/strings_en.dart';
import 'package:jarz_courier/src/core/ui/courier_theme.dart';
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

    Map<String, dynamic> routed({int late = 0, int? minutes = 13}) =>
        <String, dynamic>{
          ...runStopJson(),
          'route_position': 2,
          'eta': '2026-12-12T19:18:00',
          'eta_minutes': minutes,
          'late_by_s': late,
        };

    testWidgets('shows the ETA in English with the route number', (tester) async {
      await pumpApp(
        tester,
        Scaffold(body: StopCard(stop: RunStop.fromJson(routed()), onTap: () {})),
        locale: const Locale('en'),
      );
      expect(find.text('ETA 7:18 PM · in 13 min'), findsOneWidget);
      expect(find.textContaining('Late'), findsNothing);
      // The badge carries the route position, not the old sequence (1).
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('shows the ETA in Arabic, 12-hour', (tester) async {
      await pumpApp(
        tester,
        Scaffold(body: StopCard(stop: RunStop.fromJson(routed()), onTap: () {})),
      );
      expect(find.text('يوصل حوالي 7:18 م · بعد 13 د'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a late stop shows how late, in the danger colour', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(stop: RunStop.fromJson(routed(late: 600)), onTap: () {}),
        ),
      );
      expect(find.text('متأخر 10 د'), findsOneWidget);
      final eta = tester.widget<Text>(find.text('يوصل حوالي 7:18 م · بعد 13 د'));
      expect(eta.style?.color, CourierTheme.danger);
    });

    testWidgets('an arrival due now drops the countdown', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(routed(minutes: 0)),
            onTap: () {},
          ),
        ),
        locale: const Locale('en'),
      );
      expect(find.text('ETA 7:18 PM'), findsOneWidget);
    });

    testWidgets('no ETA line when the server sent none', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(stop: RunStop.fromJson(runStopJson()), onTap: () {}),
        ),
        locale: const Locale('en'),
      );
      expect(find.textContaining('ETA'), findsNothing);
      expect(find.byIcon(Icons.schedule), findsNothing);
    });

    testWidgets('a late ETA in Arabic does not overflow at 320 dp', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: StopCard(
            stop: RunStop.fromJson(routed(late: 5400)),
            onTap: () {},
          ),
        ),
        surfaceSize: const Size(320, 700),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('متأخر 90 د'), findsOneWidget);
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
