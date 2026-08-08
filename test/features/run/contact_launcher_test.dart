import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/run/data/contact_launcher.dart';

void main() {
  group('ContactLauncher.toInternational', () {
    // wa.me needs the international form with no `+` and no leading zero. Getting
    // this wrong opens WhatsApp on an "invalid number" page, which a courier reads
    // as "the app is broken" — so every input shape staff actually type is pinned
    // here.
    test('an Egyptian local number becomes 20…', () {
      expect(ContactLauncher.toInternational('01012345678'), '201012345678');
    });

    test('a +20 number keeps its country code', () {
      expect(ContactLauncher.toInternational('+201012345678'), '201012345678');
    });

    test('a 0020 prefix is normalised', () {
      expect(ContactLauncher.toInternational('00201012345678'), '201012345678');
    });

    test('spaces, dashes and brackets are stripped', () {
      expect(ContactLauncher.toInternational('010 1234 5678'), '201012345678');
      expect(ContactLauncher.toInternational('010-1234-5678'), '201012345678');
      expect(ContactLauncher.toInternational('(010) 1234 5678'), '201012345678');
    });

    test('an already-international number passes through', () {
      expect(ContactLauncher.toInternational('201012345678'), '201012345678');
    });

    test('null and empty yield null so the button can be disabled', () {
      expect(ContactLauncher.toInternational(null), isNull);
      expect(ContactLauncher.toInternational(''), isNull);
      expect(ContactLauncher.toInternational('   '), isNull);
    });

    test('a too-short number yields null rather than a broken deeplink', () {
      expect(ContactLauncher.toInternational('12345'), isNull);
      expect(ContactLauncher.toInternational('0100'), isNull);
    });

    test('letters are stripped and a residue too short is rejected', () {
      expect(ContactLauncher.toInternational('ext 402'), isNull);
    });
  });
}
