import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/pod/data/delivery_code.dart';
import 'package:jarz_courier/src/features/pod/presentation/widgets/delivery_code_sheet.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('normalizeDeliveryCode', () {
    test('keeps ASCII digits as they are', () {
      expect(normalizeDeliveryCode('1234'), '1234');
    });

    test('maps Arabic-Indic digits to ASCII', () {
      expect(normalizeDeliveryCode('١٢٣٤'), '1234');
      expect(normalizeDeliveryCode('٠٩'), '09');
    });

    test('maps Persian digits to ASCII', () {
      expect(normalizeDeliveryCode('۱۲۳۴'), '1234');
    });

    test('mixes scripts and drops spaces and direction marks', () {
      expect(normalizeDeliveryCode('‏1 ٢-3۴'), '1234');
    });

    test('drops letters', () {
      expect(normalizeDeliveryCode('ab12cd'), '12');
    });
  });

  group('isCompleteDeliveryCode', () {
    test('needs exactly four digits', () {
      expect(isCompleteDeliveryCode('123'), isFalse);
      expect(isCompleteDeliveryCode('1234'), isTrue);
      expect(isCompleteDeliveryCode('12345'), isFalse);
    });
  });

  group('DeliveryCodeInputFormatter', () {
    const formatter = DeliveryCodeInputFormatter();

    TextEditingValue run(String text) => formatter.formatEditUpdate(
          TextEditingValue.empty,
          TextEditingValue(text: text),
        );

    test('normalises as the courier types', () {
      expect(run('١٢').text, '12');
    });

    test('caps at four digits and parks the cursor at the end', () {
      final value = run('123456');
      expect(value.text, '1234');
      expect(value.selection.baseOffset, 4);
    });
  });

  group('DeliveryCodeSheet', () {
    Future<void> openSheet(
      WidgetTester tester,
      List<String?> results, {
      String? error,
    }) async {
      await pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  results.add(await showDeliveryCodeSheet(context, error: error));
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Finder confirmButton() => find.byType(ElevatedButton).last;
    const fieldKey = ValueKey<String>('deliveryCodeField');

    testWidgets('confirm is disabled until four digits are typed',
        (tester) async {
      final results = <String?>[];
      await openSheet(tester, results);

      expect(tester.widget<ElevatedButton>(confirmButton()).onPressed, isNull);

      await tester.enterText(find.byKey(fieldKey), '123');
      await tester.pump();
      expect(tester.widget<ElevatedButton>(confirmButton()).onPressed, isNull);

      await tester.enterText(find.byKey(fieldKey), '1234');
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(confirmButton()).onPressed,
        isNotNull,
      );
    });

    testWidgets('Arabic-Indic digits come back as ASCII', (tester) async {
      final results = <String?>[];
      await openSheet(tester, results);

      await tester.enterText(find.byKey(fieldKey), '١٢٣٤');
      await tester.pump();
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();

      expect(results, <String?>['1234']);
    });

    testWidgets('uses a numeric keyboard', (tester) async {
      await openSheet(tester, <String?>[]);
      final field = tester.widget<TextField>(find.byKey(fieldKey));
      expect(field.keyboardType, TextInputType.number);
    });

    testWidgets('shows the server message inline', (tester) async {
      await openSheet(
        tester,
        <String?>[],
        error: 'Wrong code. 3 attempts left.',
      );
      expect(find.text('Wrong code. 3 attempts left.'), findsOneWidget);
    });

    testWidgets('dismissing resolves to null', (tester) async {
      final results = <String?>[];
      await openSheet(tester, results);

      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();

      expect(results, <String?>[null]);
    });
  });

  testWidgets('the locked dialog blocks until acknowledged', (tester) async {
    var closed = false;
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                await showDeliveryCodeLockedDialog(context);
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
      locale: const Locale('en'),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('call the branch'), findsOneWidget);

    // Tapping the scrim does not dismiss it.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(find.textContaining('call the branch'), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });
}
