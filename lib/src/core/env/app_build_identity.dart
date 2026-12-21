import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The `X-Jarz-App` value every courier request carries.
const kAppName = 'courier';

/// Who this build is, in the terms the server's release gate reads.
///
/// [buildNumber] is the number CI stamps into the APK (`github.run_number +
/// 100`), so it only goes up across releases and compares as an integer. A
/// locally-run build falls back to pubspec's `+N`, which is why [isGatable]
/// also insists on Android: a developer's laptop build must never be blocked.
@immutable
class AppBuildIdentity {
  const AppBuildIdentity({
    required this.platform,
    required this.buildNumber,
    required this.version,
  });

  /// Lowercase platform token the server matches on: `android`, `ios`, `web`.
  final String platform;

  /// Parsed build number, or `null` when it is not a usable integer.
  final int? buildNumber;

  /// Human-readable `1.3.0+4`.
  final String version;

  /// Android (APK) and the native iPhone app (TestFlight / App Store) can be
  /// stale in a way an update screen can fix. Web is whatever the server just
  /// served, and Safari reports `web`, never `ios`, so the iPhone web build is
  /// not gated.
  bool get isGatable =>
      (platform == 'android' || platform == 'ios') && buildNumber != null;

  static AppBuildIdentity fromPackageInfo(PackageInfo info) {
    return AppBuildIdentity(
      platform: currentPlatformToken(),
      buildNumber: int.tryParse(info.buildNumber.trim()),
      version: '${info.version}+${info.buildNumber}',
    );
  }

  static String currentPlatformToken() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.windows => 'windows',
      TargetPlatform.fuchsia => 'fuchsia',
    };
  }
}

typedef AppBuildIdentityLoader = Future<AppBuildIdentity> Function();

Future<AppBuildIdentity> loadAppBuildIdentity() async {
  final info = await PackageInfo.fromPlatform();
  return AppBuildIdentity.fromPackageInfo(info);
}
