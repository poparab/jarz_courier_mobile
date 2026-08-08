import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Environment resolution, copied in shape from the POS app so the two apps are
/// built and deployed with the same `--dart-define` conventions.
///
/// Android-only, so there is no web-host branch: the compile-time `ENV` define
/// wins, then the compile-time base URL, then release/debug.
String resolveEnvName({
  String rawEnv = const String.fromEnvironment('ENV', defaultValue: ''),
  String compiledBaseUrl =
      const String.fromEnvironment('ERP_BASE_URL', defaultValue: ''),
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
  final env = resolveEnvName();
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
