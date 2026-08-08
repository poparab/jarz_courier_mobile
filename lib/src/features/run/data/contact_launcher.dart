import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/diagnostics/error_reporter.dart';

/// One-tap contact and navigation, all via `url_launcher` deeplinks.
///
/// ## Why WhatsApp is a first-class action, not an afterthought
///
/// In Egypt a courier reaches a customer on WhatsApp at least as often as by
/// voice: it is free over data, it works when the customer is screening unknown
/// numbers, and a location pin can be sent back through it. A "call" button alone
/// would model a country this app does not operate in.
///
/// ## Why navigation is a deeplink and not an embedded map
///
/// The courier already has Google Maps or Waze installed, already trusts its
/// traffic data, and already knows the gestures. Embedding a navigation engine
/// would mean a routing SDK, a billing account, an API key in the APK, and a
/// worse experience. The app's own map (`flutter_map` + OSM) is for *showing*
/// where a stop is, never for turn-by-turn.
class ContactLauncher {
  const ContactLauncher();

  /// Opens the dialler pre-filled. `tel:` rather than a direct call: placing a
  /// call without a confirmation step is one accidental pocket tap away from
  /// waking a customer at 2am, and it needs CALL_PHONE.
  Future<bool> call(String? phone) async {
    final normalized = _digits(phone);
    if (normalized == null) return false;
    return _launch(Uri(scheme: 'tel', path: normalized), 'tel');
  }

  /// Opens a WhatsApp chat.
  ///
  /// `wa.me` needs the international form with no `+` and no leading zero, so an
  /// Egyptian `01012345678` becomes `201012345678`. Getting this wrong opens
  /// WhatsApp on an "invalid number" screen, which reads to a courier as "the app
  /// is broken".
  Future<bool> whatsapp(String? phone, {String? message}) async {
    final international = toInternational(phone);
    if (international == null) return false;

    final uri = Uri.https('wa.me', '/$international', <String, String>{
      if (message != null && message.isNotEmpty) 'text': message,
    });
    return _launch(uri, 'whatsapp');
  }

  /// Opens turn-by-turn navigation to a pin.
  ///
  /// `google.navigation:` goes straight into guidance rather than a preview
  /// screen — a courier on a bike should not have to press "Start". Falls back to
  /// a `geo:` URI, which any maps app registers, and then to the Maps web URL.
  Future<bool> navigateTo({
    required double latitude,
    required double longitude,
    String? label,
  }) async {
    final candidates = <Uri>[
      Uri.parse('google.navigation:q=$latitude,$longitude&mode=d'),
      Uri.parse(
        'geo:$latitude,$longitude?q=$latitude,$longitude'
        '${label == null ? '' : '(${Uri.encodeComponent(label)})'}',
      ),
      Uri.parse(
        'https://www.google.com/maps/dir/?api=1'
        '&destination=$latitude,$longitude&travelmode=driving',
      ),
    ];

    for (final uri in candidates) {
      if (await _launch(uri, 'navigate')) return true;
    }
    return false;
  }

  /// Opens Waze specifically, for couriers who prefer it.
  Future<bool> navigateWithWaze({
    required double latitude,
    required double longitude,
  }) {
    return _launch(
      Uri.parse('waze://?ll=$latitude,$longitude&navigate=yes'),
      'waze',
    );
  }

  Future<bool> _launch(Uri uri, String what) async {
    try {
      // `canLaunchUrl` needs the matching `<queries>` entry in the manifest;
      // without it Android 11+ returns false for handlers that do exist. The
      // manifest declares tel/https/geo, and a false here is treated as "not
      // installed" so the UI can say so instead of failing silently.
      if (!await canLaunchUrl(uri)) return false;
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error, stackTrace) {
      ErrorReporter.instance.capture(
        source: 'ContactLauncher.$what',
        summary: 'Could not launch $uri',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  static String? _digits(String? phone) {
    if (phone == null) return null;
    final value = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    return value.isEmpty ? null : value;
  }

  /// Egyptian local → international, no `+`, no leading zero.
  ///
  /// Exposed for tests: this transformation is the difference between a working
  /// WhatsApp button and a broken one, and it is not obvious by inspection.
  static String? toInternational(String? phone) {
    var value = _digits(phone);
    if (value == null) return null;

    if (value.startsWith('+')) {
      value = value.substring(1);
    }
    if (value.startsWith('0020')) {
      value = value.substring(2); // -> 20…
    }
    if (value.startsWith('00')) {
      value = value.substring(2);
    }
    if (value.startsWith('0')) {
      // Local Egyptian form.
      value = '20${value.substring(1)}';
    }
    // Too short to be a real number — better to disable the button than to open
    // WhatsApp on an error page.
    if (value.length < 10) return null;
    return value;
  }
}

final contactLauncherProvider =
    Provider<ContactLauncher>((ref) => const ContactLauncher());
