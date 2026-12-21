import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/platform/native_platform.dart';

/// C11 — FCM registration and high-priority data messages.
///
/// ## Data messages, not notification messages
///
/// The backend sends **data-only** high-priority messages. A `notification`
/// payload is rendered by the OS and delivered to the app only when it is
/// foregrounded, which is useless for waking a run-sheet refresh or nudging a
/// stalled ping flush. A data message with `priority: high` reaches
/// `onBackgroundMessage` even in Doze, which is the whole point of C9's
/// stale-ping watchdog.
///
/// ## Every call here is best-effort
///
/// Firebase is not configured until `google-services.json` is in place, so
/// [initialize] tolerates a missing app rather than crashing at startup. A
/// courier with no push still has a fully working app — push is an optimisation,
/// not a dependency.
class PushService {
  PushService({FirebaseMessaging? messaging}) : _injected = messaging;

  final FirebaseMessaging? _injected;

  final StreamController<Map<String, dynamic>> _messages =
      StreamController<Map<String, dynamic>>.broadcast();

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<String>? _onTokenSub;
  bool _available = false;

  /// Data payloads from the server. Consumers decide what to do with them; this
  /// class does not know about run sheets or duty.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  bool get isAvailable => _available;

  FirebaseMessaging? get _messaging {
    if (_injected != null) return _injected;
    if (Firebase.apps.isEmpty) return null;
    try {
      return FirebaseMessaging.instance;
    } catch (_) {
      return null;
    }
  }

  /// Wires up listeners. Returns the current token, or null when push is not
  /// available on this build.
  Future<String?> initialize({
    void Function(String token)? onTokenRefresh,
  }) async {
    final messaging = _messaging;
    if (messaging == null) {
      _available = false;
      if (kDebugMode) {
        debugPrint('PUSH: Firebase not configured; push disabled');
      }
      return null;
    }

    _available = true;

    try {
      // POST_NOTIFICATIONS on Android 13+. Declined is survivable: data messages
      // still arrive, the courier just sees no banner.
      await messaging.requestPermission(alert: true, badge: false, sound: true);

      if (isNativeIos) {
        // Show banners while the app is open, and make sure the APNs token has
        // arrived before asking FCM for its token (it throws otherwise).
        await messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: false,
          sound: true,
        );
        await _waitForApnsToken(messaging);
      }

      _onMessageSub ??= FirebaseMessaging.onMessage.listen((message) {
        if (!_messages.isClosed) {
          _messages.add(Map<String, dynamic>.from(message.data));
        }
      });

      _onTokenSub ??= messaging.onTokenRefresh.listen((token) {
        // A rotated token that is never re-registered means the courier silently
        // stops receiving assignments — the failure is invisible from the
        // handset, so re-registration is not optional.
        onTokenRefresh?.call(token);
      });

      return await messaging.getToken();
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'PushService.initialize',
        summary: 'Push setup failed; continuing without push',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// iOS only. `getToken` fails with `apns-token-not-set` until APNs has handed
  /// the handset a token, which usually takes a second or two after launch.
  /// Gives up quietly: push is an optimisation, and `onTokenRefresh` re-registers
  /// the token when it does arrive.
  Future<void> _waitForApnsToken(FirebaseMessaging messaging) async {
    for (var attempt = 0; attempt < 10; attempt++) {
      try {
        if (await messaging.getAPNSToken() != null) return;
      } catch (_) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  Future<String?> currentToken() async {
    final messaging = _messaging;
    if (messaging == null) return null;
    try {
      if (isNativeIos) await _waitForApnsToken(messaging);
      return await messaging.getToken();
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _onMessageSub?.cancel();
    _onTokenSub?.cancel();
    _messages.close();
  }
}

final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService();
  ref.onDispose(service.dispose);
  return service;
});
