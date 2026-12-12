import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/action_dispatcher.dart';
import '../../auth/state/auth_notifier.dart';
import '../../tracking/data/foreground_location.dart';
import '../../tracking/data/models/location_ping.dart';
import '../../tracking/data/tracking_diagnostics.dart';
import '../data/models/action_gate.dart';
import '../data/models/run_route.dart';
import '../data/models/run_settings.dart';
import '../data/models/run_stop.dart';
import '../data/run_repository.dart';

/// C3 — today's stops.
///
/// `AsyncNotifier` with a manual provider (no `@riverpod`, no generated file).
class RunNotifier extends AsyncNotifier<List<RunStop>> {
  RunRepository get _repository => ref.read(runRepositoryProvider);

  @override
  Future<List<RunStop>> build() {
    // Rebuild on sign-out so a shared handset never carries the previous rider's
    // run into a new session.
    ref.watch(currentCourierPartyProvider);
    return _repository.getMyRun();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() => _repository.getMyRun());
  }

  RunStop? stopById(String invoiceId) {
    return state.valueOrNull
        ?.firstWhereOrNull((stop) => stop.invoiceId == invoiceId);
  }

  /// Replaces one stop in place, so a transition shows on the card the instant it
  /// is tapped rather than after a round trip. The next refresh reconciles with
  /// the server, which stays the source of truth.
  void _patch(RunStop updated) {
    final current = state.valueOrNull;
    if (current == null) return;
    final next = current
        .map((stop) => stop.invoiceId == updated.invoiceId ? updated : stop)
        .toList()
      ..sort(RunStop.compare);
    state = AsyncValue<List<RunStop>>.data(next);
  }

  /// "Arrived" — records the courier at the door.
  ///
  /// The GPS fix is captured here, not on the server, and it is best-effort: a
  /// courier in a covered souq must still be able to record arrival.
  Future<DispatchResult?> markArrived(String invoiceId) async {
    final stop = stopById(invoiceId);
    if (stop == null) return null;

    final fix = await ref.read(foregroundLocationServiceProvider).capture();
    final result = await _repository.markArrived(
      invoiceId: invoiceId,
      fix: fix,
      label: stop.label,
    );

    // A refused arrival did not happen: leave the card as it was so the courier
    // sees the explanation and the same button, not a stop that looks arrived.
    if (!result.refused) _patch(stop.withLocalArrival(DateTime.now()));
    return result;
  }

  /// "Start delivery" — the courier is setting off toward this customer.
  ///
  /// Two things happen locally beyond the queued write. The tapped stop's leg
  /// opens optimistically so the button flips with no signal, and **every other
  /// stop's leg is closed in the same patch** — mirroring what the server does,
  /// so the run sheet cannot show two stops sharing at once during the window
  /// before the next refresh.
  Future<DispatchResult?> startLeg(String invoiceId) async {
    final stop = stopById(invoiceId);
    if (stop == null) return null;

    final result = await _repository.startLeg(
      invoiceId: invoiceId,
      label: stop.label,
    );

    // Before the optimistic patch: the service isolate polls this, and a
    // courier who taps Start while already stuck in traffic should get the fast
    // cadence on the very next tick.
    await TrackingDiagnostics.writeLegOpen(true);

    final now = DateTime.now();
    final current = state.valueOrNull;
    if (current != null) {
      final next = current.map((s) {
        if (s.invoiceId == invoiceId) return s.withLocalLegStart(now);
        return s.isLegOpen ? s.withLocalLegEnd(now) : s;
      }).toList()
        ..sort(RunStop.compare);
      state = AsyncValue<List<RunStop>>.data(next);
    }
    return result;
  }

  /// "Stop sharing" — the courier is no longer driving to this stop.
  Future<DispatchResult?> endLeg(String invoiceId) async {
    final stop = stopById(invoiceId);
    if (stop == null) return null;

    final result = await _repository.endLeg(
      invoiceId: invoiceId,
      label: stop.label,
    );

    await TrackingDiagnostics.writeLegOpen(false);
    _patch(stop.withLocalLegEnd(DateTime.now()));
    return result;
  }

  /// "Failed" — with a reason from the server's seeded set.
  Future<DispatchResult?> markFailed({
    required String invoiceId,
    required String failureReason,
    String? notes,
  }) async {
    final stop = stopById(invoiceId);
    if (stop == null) return null;

    final fix = await ref.read(foregroundLocationServiceProvider).capture();
    final result = await _repository.markFailed(
      invoiceId: invoiceId,
      failureReason: failureReason,
      notes: notes,
      fix: fix,
      label: stop.label,
    );

    if (result.refused) return result;
    await TrackingDiagnostics.writeLegOpen(false);
    _patch(stop.withLocalFailure(failureReason));
    return result;
  }

  /// Called by the POD flow once the proof has been queued.
  Future<DispatchResult?> markDelivered({
    required String invoiceId,
    required String requestId,
    DeliveryFix? fix,
    double? collectedAmount,
    String? recipientName,
    String? deliveryCode,
    bool customerLocationDiffers = false,
  }) async {
    final stop = stopById(invoiceId);
    if (stop == null) return null;

    final result = await _repository.markDelivered(
      invoiceId: invoiceId,
      requestId: requestId,
      fix: fix,
      collectedAmount: collectedAmount,
      recipientName: recipientName,
      deliveryCode: deliveryCode,
      customerLocationDiffers: customerLocationDiffers,
      label: stop.label,
    );

    // Refused (wrong code, too far, stale tracking): nothing was delivered, so
    // neither the leg nor the card may claim it was.
    if (result.refused) return result;

    // The server closed this leg as part of the delivery; mirror it here so the
    // fast keep-alive cadence stops with the customer's map.
    await TrackingDiagnostics.writeLegOpen(false);
    _patch(stop.withLocalDelivery(DateTime.now()));
    return result;
  }
}

/// Pin-feedback / failed-photo settings, with safe defaults.
final runSettingsProvider = Provider<RunSettings>((ref) {
  ref.watch(runProvider);
  return ref.watch(runRepositoryProvider).lastSettings;
});

/// The route summary from the last run fetch, or null when there is none.
final runRouteProvider = Provider<RouteSummary?>((ref) {
  ref.watch(runProvider);
  return ref.watch(runRepositoryProvider).lastRoute;
});

/// The server's location-gate settings, as of the last run fetch.
///
/// Derived rather than stored: it recomputes whenever [runProvider] does, and the
/// repository is the one place that parsed the payload.
final actionGateProvider = Provider<ActionGate>((ref) {
  ref.watch(runProvider);
  return ref.watch(runRepositoryProvider).lastGate;
});

final runProvider =
    AsyncNotifierProvider<RunNotifier, List<RunStop>>(RunNotifier.new);

/// The seeded failure-reason set. Fetched once per session and cached to disk by
/// the repository, so it is available at a door with no signal.
final failureReasonsProvider = FutureProvider<List<FailureReason>>((ref) {
  return ref.watch(runRepositoryProvider).getFailureReasons();
});

/// Progress for the run-sheet header, computed from the same list the cards use so
/// the two can never disagree.
final runProgressProvider = Provider<({int done, int total, double toCollect})>((
  ref,
) {
  final stops = ref.watch(runProvider).valueOrNull ?? const <RunStop>[];
  final done = stops.where((s) => s.isDelivered).length;
  final toCollect = stops
      .where((s) => !s.isDelivered && !s.isPaid)
      .fold<double>(0, (sum, s) => sum + s.amountToCollect);
  return (done: done, total: stops.length, toCollect: toCollect);
});

/// One stop, read from the run list. A separate fetch would let the detail screen
/// and the card disagree about whether a stop is delivered.
final stopProvider = Provider.family<RunStop?, String>((ref, invoiceId) {
  final stops = ref.watch(runProvider).valueOrNull ?? const <RunStop>[];
  return stops.firstWhereOrNull((stop) => stop.invoiceId == invoiceId);
});
