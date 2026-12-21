import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/env/app_build_identity.dart';
import 'package:jarz_courier/src/core/platform/native_platform.dart';

void main() {
  group('AppBuildIdentity.isGatable', () {
    test('native iPhone and Android builds are gated', () {
      expect(
        const AppBuildIdentity(platform: 'ios', buildNumber: 7, version: '1+7')
            .isGatable,
        isTrue,
      );
      expect(
        const AppBuildIdentity(
          platform: 'android',
          buildNumber: 7,
          version: '1+7',
        ).isGatable,
        isTrue,
      );
    });

    test('web and unparsable builds are never gated', () {
      expect(
        const AppBuildIdentity(platform: 'web', buildNumber: 7, version: '1+7')
            .isGatable,
        isFalse,
      );
      expect(
        const AppBuildIdentity(platform: 'ios', buildNumber: null, version: 'x')
            .isGatable,
        isFalse,
      );
    });

    test('platform token is ios for the native iPhone app', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(AppBuildIdentity.currentPlatformToken(), 'ios');
      expect(isNativeIos, isTrue);
    });
  });

  test('isNativeIos is false on Android', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(isNativeIos, isFalse);
  });
}
