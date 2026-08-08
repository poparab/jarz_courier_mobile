import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/storage_keys.dart';

/// Stores the Frappe `sid` and the last-used phone number in Android's
/// EncryptedSharedPreferences.
///
/// The PIN is **never** persisted. A stolen handset with a cached PIN is a
/// stolen courier identity; a cached session id at least dies with a
/// force-unbind from Desk.
class SessionManager {
  SessionManager({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  Future<String?> getSessionId() async {
    try {
      return await _storage.read(key: SecureStorageKeys.sessionId);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSessionId(String sessionId) async {
    try {
      await _storage.write(key: SecureStorageKeys.sessionId, value: sessionId);
    } catch (_) {
      // Non-fatal: the session still works for the life of this process.
    }
  }

  Future<bool> hasStoredSession() async {
    final sid = await getSessionId();
    return sid != null && sid.isNotEmpty && sid != 'Guest';
  }

  Future<String?> getLastPhone() async {
    try {
      return await _storage.read(key: SecureStorageKeys.lastPhone);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastPhone(String phone) async {
    try {
      await _storage.write(key: SecureStorageKeys.lastPhone, value: phone);
    } catch (_) {}
  }

  Future<void> clearSession() async {
    try {
      await _storage.delete(key: SecureStorageKeys.sessionId);
    } catch (_) {}
  }
}

final sessionManagerProvider = Provider<SessionManager>((ref) {
  return SessionManager();
});
