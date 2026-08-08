import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/session/session_manager.dart';
import '../data/auth_repository.dart';
import '../data/models/courier_profile.dart';

enum AuthStatus { unknown, signedOut, signedIn }

@immutable
class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.profile,
    this.failure,
    this.busy = false,
  });

  final AuthStatus status;
  final CourierProfile? profile;
  final AuthFailure? failure;
  final bool busy;

  bool get isSignedIn => status == AuthStatus.signedIn && profile != null;

  AuthState copyWith({
    AuthStatus? status,
    CourierProfile? profile,
    AuthFailure? failure,
    bool clearFailure = false,
    bool? busy,
  }) {
    return AuthState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      failure: clearFailure ? null : (failure ?? this.failure),
      busy: busy ?? this.busy,
    );
  }
}

/// Manual `StateNotifier` — no `@riverpod`, no generated `.g.dart`.
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._repository, this._sessionManager)
      : super(const AuthState()) {
    restore();
  }

  final CourierAuthRepository _repository;
  final SessionManager _sessionManager;

  /// Resolves the session on cold start.
  ///
  /// A stored cookie is not proof of a live session (it may have been
  /// force-unbound from Desk), so it is validated. But a *network failure* must
  /// not sign the courier out — a rider starting their day in a basement garage
  /// would be locked out of a run sheet that is already cached. So: no session at
  /// all → signed out; session present but unverifiable → optimistically signed
  /// in, and the first real 401 clears it.
  Future<void> restore() async {
    final hasStored = await _sessionManager.hasStoredSession();
    if (!hasStored) {
      state = const AuthState(status: AuthStatus.signedOut);
      return;
    }

    final valid = await _repository.validateSession();
    if (!valid) {
      state = const AuthState(status: AuthStatus.signedOut);
      return;
    }

    final profile = await _repository.currentProfile();
    if (profile == null) {
      // Session is good but the binding is gone — the courier must sign in again
      // so the handset rebinds.
      state = const AuthState(status: AuthStatus.signedOut);
      return;
    }

    state = AuthState(status: AuthStatus.signedIn, profile: profile);
  }

  Future<bool> signIn({
    required String phone,
    required String pin,
    String? fcmToken,
  }) async {
    state = state.copyWith(busy: true, clearFailure: true);
    try {
      final profile = await _repository.signIn(
        phone: phone,
        pin: pin,
        fcmToken: fcmToken,
      );
      state = AuthState(status: AuthStatus.signedIn, profile: profile);
      return true;
    } on AuthFailure catch (failure) {
      state = AuthState(status: AuthStatus.signedOut, failure: failure);
      return false;
    } catch (error) {
      state = AuthState(
        status: AuthStatus.signedOut,
        failure: AuthFailure(AuthFailureKind.unknown, reason: error.toString()),
      );
      return false;
    }
  }

  /// Refreshes the FCM token on the bound device. Called when FCM rotates it.
  Future<void> refreshPushToken(String token) async {
    if (!state.isSignedIn) return;
    try {
      final profile = await _repository.registerDevice(fcmToken: token);
      state = state.copyWith(profile: profile);
    } on AuthFailure catch (failure) {
      // Do not sign the courier out over a push-token refresh; they can still
      // deliver, they just will not be woken by a notification.
      state = state.copyWith(failure: failure);
    }
  }

  Future<void> signOut() async {
    await _repository.signOut();
    state = const AuthState(status: AuthStatus.signedOut);
  }

  void clearFailure() => state = state.copyWith(clearFailure: true);
}

final authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref.watch(authRepositoryProvider),
    ref.watch(sessionManagerProvider),
  );
});

/// The courier party of the signed-in user, or null. Convenience for repositories
/// that need to scope a cache key per courier — a shared handset must not show
/// the previous rider's run sheet.
final currentCourierPartyProvider = Provider<String?>((ref) {
  return ref.watch(authNotifierProvider).profile?.party;
});

final lastPhoneProvider = FutureProvider<String?>((ref) {
  return ref.watch(authRepositoryProvider).lastPhone();
});
