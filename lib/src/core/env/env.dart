import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment resolution, copied in shape from the POS app so the two apps are
/// built and deployed with the same `--dart-define` conventions.
///
/// Resolution order: the compile-time `ENV` define, then the compile-time base
/// URL, then the host the bundle is being served from, then release/debug.
///
/// The host branch exists for the web build. A browser bundle has no flavour and
/// no per-install config, so if someone rebuilds without `--dart-define=ENV=...`
/// the only remaining evidence of which environment this is comes from the URL it
/// was fetched from. Without it a production deploy built with a missing define
/// would fall through to `staging` and point the production courier web app at
/// the staging site — silently, and looking entirely healthy.
String resolveEnvName({
  String rawEnv = const String.fromEnvironment('ENV', defaultValue: ''),
  String compiledBaseUrl =
      const String.fromEnvironment('ERP_BASE_URL', defaultValue: ''),
  String currentHost = '',
  bool isReleaseMode = kReleaseMode,
}) {
  final explicitEnv = rawEnv.trim();
  if (explicitEnv.isNotEmpty) {
    return explicitEnv;
  }

  final normalizedBaseUrl = compiledBaseUrl.trim().toLowerCase();
  if (normalizedBaseUrl.contains('erp.orderjarz.com')) {
    return 'prod';
  }
  if (normalizedBaseUrl.contains('erpstg.orderjarz.com') ||
      normalizedBaseUrl.contains('demo.orderjarz.com')) {
    return 'staging';
  }

  final normalizedHost = currentHost.trim().toLowerCase();
  if (normalizedHost == 'erp.orderjarz.com') {
    return 'prod';
  }
  if (normalizedHost == 'erpstg.orderjarz.com' ||
      normalizedHost == 'demo.orderjarz.com') {
    return 'staging';
  }

  // A release build with no define must never silently point at production.
  return isReleaseMode ? 'staging' : 'local';
}

String envFileFor(String env) {
  return switch (env.toLowerCase()) {
    'local' => '.env.local',
    // `testing` is an alias of staging so CI builds resolve to staging
    // endpoints instead of falling through to the local file.
    'staging' || 'testing' || 'test' => '.env.staging',
    'prod' || 'production' => '.env.prod',
    _ => '.env',
  };
}

/// Loads the env file for the resolved environment, falling back to `.env`.
Future<void> loadEnv() async {
  // `Uri.base` is safe on both targets: on the VM it is the working-directory
  // file URI, whose host is empty, so the Android build behaves exactly as before.
  final env = resolveEnvName(currentHost: Uri.base.host);
  final file = envFileFor(env);

  if (kDebugMode) {
    debugPrint('ENV: loading $env -> $file');
  }

  try {
    await dotenv.load(fileName: file);
  } catch (_) {
    await dotenv.load(fileName: '.env');
  }
}

/// Base URL for the Frappe site. Read through here rather than `dotenv.get` at
/// call sites so a missing key fails in one recognisable place.
String get erpBaseUrl => dotenv.get('ERP_BASE_URL', fallback: '');

/// Multi-tenant site name for the `X-Frappe-Site-Name` header.
String get frappeSiteName => dotenv.get('FRAPPE_SITE', fallback: '');
