import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/localization/app_strings.dart';
import 'package:jarz_courier/src/core/ui/big_action_button.dart';
import 'package:jarz_courier/src/core/ui/courier_theme.dart';

import '../../helpers/pump_app.dart';

/// Relative luminance per WCAG, used to check the contrast of anything a courier
/// has to read in direct sunlight.
double _luminance(Color colour) {
  double channel(double value) {
    return value <= 0.03928
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(colour.r) +
      0.7152 * channel(colour.g) +
      0.0722 * channel(colour.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _luminance(a) + 0.05;
  final lb = _luminance(b) + 0.05;
  return la > lb ? la / lb : lb / la;
}

void main() {
  group('CourierTheme — sunlight readability', () {
    test('body text on the surface clears WCAG AAA', () {
      // The app is used outdoors in direct Cairo sun. AA (4.5) is not enough;
      // AAA (7) is the floor here.
      expect(
        _contrastRatio(CourierTheme.ink, CourierTheme.surface),
        greaterThan(7),
      );
    });

    test('white text on every semantic colour clears WCAG AA', () {
      // These carry white labels on buttons and status strips.
      for (final colour in <Color>[
        CourierTheme.brand,
        CourierTheme.success,
        CourierTheme.danger,
        CourierTheme.warning,
        CourierTheme.info,
      ]) {
        expect(
          _contrastRatio(colour, const Color(0xFFFFFFFF)),
          greaterThan(4.5),
          reason: 'White on $colour is not legible in sun',
        );
      }
    });

    test('secondary text still clears AA', () {
      expect(
        _contrastRatio(CourierTheme.inkSoft, CourierTheme.surface),
        greaterThan(4.5),
      );
    });
  });

  group('CourierTheme — one-handed use', () {
    test('the minimum tap target is well above Material default', () {
      // Material's 48 dp assumes a still hand indoors. A courier is standing,
      // possibly gloved, possibly on a bike.
      expect(CourierTheme.minTapTarget, greaterThanOrEqualTo(64));
      expect(CourierTheme.primaryActionHeight, greaterThanOrEqualTo(72));
    });

    test('elevated buttons are full-height by default', () {
      final theme = CourierTheme.build();
      final size = theme.elevatedButtonTheme.style?.minimumSize
          ?.resolve(<WidgetState>{});
      expect(size?.height, CourierTheme.primaryActionHeight);
    });

    test('body text is larger than Material default', () {
      final theme = CourierTheme.build();
      expect(theme.textTheme.bodyLarge?.fontSize, greaterThanOrEqualTo(18));
      expect(theme.textTheme.titleLarge?.fontSize, greaterThanOrEqualTo(22));
    });

    test('the theme is light only — no dark variant to fall into', () {
      expect(CourierTheme.build().brightness, Brightness.light);
    });
  });

  group('BigActionButton', () {
    testWidgets('renders its label and fires onPressed', (tester) async {
      var taps = 0;
      await pumpApp(
        tester,
        Scaffold(
          body: BigActionButton(
            label: 'Delivered',
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.text('Delivered'), findsOneWidget);
      await tester.tap(find.byType(ElevatedButton));
      expect(taps, 1);
    });

    testWidgets('is at least the primary action height', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: BigActionButton(label: 'Delivered', onPressed: () {}),
        ),
      );

      final size = tester.getSize(find.byType(ElevatedButton));
      expect(size.height, greaterThanOrEqualTo(CourierTheme.primaryActionHeight));
    });

    testWidgets('busy disables the button and keeps its height', (tester) async {
      var taps = 0;
      await pumpApp(
        tester,
        Scaffold(
          body: BigActionButton(
            label: 'Delivered',
            busy: true,
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(ElevatedButton));
      expect(taps, 0, reason: 'A busy button must not double-submit');

      // The layout must not jump under a thumb that is still coming down.
      final size = tester.getSize(find.byType(ElevatedButton));
      expect(size.height, greaterThanOrEqualTo(CourierTheme.primaryActionHeight));
    });

    testWidgets('a null onPressed disables it', (tester) async {
      await pumpApp(
        tester,
        const Scaffold(
          body: BigActionButton(label: 'Delivered', onPressed: null),
        ),
      );
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.enabled, isFalse);
    });
  });

  group('SquareAction', () {
    testWidgets('is disabled and does not fire when enabled is false', (
      tester,
    ) async {
      var taps = 0;
      await pumpApp(
        tester,
        Scaffold(
          body: Row(
            children: <Widget>[
              SquareAction(
                icon: Icons.phone,
                label: 'Call',
                enabled: false,
                onTap: () => taps++,
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.text('Call'));
      expect(taps, 0);
    });

    testWidgets('meets the minimum tap height', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Row(
            children: <Widget>[
              SquareAction(icon: Icons.phone, label: 'Call', onTap: () {}),
            ],
          ),
        ),
      );

      final size = tester.getSize(find.byType(SquareAction));
      expect(size.height, greaterThanOrEqualTo(CourierTheme.minTapTarget));
    });
  });

  group('RTL', () {
    testWidgets('the Arabic locale lays the app out right-to-left', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Text(AppStrings.of(context).stopDelivered),
          ),
        ),
      );

      final direction = Directionality.of(
        tester.element(find.byType(Scaffold)),
      );
      expect(direction, TextDirection.rtl);
    });

    testWidgets('English lays out left-to-right', (tester) async {
      await pumpApp(
        tester,
        const Scaffold(body: Text('x')),
        locale: const Locale('en'),
      );

      final direction = Directionality.of(
        tester.element(find.byType(Scaffold)),
      );
      expect(direction, TextDirection.ltr);
    });
  });
}
