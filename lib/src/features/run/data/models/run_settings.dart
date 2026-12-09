import 'package:flutter/foundation.dart';

/// Server-driven knobs for the pin-feedback and failed-photo features.
///
/// Arrives with the run payload (top level, or inside `action_gate`/`settings`).
/// Every field tolerates absence — an older server sends none of it — and falls
/// back to the defaults below, so an installed app can never be bricked by a
/// payload that predates these keys.
@immutable
class RunSettings {
  const RunSettings({
    this.farFromPinM = defaultFarFromPinM,
    this.requireFailedPhoto = false,
  });

  /// Matches the server's `anomaly.FAR_FROM_PIN_M`.
  static const int defaultFarFromPinM = 150;

  static const RunSettings defaults = RunSettings();

  /// Beyond this distance from the saved pin the courier is asked whether the
  /// customer is somewhere else.
  final int farFromPinM;

  /// A failed delivery needs a camera photo before it can be recorded.
  final bool requireFailedPhoto;

  static RunSettings fromPayload(Map<String, dynamic> payload) {
    final sources = <Map<dynamic, dynamic>>[
      payload,
      if (payload['settings'] is Map) payload['settings'] as Map,
      if (payload['action_gate'] is Map) payload['action_gate'] as Map,
    ];
    int? far;
    bool? photo;
    for (final source in sources) {
      far ??= _positiveInt(source['far_from_pin_m']);
      photo ??= _bool(source['require_failed_photo']);
    }
    return RunSettings(
      farFromPinM: far ?? defaultFarFromPinM,
      requireFailedPhoto: photo ?? false,
    );
  }

  static int? _positiveInt(Object? value) {
    final parsed = value is num ? value.toInt() : int.tryParse('$value');
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  static bool? _bool(Object? value) {
    if (value == true || value == 1 || value == '1') return true;
    if (value == false || value == 0 || value == '0') return false;
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is RunSettings &&
      other.farFromPinM == farFromPinM &&
      other.requireFailedPhoto == requireFailedPhoto;

  @override
  int get hashCode => Object.hash(farFromPinM, requireFailedPhoto);
}
