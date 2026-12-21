import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';

import '../constants/storage_keys.dart';
import '../diagnostics/error_reporter.dart';
import '../platform/native_platform.dart';

/// Everything `Courier Device` needs about this handset.
@immutable
class DeviceIdentity {
  const DeviceIdentity({
    required this.deviceId,
    required this.deviceModel,
    required this.osVersion,
    required this.appVersion,
    required this.manufacturer,
  });

  /// Stable per-install id → `Courier Device.device_id`.
  final String deviceId;

  /// e.g. "Xiaomi Redmi Note 12" → `Courier Device.device_model`.
  final String deviceModel;

  /// e.g. "Android 13 (SDK 33)" → `Courier Device.os_version`.
  final String osVersion;

  /// e.g. "1.4.0+37" → `Courier Device.app_version`.
  final String appVersion;

  /// Lowercased manufacturer. Drives which OEM autostart screen the Tracking
  /// Health screen offers, which is the single highest-value diagnostic on cheap
  /// Chinese handsets.
  final String manufacturer;

  Map<String, dynamic> toRegistrationPayload() => <String, dynamic>{
        'device_id': deviceId,
        'device_model': deviceModel,
        'os_version': osVersion,
        'app_version': appVersion,
      };
}

/// Resolves and caches [DeviceIdentity].
///
/// The id is a generated UUID kept in secure storage rather than an Android
/// hardware id: `ANDROID_ID` is scoped per signing key and per user profile and
/// changes on a factory reset anyway, and reading hardware identifiers is a
/// Play-policy liability for no benefit. The backend explicitly does *not* make
/// `device_id` unique at the DB level, so a handset handed to another courier can
/// be rebound and the old row survives as history.
class DeviceIdentityService {
  DeviceIdentityService({
    FlutterSecureStorage? storage,
    DeviceInfoPlugin? deviceInfo,
    Uuid? uuid,
  })  : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            ),
        _deviceInfo = deviceInfo ?? DeviceInfoPlugin(),
        _uuid = uuid ?? const Uuid();

  final FlutterSecureStorage _storage;
  final DeviceInfoPlugin _deviceInfo;
  final Uuid _uuid;

  DeviceIdentity? _cached;

  Future<DeviceIdentity> resolve() async {
    final cached = _cached;
    if (cached != null) return cached;

    final deviceId = await _resolveDeviceId();

    var model = 'unknown';
    var osVersion = 'unknown';
    var manufacturer = 'unknown';
    try {
      if (isNativeIos) {
        final ios = await _deviceInfo.iosInfo;
        manufacturer = 'apple';
        model = 'Apple ${ios.utsname.machine}'.trim();
        osVersion = 'iOS ${ios.systemVersion}';
      } else {
        final android = await _deviceInfo.androidInfo;
        manufacturer = android.manufacturer.toLowerCase().trim();
        model = '${android.manufacturer} ${android.model}'.trim();
        osVersion =
            'Android ${android.version.release} (SDK ${android.version.sdkInt})';
      }
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'DeviceIdentityService',
        summary: 'Could not read device info; registering with placeholders',
        error: error,
        stackTrace: stackTrace,
      );
    }

    var appVersion = 'unknown';
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = '${info.version}+${info.buildNumber}';
    } catch (_) {
      // Non-fatal — the field is informational on the Desk form.
    }

    final identity = DeviceIdentity(
      deviceId: deviceId,
      deviceModel: model,
      osVersion: osVersion,
      appVersion: appVersion,
      manufacturer: manufacturer,
    );
    _cached = identity;
    return identity;
  }

  Future<String> _resolveDeviceId() async {
    try {
      final existing = await _storage.read(key: SecureStorageKeys.deviceId);
      if (existing != null && existing.isNotEmpty) return existing;

      final generated = _uuid.v4();
      await _storage.write(key: SecureStorageKeys.deviceId, value: generated);
      return generated;
    } catch (error, stackTrace) {
      // Secure storage is broken. Fall back to a process-lifetime id so login
      // still works; the courier will simply rebind next launch. Better than
      // refusing to start.
      ErrorReporter.instance.capture(
        source: 'DeviceIdentityService',
        summary: 'Secure storage unavailable; device id will not persist',
        error: error,
        stackTrace: stackTrace,
      );
      return _uuid.v4();
    }
  }
}

final deviceIdentityServiceProvider = Provider<DeviceIdentityService>((ref) {
  return DeviceIdentityService();
});

final deviceIdentityProvider = FutureProvider<DeviceIdentity>((ref) {
  return ref.watch(deviceIdentityServiceProvider).resolve();
});
