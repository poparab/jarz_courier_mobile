import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/device/device_identity.dart';
import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/network/cookie_manager.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/session/session_manager.dart';
import 'models/courier_profile.dart';

/// Sign-in, device binding and session validation.
///
/// ## Why login uses core Frappe `/api/method/login`
///
/// The courier types a phone number and a PIN, but the credential store is still
/// `User`: Frappe resolves `usr` against `mobile_no` when
/// *System Settings → Allow Login using Mobile Number* is on. Keeping
/// authentication in core means the courier app inherits session handling, rate
/// limiting and password policy for free, and there is exactly one place a
/// courier account can be disabled.
///
/// **If the backend later exposes a dedicated PIN endpoint** (e.g.
/// `jarz_courier.api.device.login_with_pin`), the only change needed is
/// [signIn]'s first request — everything downstream reads the session cookie.
class CourierAuthRepository {
  CourierAuthRepository({
    required Dio dio,
    required SessionManager sessionManager,
    required CookieManager cookieManager,
    required DeviceIdentityService deviceIdentity,
  })  : _dio = dio,
        _sessionManager = sessionManager,
        _cookieManager = cookieManager,
        _deviceIdentity = deviceIdentity;

  final Dio _dio;
  final SessionManager _sessionManager;
  final CookieManager _cookieManager;
  final DeviceIdentityService _deviceIdentity;

  /// Authenticates, then binds this handset, then returns who the server says we
  /// are. All three, because a session without a binding is a courier who will
  /// silently receive no push and fail the duty gate.
  Future<CourierProfile> signIn({
    required String phone,
    required String pin,
    String? fcmToken,
  }) async {
    final normalizedPhone = normalizePhone(phone);

    try {
      await _dio.post<dynamic>(
        ApiEndpoints.login,
        data: <String, dynamic>{'usr': normalizedPhone, 'pwd': pin},
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        throw const AuthFailure(AuthFailureKind.badCredentials);
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        throw AuthFailure(AuthFailureKind.offline, reason: error.message);
      }
      throw AuthFailure(
        AuthFailureKind.unknown,
        reason: FrappeEnvelope.fromDioException(error).reason,
      );
    }

    await _sessionManager.saveLastPhone(normalizedPhone);

    final profile = await registerDevice(fcmToken: fcmToken);
    return profile;
  }

  /// Binds this handset to the signed-in courier.
  ///
  /// Idempotent server-side: re-registering the same `device_id` refreshes the
  /// FCM token and `last_seen_on` rather than creating a second row. Called on
  /// every launch for that reason — an FCM token rotates on the device and a
  /// stale one means the courier stops getting assignments.
  Future<CourierProfile> registerDevice({String? fcmToken}) async {
    final identity = await _deviceIdentity.resolve();

    try {
      final response = await _dio.post<dynamic>(
        ApiEndpoints.registerDevice,
        data: <String, dynamic>{
          ...identity.toRegistrationPayload(),
          if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
        },
      );
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.registerDevice,
      );
      return CourierProfile.fromJson(payload).copyWith(
        deviceBound: true,
        deviceId: identity.deviceId,
      );
    } on ApiFailure catch (failure) {
      throw _classifyBindingFailure(failure);
    } on DioException catch (error) {
      throw _classifyBindingFailure(FrappeEnvelope.fromDioException(error));
    }
  }

  /// Reads the current binding without changing it. Used by the splash gate.
  Future<CourierProfile?> currentProfile() async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getMyDevice);
      final payload = FrappeEnvelope.requireSuccess(
        response,
        endpoint: ApiEndpoints.getMyDevice,
      );
      final profile = CourierProfile.fromJson(payload);
      return profile.party.isEmpty ? null : profile;
    } on ApiFailure catch (failure) {
      ErrorReporter.instance.capture(
        source: 'CourierAuthRepository.currentProfile',
        summary: 'Could not read the current device binding',
        error: failure.reason,
      );
      return null;
    } on DioException catch (_) {
      return null;
    }
  }

  /// Cheap "is the cookie still good?" probe.
  Future<bool> validateSession() async {
    try {
      final response = await _dio.post<dynamic>(ApiEndpoints.getLoggedUser);
      final user = FrappeEnvelope.unwrap(response);
      return response.statusCode == 200 &&
          user != null &&
          user.toString() != 'Guest';
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() async {
    try {
      await _dio.post<dynamic>(ApiEndpoints.logout);
    } catch (_) {
      // A failed logout must still clear the local session — otherwise a courier
      // handing back a phone cannot get the next person signed in.
    } finally {
      await _sessionManager.clearSession();
      await _cookieManager.clear();
    }
  }

  Future<String?> lastPhone() => _sessionManager.getLastPhone();

  AuthFailure _classifyBindingFailure(ApiFailure failure) {
    final reason = failure.reason.toLowerCase();

    // The backend's strings are English-only and are matched here, not shown.
    // Order matters: "device" before the generic courier check.
    if (reason.contains('another device') ||
        reason.contains('already bound') ||
        reason.contains('active device')) {
      return AuthFailure(
        AuthFailureKind.deviceBoundElsewhere,
        reason: failure.reason,
      );
    }
    if (reason.contains('not a courier') ||
        reason.contains('employee') ||
        reason.contains('pos profile')) {
      return AuthFailure(AuthFailureKind.notACourier, reason: failure.reason);
    }
    if (failure.statusCode == null) {
      return AuthFailure(AuthFailureKind.offline, reason: failure.reason);
    }
    return AuthFailure(AuthFailureKind.unknown, reason: failure.reason);
  }

  /// Strips spaces, dashes and a leading `+20`/`0020` so `010 1234 5678`,
  /// `+201012345678` and `01012345678` are the same courier.
  ///
  /// Couriers type their number differently every time; normalising client-side
  /// avoids a support call for every variant.
  static String normalizePhone(String raw) {
    var value = raw.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (value.startsWith('+20')) {
      value = '0${value.substring(3)}';
    } else if (value.startsWith('0020')) {
      value = '0${value.substring(4)}';
    } else if (value.startsWith('20') && value.length == 12) {
      value = '0${value.substring(2)}';
    }
    return value;
  }
}

final authRepositoryProvider = Provider<CourierAuthRepository>((ref) {
  return CourierAuthRepository(
    dio: ref.watch(dioProvider),
    sessionManager: ref.watch(sessionManagerProvider),
    cookieManager: ref.watch(cookieManagerProvider),
    deviceIdentity: ref.watch(deviceIdentityServiceProvider),
  );
});
