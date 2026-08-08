import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/diagnostics/error_reporter.dart';

/// A deeplink into an OEM's app-killer settings screen.
@immutable
class OemAutostartTarget {
  const OemAutostartTarget({
    required this.manufacturer,
    required this.package,
    required this.activity,
    required this.label,
  });

  final String manufacturer;
  final String package;
  final String activity;

  /// English label naming the screen, so a supervisor on the phone can say
  /// "look for Autostart" and match what the courier sees.
  final String label;
}

/// Chinese-OEM battery managers are the single biggest cause of a foreground
/// service dying mid-shift, and no permission or API tells you they are on.
///
/// Xiaomi (MIUI), Oppo/Realme (ColorOS), Vivo (FuntouchOS), Huawei (EMUI) and
/// Samsung (One UI, "sleeping apps") all ship an app killer that is *on by
/// default* and independent of `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`. A courier
/// cannot be expected to find these screens; the app has to take them there.
///
/// The activity names below are stable across many firmware versions but are not
/// guaranteed — hence [openFor] falls back to the app's own system settings page
/// rather than failing, and the health screen explains what to look for in words
/// as well.
abstract final class OemAutostart {
  static const List<OemAutostartTarget> targets = <OemAutostartTarget>[
    OemAutostartTarget(
      manufacturer: 'xiaomi',
      package: 'com.miui.securitycenter',
      activity: 'com.miui.permcenter.autostart.AutoStartManagementActivity',
      label: 'Security → Permissions → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'redmi',
      package: 'com.miui.securitycenter',
      activity: 'com.miui.permcenter.autostart.AutoStartManagementActivity',
      label: 'Security → Permissions → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'poco',
      package: 'com.miui.securitycenter',
      activity: 'com.miui.permcenter.autostart.AutoStartManagementActivity',
      label: 'Security → Permissions → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'oppo',
      package: 'com.coloros.safecenter',
      activity: 'com.coloros.safecenter.permission.startup.StartupAppListActivity',
      label: 'Phone Manager → Startup Manager',
    ),
    OemAutostartTarget(
      manufacturer: 'realme',
      package: 'com.coloros.safecenter',
      activity: 'com.coloros.safecenter.permission.startup.StartupAppListActivity',
      label: 'Phone Manager → Startup Manager',
    ),
    OemAutostartTarget(
      manufacturer: 'vivo',
      package: 'com.vivo.permissionmanager',
      activity: 'com.vivo.permissionmanager.activity.BgStartUpManagerActivity',
      label: 'i Manager → App Manager → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'huawei',
      package: 'com.huawei.systemmanager',
      activity: 'com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity',
      label: 'Phone Manager → Startup Manager',
    ),
    OemAutostartTarget(
      manufacturer: 'honor',
      package: 'com.huawei.systemmanager',
      activity: 'com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity',
      label: 'Phone Manager → Startup Manager',
    ),
    OemAutostartTarget(
      manufacturer: 'samsung',
      package: 'com.samsung.android.lool',
      activity: 'com.samsung.android.sm.ui.battery.BatteryActivity',
      label: 'Device care → Battery → Background usage limits',
    ),
  ];

  /// True when this manufacturer is known to kill background work aggressively.
  /// Drives whether the health screen shows the autostart row at all — nagging a
  /// stock-Android user about a screen they do not have is noise.
  static bool isAggressive(String manufacturer) => targetFor(manufacturer) != null;

  static OemAutostartTarget? targetFor(String manufacturer) {
    final key = manufacturer.toLowerCase().trim();
    if (key.isEmpty) return null;
    for (final target in targets) {
      if (key.contains(target.manufacturer)) return target;
    }
    return null;
  }

  /// Opens the OEM screen. Returns false when nothing could be opened, so the UI
  /// can fall back to the written instructions instead of silently doing nothing —
  /// a dead "Fix" button is worse than no button.
  static Future<bool> openFor(String manufacturer) async {
    final target = targetFor(manufacturer);
    if (target == null) return false;

    // `android-app://` is the documented scheme for launching a component via an
    // implicit intent URI from outside the app.
    final uri = Uri.parse(
      'intent:#Intent;component=${target.package}/${target.activity};end',
    );

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      return launched;
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'OemAutostart.openFor',
        summary: 'Could not open ${target.package} autostart screen',
        error: error,
        stackTrace: stackTrace,
        details: <String, Object?>{'manufacturer': manufacturer},
      );
      return false;
    }
  }
}
