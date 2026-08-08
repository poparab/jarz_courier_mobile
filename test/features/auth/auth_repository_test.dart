import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/features/auth/data/auth_repository.dart';
import 'package:jarz_courier/src/features/auth/data/models/courier_profile.dart';

void main() {
  group('CourierAuthRepository.normalizePhone', () {
    // Couriers type their own number differently every shift. Normalising client
    // side is the difference between one login and a support call per variant.
    test('strips spaces, dashes and brackets', () {
      expect(CourierAuthRepository.normalizePhone('010 1234 5678'), '01012345678');
      expect(CourierAuthRepository.normalizePhone('010-1234-5678'), '01012345678');
      expect(CourierAuthRepository.normalizePhone('(010) 12345678'), '01012345678');
    });

    test('converts +20 to the local form', () {
      expect(CourierAuthRepository.normalizePhone('+201012345678'), '01012345678');
    });

    test('converts 0020 to the local form', () {
      expect(CourierAuthRepository.normalizePhone('00201012345678'), '01012345678');
    });

    test('converts a bare 20-prefixed number to the local form', () {
      expect(CourierAuthRepository.normalizePhone('201012345678'), '01012345678');
    });

    test('leaves an already-local number alone', () {
      expect(CourierAuthRepository.normalizePhone('01012345678'), '01012345678');
    });

    test('trims surrounding whitespace', () {
      expect(CourierAuthRepository.normalizePhone('  01012345678 '), '01012345678');
    });
  });

  group('CourierProfile', () {
    test('parses what the server says the courier is', () {
      final profile = CourierProfile.fromJson(<String, dynamic>{
        'user': 'courier1@jarz.local',
        'party_type': 'Employee',
        'party': 'HR-EMP-00012',
        'employee_name': 'Mohamed Ali',
        'branch': 'Sheikh Zayed',
        'mobile_no': '01012345678',
        'device_bound': true,
        'device_id': 'abc-123',
      });

      expect(profile.user, 'courier1@jarz.local');
      expect(profile.partyType, 'Employee');
      expect(profile.party, 'HR-EMP-00012');
      expect(profile.displayName, 'Mohamed Ali');
      expect(profile.branch, 'Sheikh Zayed');
      expect(profile.phone, '01012345678');
      expect(profile.deviceBound, isTrue);
    });

    test('party_type defaults to Employee', () {
      final profile = CourierProfile.fromJson(<String, dynamic>{
        'party': 'HR-EMP-1',
      });
      expect(profile.partyType, 'Employee');
    });

    test('displayName falls back to the party when there is no name', () {
      final profile = CourierProfile.fromJson(<String, dynamic>{
        'party': 'HR-EMP-00012',
      });
      expect(profile.displayName, 'HR-EMP-00012');
    });

    test('is_active == 1 counts as bound', () {
      final profile = CourierProfile.fromJson(<String, dynamic>{
        'party': 'p',
        'is_active': 1,
      });
      expect(profile.deviceBound, isTrue);
    });

    test('round-trips through JSON', () {
      final original = CourierProfile.fromJson(<String, dynamic>{
        'user': 'u',
        'party_type': 'Supplier',
        'party': 'SUP-1',
        'courier_name': 'Third Party Co',
        'branch': 'B',
        'device_bound': true,
      });
      final restored = CourierProfile.fromJson(original.toJson());

      expect(restored.party, 'SUP-1');
      expect(restored.partyType, 'Supplier');
      expect(restored.displayName, 'Third Party Co');
      expect(restored.deviceBound, isTrue);
    });
  });

  group('AuthFailureKind', () {
    test('each failure a courier can hit has its own kind', () {
      // "Login failed" for all four is what generates the support call that ends in
      // "just give me the phone". Each maps to a distinct, actionable sentence.
      expect(AuthFailureKind.values, hasLength(5));
      expect(AuthFailureKind.values, contains(AuthFailureKind.badCredentials));
      expect(AuthFailureKind.values, contains(AuthFailureKind.notACourier));
      expect(
        AuthFailureKind.values,
        contains(AuthFailureKind.deviceBoundElsewhere),
      );
      expect(AuthFailureKind.values, contains(AuthFailureKind.offline));
    });
  });
}
