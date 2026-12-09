import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/geo/pin_distance.dart';

void main() {
  // 0.001 degrees of latitude is ~111 m.
  const pinLat = 30.0444;
  const pinLng = 31.2357;

  group('farFromPinMetres', () {
    test('null when the fix is within the threshold', () {
      final result = farFromPinMetres(
        pinLat: pinLat,
        pinLng: pinLng,
        fixLat: pinLat + 0.001, // ~111 m
        fixLng: pinLng,
        thresholdM: 150,
      );
      expect(result, isNull);
    });

    test('returns the rounded distance when beyond the threshold', () {
      final result = farFromPinMetres(
        pinLat: pinLat,
        pinLng: pinLng,
        fixLat: pinLat + 0.003, // ~333 m
        fixLng: pinLng,
        thresholdM: 150,
      );
      expect(result, isNotNull);
      expect(result, inInclusiveRange(325, 340));
    });

    test('the threshold is the server value, not a constant', () {
      final near = farFromPinMetres(
        pinLat: pinLat,
        pinLng: pinLng,
        fixLat: pinLat + 0.001,
        fixLng: pinLng,
        thresholdM: 50,
      );
      expect(near, isNotNull);
    });

    test('never asks without a pin', () {
      expect(
        farFromPinMetres(
          pinLat: null,
          pinLng: null,
          fixLat: pinLat,
          fixLng: pinLng,
          thresholdM: 150,
        ),
        isNull,
      );
    });

    test('never asks without a fix', () {
      expect(
        farFromPinMetres(
          pinLat: pinLat,
          pinLng: pinLng,
          fixLat: null,
          fixLng: null,
          thresholdM: 150,
        ),
        isNull,
      );
    });

    test('never trusts a mocked fix', () {
      expect(
        farFromPinMetres(
          pinLat: pinLat,
          pinLng: pinLng,
          fixLat: pinLat + 0.05,
          fixLng: pinLng,
          thresholdM: 150,
          fixIsMocked: true,
        ),
        isNull,
      );
    });

    test('a 0/0 pin is no pin', () {
      expect(
        farFromPinMetres(
          pinLat: 0,
          pinLng: 0,
          fixLat: pinLat,
          fixLng: pinLng,
          thresholdM: 150,
        ),
        isNull,
      );
    });
  });
}
