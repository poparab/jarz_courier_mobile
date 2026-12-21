import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/platform/native_platform.dart';

/// Explains, then asks for, background-capable location on the native iPhone app.
///
/// iOS shows its permission sheet once per state change and a refusal is hard to
/// undo, so the courier first reads *why* in plain Arabic. The system request is
/// then made once: with both usage strings in Info.plist iOS asks for "While
/// Using" and later offers its own "Change to Always Allow" upgrade. Tracking
/// works on "While Using" too, because the stream is started in the foreground
/// with background updates enabled (blue location indicator).
///
/// No-op on Android and web, and when the answer is already final.
Future<void> promptForIosBackgroundLocation(BuildContext context) async {
  if (!isNativeIos) return;

  final current = await Geolocator.checkPermission();
  // Always: nothing to ask. DeniedForever: a prompt cannot appear; the health
  // screen offers the Settings shortcut instead.
  if (current == LocationPermission.always ||
      current == LocationPermission.deniedForever) {
    return;
  }
  // Already While Using: iOS decides itself when to offer the upgrade, and a
  // dialog that leads to no prompt would just be noise.
  if (current == LocationPermission.whileInUse) return;

  if (!context.mounted) return;
  final strings = AppStrings.of(context);
  final proceed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.my_location, size: 36),
      title: Text(strings.iosLocationPromptTitle),
      content: Text(strings.iosLocationPromptBody),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(strings.iosLocationPromptNotNow),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(strings.iosLocationPromptContinue),
        ),
      ],
    ),
  );
  if (proceed != true) return;

  await Geolocator.requestPermission();
}
