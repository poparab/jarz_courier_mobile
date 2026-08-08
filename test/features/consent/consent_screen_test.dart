import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/constants/tracking_config.dart';
import 'package:jarz_courier/src/core/localization/strings_ar.dart';
import 'package:jarz_courier/src/core/localization/strings_en.dart';
import 'package:jarz_courier/src/features/consent/data/consent_store.dart';
import 'package:jarz_courier/src/features/consent/presentation/consent_screen.dart';

import '../../helpers/pump_app.dart';

/// An in-memory [ConsentStore]: the real one needs Hive, which needs a platform
/// channel.
class _FakeConsentStore implements ConsentStore {
  ConsentRecord? _record;
  int accepts = 0;

  @override
  Future<ConsentRecord?> read() async => _record;

  @override
  Future<void> accept() async {
    accepts += 1;
    _record = ConsentRecord(
      acceptedAt: DateTime.now(),
      version: TrackingConfig.consentVersion,
    );
  }

  @override
  Future<void> revoke() async => _record = null;
}

void main() {
  group('ConsentScreen', () {
    late _FakeConsentStore store;

    setUp(() => store = _FakeConsentStore());

    List<Override> overrides() => <Override>[
          consentStoreProvider.overrideWithValue(store),
        ];

    testWidgets('states both halves of the location promise', (tester) async {
      await pumpApp(
        tester,
        const ConsentScreen(),
        overrides: overrides(),
        locale: const Locale('en'),
      );

      const s = EnglishStrings();
      // The notice is a scrolling list; make sure the whole of it is reachable
      // rather than asserting only what happens to fit above the fold.
      await tester.scrollUntilVisible(
        find.text(s.consentPointWhyDoorPin),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // "Only while on duty" AND "stops when duty ends". Either alone is not the
      // promise this app is architected to keep, and PDPL consent has to be
      // specific about the scope of processing.
      expect(find.text(s.consentPointOnlyOnDuty), findsOneWidget);
      expect(find.text(s.consentPointStopsAtEnd), findsOneWidget);
      expect(find.text(s.consentPointWhatIsStored), findsOneWidget);
      expect(find.text(s.consentPointWhyDoorPin), findsOneWidget);
    });

    testWidgets('renders in Arabic by default', (tester) async {
      await pumpApp(tester, const ConsentScreen(), overrides: overrides());

      expect(find.text(const ArabicStrings().consentTitle), findsOneWidget);
      expect(find.text(const ArabicStrings().consentAccept), findsOneWidget);
    });

    testWidgets('accepting records the acceptance', (tester) async {
      await pumpApp(
        tester,
        const ConsentScreen(),
        overrides: overrides(),
        locale: const Locale('en'),
      );

      await tester.tap(find.text(const EnglishStrings().consentAccept));
      await tester.pumpAndSettle();

      expect(store.accepts, 1);
      final record = await store.read();
      expect(record, isNotNull);
      // Recording *which version* is what makes this a defence rather than a
      // claim — an old acceptance is not consent to new wording.
      expect(record!.version, TrackingConfig.consentVersion);
      expect(record.isCurrent, isTrue);
    });

    testWidgets('declining explains what to do instead of silently continuing', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const ConsentScreen(),
        overrides: overrides(),
        locale: const Locale('en'),
      );

      const s = EnglishStrings();
      expect(find.text(s.consentDeclineExplain), findsNothing);

      await tester.tap(find.text(s.consentDecline));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text(s.consentDeclineExplain),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(s.consentDeclineExplain), findsOneWidget);
      // Declining must not be mistaken for accepting.
      expect(store.accepts, 0);
    });
  });

  group('ConsentRecord', () {
    test('an acceptance of older wording is not current', () {
      final stale = ConsentRecord(
        acceptedAt: DateTime(2025),
        version: 'v0-old',
      );
      expect(stale.isCurrent, isFalse);

      final current = ConsentRecord(
        acceptedAt: DateTime.now(),
        version: TrackingConfig.consentVersion,
      );
      expect(current.isCurrent, isTrue);
    });
  });
}
