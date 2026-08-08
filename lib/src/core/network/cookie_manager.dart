import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/storage_keys.dart';
import '../diagnostics/error_reporter.dart';

/// Persists the Frappe session cookie so a courier is not re-prompted for their
/// PIN every cold start.
///
/// Copied from the POS app's `core/network/cookie_manager.dart`, minus the web
/// branches — this app is Android only, so cookies are always ours to manage.
/// Storage failures degrade to "no stored session" instead of blocking the
/// request; the courier just logs in again.
class CookieManager {
  const CookieManager({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  Future<void> saveFromResponse(Response<dynamic> response) async {
    try {
      final cookies = response.headers['set-cookie'];
      if (cookies == null || cookies.isEmpty) return;

      await _storage.write(
        key: SecureStorageKeys.sessionCookies,
        value: cookies.join('; '),
      );

      for (final cookie in cookies) {
        if (cookie.startsWith('sid=')) {
          final sid = cookie.split(';').first.split('=').last;
          if (sid.isNotEmpty && sid != 'Guest') {
            await _storage.write(
              key: SecureStorageKeys.sessionId,
              value: sid,
            );
          }
          break;
        }
      }
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'CookieManager.saveFromResponse',
        summary: 'Could not persist session cookies; session is in-memory only',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<String?> loadCookieHeader() async {
    try {
      return await _storage.read(key: SecureStorageKeys.sessionCookies);
    } catch (_) {
      return null;
    }
  }

  Future<void> attachTo(RequestOptions options) async {
    final cookies = await loadCookieHeader();
    if (cookies != null && cookies.isNotEmpty) {
      options.headers['Cookie'] = cookies;
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: SecureStorageKeys.sessionCookies);
      await _storage.delete(key: SecureStorageKeys.sessionId);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'CookieManager.clear',
        summary: 'Could not clear stored cookies',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
