import 'package:dio/dio.dart';

import '../env/app_build_identity.dart';
import 'app_upgrade_signal.dart';

/// Header names the server's per-app release gate reads
/// (`jarz_pos.api.app_release`, contract section 1).
///
/// **Never `X-Jarz-Build`.** That header is the POS app's floor; sending it
/// from the courier would make the backend judge this app against the POS build
/// line and answer 426 to every request.
const kAppHeader = 'X-Jarz-App';
const kAppBuildHeader = 'X-Jarz-App-Build';
const kPlatformHeader = 'X-Jarz-Platform';

/// Stamps every request with who is calling, and turns a 426 into the signal
/// the update gate listens to.
class AppIdentityInterceptor extends Interceptor {
  AppIdentityInterceptor({AppBuildIdentityLoader? loader})
    : _loader = loader ?? loadAppBuildIdentity;

  final AppBuildIdentityLoader _loader;

  /// Resolved once: PackageInfo is a platform-channel call and this runs on
  /// every request.
  Future<AppBuildIdentity?>? _identity;

  Future<AppBuildIdentity?> _resolve() {
    return _identity ??= () async {
      try {
        return await _loader();
      } catch (_) {
        // Unreadable build info (a background isolate without the plugin, a
        // test host). The request still goes out, just without a build number.
        return null;
      }
    }();
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final identity = await _resolve();
    options.headers[kAppHeader] = kAppName;
    options.headers[kPlatformHeader] =
        identity?.platform ?? AppBuildIdentity.currentPlatformToken();
    final build = identity?.buildNumber;
    if (build != null) {
      options.headers[kAppBuildHeader] = '$build';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == kUpgradeRequiredStatus) {
      AppUpgradeSignal.instance.report(readUpgradeRefusal(err.response?.data));
    }
    handler.next(err);
  }
}
