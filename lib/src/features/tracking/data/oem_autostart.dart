import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/diagnostics/error_reporter.dart';

/// What [OemAutostart.openFor] actually managed to open.
///
/// The caller needs to tell these apart: landing on the OEM's own killer screen
/// and landing on the generic app-info page require different instructions, and
/// telling a courier to "tap Autostart" on a screen that has no such row is how
/// they give up and stop reporting the problem.
enum OemAutostartResult {
  /// The manufacturer's own background-restriction screen opened.
  oemScreen,

  /// Fell back to this app's entry in system Settings. Always available, and on
  /// Samsung it is actually the better destination — see [OemAutostart].
  appSettings,

  /// Nothing opened. The UI must show written steps.
  failed,
}

/// A deeplink into an OEM's app-killer settings screen.
@immutable
class OemAutostartTarget {
  const OemAutostartTarget({
    required this.manufacturer,
    required this.components,
    required this.label,
    this.preferAppSettings = false,
  });

  final String manufacturer;

  /// `package/activity` candidates, most-current firmware first.
  ///
  /// A list rather than one string because these components move between OS
  /// versions and the old one simply ceases to exist. A Samsung device on
  /// One UI 6 threw ACTIVITY_NOT_FOUND for
  /// `com.samsung.android.sm.ui.battery.BatteryActivity`, which is correct for
  /// older builds — one hardcoded name is a guess with a shelf life.
  final List<String> components;

  /// Written path, so a supervisor on the phone can say "look for X" and match
  /// what the courier is seeing.
  final String label;

  /// Skip the OEM screen and go straight to this app's settings entry.
  final bool preferAppSettings;
}

/// OEM battery managers are the single biggest cause of a foreground service
/// dying mid-shift, and no permission or API reports that they are on.
///
/// Xiaomi (MIUI), Oppo/Realme (ColorOS), Vivo (FuntouchOS), Huawei (EMUI) and
/// Samsung (One UI) all ship an app killer that is on by default and entirely
/// independent of `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`. A courier cannot be
/// expected to find these screens, so the app has to take them there.
///
/// **Samsung is deliberately routed to app settings instead of the OEM screen.**
/// One UI's "Background usage limits" lists only apps the system has already
/// classified, so a freshly installed app is not in it — which is exactly the
/// "I can't find the app in background usage limits" dead end. The reliable path
/// is Settings → Apps → this app → Battery → Unrestricted, and the app-info page
/// lands one tap from it.
abstract final class OemAutostart {
  static const List<OemAutostartTarget> targets = <OemAutostartTarget>[
    OemAutostartTarget(
      manufacturer: 'xiaomi',
      components: <String>[
        'com.miui.securitycenter/com.miui.permcenter.autostart.AutoStartManagementActivity',
        'com.miui.securitycenter/com.miui.powercenter.PowerSettings',
      ],
      label: 'Security → Permissions → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'redmi',
      components: <String>[
        'com.miui.securitycenter/com.miui.permcenter.autostart.AutoStartManagementActivity',
        'com.miui.securitycenter/com.miui.powercenter.PowerSettings',
      ],
      label: 'Security → Permissions → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'poco',
      components: <String>[
        'com.miui.securitycenter/com.miui.permcenter.autostart.AutoStartManagementActivity',
      ],
      label: 'Security → Permissions → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'oppo',
      components: <String>[
        'com.coloros.safecenter/com.coloros.safecenter.permission.startup.StartupAppListActivity',
        'com.coloros.safecenter/com.coloros.safecenter.startupapp.StartupAppListActivity',
        'com.oppo.safe/com.oppo.safe.permission.startup.StartupAppListActivity',
      ],
      label: 'Privacy permissions → Startup manager',
    ),
    OemAutostartTarget(
      manufacturer: 'realme',
      components: <String>[
        'com.coloros.safecenter/com.coloros.safecenter.permission.startup.StartupAppListActivity',
      ],
      label: 'Privacy permissions → Startup manager',
    ),
    OemAutostartTarget(
      manufacturer: 'vivo',
      components: <String>[
        'com.vivo.permissionmanager/com.vivo.permissionmanager.activity.BgStartUpManagerActivity',
        'com.iqoo.secure/com.iqoo.secure.ui.phoneoptimize.BgStartUpManager',
      ],
      label: 'i Manager → App manager → Autostart',
    ),
    OemAutostartTarget(
      manufacturer: 'huawei',
      components: <String>[
        'com.huawei.systemmanager/com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity',
        'com.huawei.systemmanager/com.huawei.systemmanager.optimize.process.ProtectActivity',
      ],
      label: 'Phone Manager → Startup manager',
    ),
    OemAutostartTarget(
      manufacturer: 'honor',
      components: <String>[
        'com.huawei.systemmanager/com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity',
      ],
      label: 'Phone Manager → Startup manager',
    ),
    OemAutostartTarget(
      manufacturer: 'samsung',
      // Kept for completeness, but preferAppSettings sends us to app info first:
      // One UI's list only shows apps the system already classified, so a new
      // install is absent from it and the courier hunts for a row that is not there.
      components: <String>[
        'com.samsung.android.lool/com.samsung.android.sm.battery.ui.BatteryActivity',
        'com.samsung.android.lool/com.samsung.android.sm.ui.battery.BatteryActivity',
      ],
      label: 'Apps → Jarz Courier → Battery → Unrestricted',
      preferAppSettings: true,
    ),
  ];

  /// True when this manufacturer is known to kill background work aggressively.
  static bool isAggressive(String manufacturer) => targetFor(manufacturer) != null;

  static OemAutostartTarget? targetFor(String manufacturer) {
    final key = manufacturer.toLowerCase().trim();
    if (key.isEmpty) return null;
    for (final target in targets) {
      if (key.contains(target.manufacturer)) return target;
    }
    return null;
  }

  /// Opens the most useful settings screen available for [manufacturer].
  ///
  /// Never throws and never silently does nothing: it walks the OEM candidates,
  /// then falls back to this app's own settings entry, which exists on every
  /// Android device. A dead "Fix" button is worse than no button, because the
  /// courier concludes the app is broken and stops trying.
  static Future<OemAutostartResult> openFor(String manufacturer) async {
    final target = targetFor(manufacturer);

    if (target != null && !target.preferAppSettings) {
      for (final component in target.components) {
        if (await _launch('intent:#Intent;component=$component;end')) {
          return OemAutostartResult.oemScreen;
        }
      }
    }

    if (await openAppSettings()) {
      return OemAutostartResult.appSettings;
    }

    // Samsung asked for app settings first; if that failed, the OEM screen is
    // still worth a try before giving up.
    if (target != null && target.preferAppSettings) {
      for (final component in target.components) {
        if (await _launch('intent:#Intent;component=$component;end')) {
          return OemAutostartResult.oemScreen;
        }
      }
    }

    ErrorReporter.instance.capture(
      source: 'OemAutostart.openFor',
      summary: 'No settings screen could be opened for $manufacturer',
      error: 'all candidates failed',
      details: <String, Object?>{
        'manufacturer': manufacturer,
        'candidates': target?.components ?? const <String>[],
      },
    );
    return OemAutostartResult.failed;
  }

  /// This app's entry in system Settings. Present on every Android device, so
  /// this is the one destination that cannot 404.
  ///
  /// Opened through geolocator's native `APPLICATION_DETAILS_SETTINGS` call, the
  /// same one the location-permission fix uses. It used to be an `intent://` URI
  /// handed to url_launcher, but url_launcher only fires ACTION_VIEW and never
  /// parses `intent:` URIs, so it returned false on every phone: the Samsung
  /// route (app settings first) always ended in "screen not found" (2026-12-12).
  static Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  /// A single candidate. Swallows ACTIVITY_NOT_FOUND rather than reporting it:
  /// missing components are the expected case when probing a list, and filing
  /// one diagnostic per miss buries the real failure in noise. Only exhausting
  /// every option is worth reporting.
  static Future<bool> _launch(String uri) async {
    try {
      return await launchUrl(
        Uri.parse(uri),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }
}
