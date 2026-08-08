import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/localization/app_strings.dart';
import 'package:jarz_courier/src/core/localization/locale_notifier.dart';
import 'package:jarz_courier/src/core/localization/strings_ar.dart';
import 'package:jarz_courier/src/core/localization/strings_en.dart';

void main() {
  group('AppStrings', () {
    test('Arabic is the first supported locale', () {
      // Arabic-first is a product requirement, not a preference: a courier who
      // cannot read the UI cannot find the language switch either.
      expect(AppStrings.supportedLocales.first.languageCode, 'ar');
      expect(AppStrings.supportedLocales, hasLength(2));
    });

    test('forLocale resolves ar and en', () {
      expect(AppStrings.forLocale(const Locale('ar')), isA<ArabicStrings>());
      expect(AppStrings.forLocale(const Locale('en')), isA<EnglishStrings>());
    });

    test('an unsupported locale falls back to Arabic, not English', () {
      expect(AppStrings.forLocale(const Locale('fr')), isA<ArabicStrings>());
      expect(AppStrings.forLocale(const Locale('de')), isA<ArabicStrings>());
    });

    test('localeName matches the implementation', () {
      expect(const ArabicStrings().localeName, 'ar');
      expect(const EnglishStrings().localeName, 'en');
    });

    test('the delegate supports exactly ar and en', () {
      expect(AppStrings.delegate.isSupported(const Locale('ar')), isTrue);
      expect(AppStrings.delegate.isSupported(const Locale('en')), isTrue);
      expect(AppStrings.delegate.isSupported(const Locale('fr')), isFalse);
    });

    test('Arabic strings are actually Arabic, not untranslated English', () {
      const ar = ArabicStrings();
      // Spot-check the strings a courier reads under pressure. A regression here
      // is silent: English text simply appears in front of someone who cannot
      // read it.
      final arabicScript = RegExp(r'[؀-ۿ]');
      for (final value in <String>[
        ar.stopArrived,
        ar.stopDelivered,
        ar.stopFailed,
        ar.podSubmit,
        ar.dutyStartButton,
        ar.dutyEndButton,
        ar.consentTitle,
        ar.consentPointOnlyOnDuty,
        ar.consentPointStopsAtEnd,
        ar.loginButton,
        ar.healthTitle,
        ar.cashDeclareDeposit,
        ar.accountUnsettled,
        ar.commonSavedWillSend,
      ]) {
        expect(
          arabicScript.hasMatch(value),
          isTrue,
          reason: 'Expected Arabic script in "$value"',
        );
      }
    });

    test('the consent notice states both halves of the promise', () {
      const ar = ArabicStrings();
      const en = EnglishStrings();
      // Only-while-on-duty AND stops-when-duty-ends. Either alone is not the
      // promise the app is built to keep.
      expect(ar.consentPointOnlyOnDuty, isNotEmpty);
      expect(ar.consentPointStopsAtEnd, isNotEmpty);
      expect(en.consentPointOnlyOnDuty.toLowerCase(), contains('only'));
      expect(en.consentPointStopsAtEnd.toLowerCase(), contains('stops'));
    });

    test('placeholder strings interpolate their arguments', () {
      const en = EnglishStrings();
      expect(en.runProgress(3, 12), contains('3'));
      expect(en.runProgress(3, 12), contains('12'));
      expect(en.stopAttempt(2), contains('2'));
      expect(en.queuedActions(5), contains('5'));
      expect(en.pendingAttempts(2, 3), contains('2'));
      expect(en.podLocationAccuracy(45), contains('45'));

      const ar = ArabicStrings();
      expect(ar.runProgress(3, 12), contains('3'));
      expect(ar.stopAttempt(2), contains('2'));
      expect(ar.healthProblemCount(4), contains('4'));
    });
  });

  group('formatAgo', () {
    const en = EnglishStrings();

    test('null means never pinged, which is a distinct fact', () {
      expect(formatAgo(en, null), en.healthNeverPinged);
    });

    test('under a minute reads as just now', () {
      expect(
        formatAgo(en, DateTime.now().subtract(const Duration(seconds: 20))),
        en.timeJustNow,
      );
    });

    test('minutes, hours and days each get their own form', () {
      expect(
        formatAgo(en, DateTime.now().subtract(const Duration(minutes: 12))),
        contains('12'),
      );
      expect(
        formatAgo(en, DateTime.now().subtract(const Duration(hours: 3))),
        contains('3'),
      );
      expect(
        formatAgo(en, DateTime.now().subtract(const Duration(days: 2))),
        contains('2'),
      );
    });
  });

  group('formatMoney', () {
    test('renders with no decimals in both locales', () {
      // A courier collects 250, never 250.00 — and the extra glyphs cost width on
      // a small screen in sunlight.
      expect(formatMoney(const EnglishStrings(), 250), isNot(contains('.00')));
      expect(formatMoney(const ArabicStrings(), 250), isNot(contains('.00')));
    });

    test('null is rendered as zero, not blank', () {
      expect(formatMoney(const EnglishStrings(), null), contains('0'));
    });
  });
}
