import 'package:flutter/foundation.dart';

/// The server's location gate on arrived / delivered / failed.
///
/// Arrives at the top level of the run payload as
/// `action_gate: {enabled, radius_m, max_fix_age_sec}`. Every field is optional
/// and null-safe: an older server sends none of it, which parses to
/// [ActionGate.disabled] and keeps the app quiet — the gate can only be
/// *explained* by this app, never enforced by it.
@immutable
class ActionGate {
  const ActionGate({
    this.enabled = false,
    this.radiusM,
    this.maxFixAgeSec,
  });

  static const ActionGate disabled = ActionGate();

  /// The server will refuse the three transitions when the location is stale or
  /// too far from the customer's pin.
  final bool enabled;
  final int? radiusM;

  /// How old the courier's newest server-side fix may be before the server
  /// answers `CourierTrackingStale`.
  final int? maxFixAgeSec;

  static ActionGate fromJson(Object? raw) {
    if (raw is! Map) return disabled;
    return ActionGate(
      enabled: raw['enabled'] == true || raw['enabled'] == 1,
      radiusM: _int(raw['radius_m']),
      maxFixAgeSec: _int(raw['max_fix_age_sec']),
    );
  }

  /// Whether a fix taken at [lastFixAt] is too old for the server to accept, as
  /// of [now]. `false` when the gate is off, the age limit is unknown, or there
  /// has been no fix this session to judge (a fresh app start is not evidence of
  /// a broken tracker — the first fix is still arriving).
  bool isStale(DateTime? lastFixAt, {DateTime? now}) {
    final limit = maxFixAgeSec;
    if (!enabled || limit == null || limit <= 0 || lastFixAt == null) {
      return false;
    }
    final age = (now ?? DateTime.now()).difference(lastFixAt);
    return age.inSeconds > limit;
  }

  static int? _int(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  @override
  bool operator ==(Object other) =>
      other is ActionGate &&
      other.enabled == enabled &&
      other.radiusM == radiusM &&
      other.maxFixAgeSec == maxFixAgeSec;

  @override
  int get hashCode => Object.hash(enabled, radiusM, maxFixAgeSec);
}
