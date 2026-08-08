import 'package:flutter_test/flutter_test.dart';
import 'package:jarz_courier/src/core/env/env.dart';

void main() {
  group('resolveEnvName', () {
    test('an explicit ENV define wins over everything', () {
      expect(
        resolveEnvName(rawEnv: 'prod', compiledBaseUrl: 'https://erpstg.orderjarz.com'),
        'prod',
      );
    });

    test('infers prod from the production base URL', () {
      expect(
        resolveEnvName(compiledBaseUrl: 'https://erp.orderjarz.com'),
        'prod',
      );
    });

    test('infers staging from the staging base URL', () {
      expect(
        resolveEnvName(compiledBaseUrl: 'https://erpstg.orderjarz.com'),
        'staging',
      );
    });

    test('a release build with no define resolves to staging, never prod', () {
      // Load-bearing: an unlabelled APK must not point a tester at production
      // orders.
      expect(resolveEnvName(isReleaseMode: true), 'staging');
    });

    test('a debug build with no define resolves to local', () {
      expect(resolveEnvName(isReleaseMode: false), 'local');
    });

    test('whitespace around the define is tolerated', () {
      expect(resolveEnvName(rawEnv: '  staging '), 'staging');
    });
  });

  group('envFileFor', () {
    test('maps each environment to its file', () {
      expect(envFileFor('local'), '.env.local');
      expect(envFileFor('staging'), '.env.staging');
      expect(envFileFor('prod'), '.env.prod');
      expect(envFileFor('production'), '.env.prod');
    });

    test('testing is an alias of staging', () {
      // Otherwise a CI build silently falls through to the local endpoints.
      expect(envFileFor('testing'), '.env.staging');
      expect(envFileFor('test'), '.env.staging');
    });

    test('an unknown environment falls back to .env', () {
      expect(envFileFor('banana'), '.env');
    });
  });
}
