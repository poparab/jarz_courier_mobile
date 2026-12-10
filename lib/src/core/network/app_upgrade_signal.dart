import 'package:flutter/foundation.dart';

/// What the server said when it refused this build: HTTP 426 Upgrade Required.
@immutable
class AppUpgradeRefusal {
  const AppUpgradeRefusal({
    required this.minimumBuild,
    required this.downloadUrl,
    required this.message,
  });

  final int minimumBuild;
  final String downloadUrl;
  final String message;
}

/// One-way channel from the Dio interceptor to the update gate.
///
/// The interceptor is built inside `dioProvider` without a `Ref`, so it cannot
/// write Riverpod state. It publishes here and the gate notifier, which does
/// have a Ref, listens and raises the barrier.
///
/// Latched on purpose: one 426 keeps the barrier up even if later requests fail
/// for unrelated reasons. Only an explicit re-check clears it, and that asks
/// the server again from scratch, which is the escape hatch for a floor raised
/// by mistake.
class AppUpgradeSignal {
  AppUpgradeSignal._();

  static final AppUpgradeSignal instance = AppUpgradeSignal._();

  final ValueNotifier<AppUpgradeRefusal?> refusal =
      ValueNotifier<AppUpgradeRefusal?>(null);

  void report(AppUpgradeRefusal value) => refusal.value = value;

  void clear() => refusal.value = null;
}

/// HTTP 426.
const kUpgradeRequiredStatus = 426;

/// Pulls the refusal details out of a 426 body. A proxy can replace the body
/// with HTML, so every field falls back to a harmless default.
AppUpgradeRefusal readUpgradeRefusal(Object? body) {
  final map = body is Map ? body : const <String, dynamic>{};
  final minimum = map['minimum_build'];
  return AppUpgradeRefusal(
    minimumBuild: minimum is int
        ? minimum
        : int.tryParse('${minimum ?? ''}'.trim()) ?? 0,
    downloadUrl: '${map['download_url'] ?? ''}'.trim(),
    message: '${map['message'] ?? ''}'.trim(),
  );
}
