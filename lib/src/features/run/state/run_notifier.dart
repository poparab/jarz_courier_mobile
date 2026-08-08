import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/action_dispatcher.dart';
import '../../auth/state/auth_notifier.dart';
import '../../tracking/data/foreground_location.dart';
import '../../tracking/data/models/location_ping.dart';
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

    _patch(stop.withLocalArrival(DateTime.now()));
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
  }) async {
    final stop = stopById(invoiceId);
    if (stop == null) return null;

    final result = await _repository.markDelivered(
      invoiceId: invoiceId,
      requestId: requestId,
      fix: fix,
      collectedAmount: collectedAmount,
      recipientName: recipientName,
      label: stop.label,
    );

    _patch(stop.withLocalDelivery(DateTime.now()));
    return result;
  }
}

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
