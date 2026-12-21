import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'src/core/app.dart';
import 'src/core/constants/storage_keys.dart';
import 'src/core/diagnostics/error_reporter.dart';
import 'src/core/env/env.dart';
import 'src/core/platform/native_platform.dart';

/// High-priority data messages must be handled even when the app is not running,
/// so this has to be a top-level `vm:entry-point` function.
///
/// It does almost nothing on purpose: a background isolate has no UI, no Riverpod
/// container and a few seconds to live. Waking the app is the whole job — the run
/// sheet refreshes and the queue sweeps on resume.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Nothing useful to do here, and throwing from a background isolate handler
    // just produces a platform-level crash report.
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  _installGlobalErrorHandling();

  // Every step below is individually survivable. A courier standing at a gate at
  // 6am must get a usable app even if the env file is missing, Hive will not open,
  // or Firebase is not configured on this build.
  await _loadEnvSafely();
  await _initStorageSafely();
  await _initFirebaseSafely();

  if (!kIsWeb) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    // Portrait only: this is a one-handed app used while standing, and a landscape
    // layout for the action bar would be dead code.
    //
    // Not applied on web. A browser window has no orientation to lock, and
    // `setPreferredOrientations` on a desktop-sized viewport is at best a no-op
    // and at worst a fight with the window manager.
    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
  }

  runApp(const ProviderScope(child: JarzCourierApp()));
}

Future<void> _loadEnvSafely() async {
  try {
    await loadEnv();
  } catch (error, stackTrace) {
    ErrorReporter.instance.capture(
      source: 'Env',
      summary: 'Environment file failed to load; base URL may be empty',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// Opens the settings box up front so `localeNotifierProvider` can read the stored
/// locale synchronously — otherwise the first frame renders in the default locale
/// and then visibly flips.
Future<void> _initStorageSafely() async {
  try {
    await Hive.initFlutter();
    if (!Hive.isBoxOpen(HiveBoxes.appSettings)) {
      await Hive.openBox(HiveBoxes.appSettings);
    }
  } catch (error, stackTrace) {
    ErrorReporter.instance.capture(
      source: 'Storage',
      summary: 'Hive unavailable; preferences and queue fall back to memory',
      error: error,
      stackTrace: stackTrace,
      details: const <String, Object?>{'box': HiveBoxes.appSettings},
    );
  }
}

Future<void> _initFirebaseSafely() async {
  // Skipped on web, deliberately and for now.
  //
  // `Firebase.initializeApp()` with no `options:` reads `google-services.json`,
  // which is Android-only; on web it needs an explicit `FirebaseOptions` plus a
  // `firebase-messaging-sw.js` service worker. Worth doing, but push on iOS Safari
  // additionally requires the courier to install the PWA to their home screen
  // (16.4+), so half-wiring it here would produce a token nothing can deliver to.
  //
  // The web courier is looking at the screen while they work; the value of push is
  // the *background* case, which Safari does not give us anyway. Left as a
  // follow-up rather than a broken dependency.
  if (kIsWeb) {
    return;
  }

  // iPhone: with no GoogleService-Info.plist in the bundle, native Firebase
  // setup raises an Objective-C exception that Dart cannot catch and the app
  // dies at launch. Ask the native side first and skip Firebase when absent.
  if (isNativeIos && !await _iosHasFirebasePlist()) {
    ErrorReporter.instance.capture(
      source: 'Firebase',
      summary: 'GoogleService-Info.plist missing from this iOS build; '
          'continuing without push',
    );
    return;
  }

  try {
    if (Firebase.apps.isEmpty) {
      // Throws until `google-services.json` (Android) is added. Push is an optimisation, not
      // a dependency — the app is fully usable without it.
      await Firebase.initializeApp();
    }
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (error, stackTrace) {
    ErrorReporter.instance.capture(
      source: 'Firebase',
      summary: 'Firebase not configured; continuing without push',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// Answered by `AppDelegate.swift`: is `GoogleService-Info.plist` in the bundle?
/// Any failure to ask counts as "no", because the other answer is a crash.
Future<bool> _iosHasFirebasePlist() async {
  try {
    const channel = MethodChannel('com.orderjarz.courier/ios_config');
    return await channel.invokeMethod<bool>('hasFirebasePlist') ?? false;
  } catch (_) {
    return false;
  }
}

void _installGlobalErrorHandling() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    ErrorReporter.instance.capture(
      source: 'Flutter',
      summary: details.summary.toString(),
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (error, stackTrace) {
    ErrorReporter.instance.capture(
      source: 'PlatformDispatcher',
      summary: 'Unhandled platform error',
      error: error,
      stackTrace: stackTrace,
    );
    // Swallowed deliberately: an unhandled async error must not take down a
    // courier mid-shift. It is captured and visible in Settings → Diagnostics.
    return true;
  };

  if (kDebugMode) {
    debugPrint('Jarz Courier starting (${resolveEnvName()})');
  }
}
