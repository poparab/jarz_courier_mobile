import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../auth/state/auth_notifier.dart';
import '../../tracking/service/duty_tracking_service.dart';
import '../../tracking/state/tracking_notifier.dart';
import '../data/duty_repository.dart';
import '../data/models/duty_session.dart';

@immutable
class DutyState {
  const DutyState({
    this.duty,
    this.loading = true,
    this.busy = false,
    this.lastOutcome,
  });

  final DutySession? duty;
  final bool loading;
  final bool busy;

  /// `sent` vs `queued` for the last start/end, so the UI can say which happened
  /// rather than pretending everything is instant.
  final DispatchOutcome? lastOutcome;

  bool get isOpen => duty?.isOpen ?? false;

  DutyState copyWith({
    DutySession? duty,
    bool clearDuty = false,
    bool? loading,
    bool? busy,
    DispatchOutcome? lastOutcome,
  }) {
    return DutyState(
      duty: clearDuty ? null : (duty ?? this.duty),
      loading: loading ?? this.loading,
      busy: busy ?? this.busy,
      lastOutcome: lastOutcome ?? this.lastOutcome,
    );
  }
}

/// C2 — duty lifecycle, and the one place tracking is started and stopped.
///
/// Binding them here rather than in the UI is what makes the consent promise
/// enforceable: there is no code path that starts tracking without an open duty,
/// and none that closes a duty without stopping tracking.
class DutyNotifier extends StateNotifier<DutyState> {
  DutyNotifier({
    required DutyRepository repository,
    required DutyTrackingService tracking,
    required AppStrings notificationStrings,
    required void Function(bool dutyOpen) onDutyOpenChanged,
  })  : _repository = repository,
        _tracking = tracking,
        _strings = notificationStrings,
        _onDutyOpenChanged = onDutyOpenChanged,
        super(const DutyState()) {
    refresh();
  }

  final DutyRepository _repository;
  final DutyTrackingService _tracking;
  final AppStrings _strings;
  final void Function(bool dutyOpen) _onDutyOpenChanged;

  Future<void> refresh() async {
    state = state.copyWith(loading: true);
    final duty = await _repository.activeDuty();
    state = DutyState(duty: duty, loading: false);
    _onDutyOpenChanged(duty?.isOpen ?? false);

    // Self-heal: a shift that is open but whose service died (OEM app killer,
    // low-memory kill without a sticky restart) is the exact failure C10 exists to
    // catch. Restarting it here means the courier does not have to know.
    if (duty != null && duty.isOpen && !await _tracking.isRunning) {
      await _startTracking(duty.name);
    }
  }

  /// Starts a shift. Returns false when the tracking gate refuses.
  ///
  /// The gate is checked **before** the write, not after: creating a
  /// `Courier Duty` and then failing to track is the worst of both worlds — the
  /// shift looks live in Desk while dispatch is blind.
  Future<bool> startDuty({
    required String branch,
    String? vehicle,
    String? vehiclePlate,
    double openingFloat = 0,
    required Future<bool> Function() trackingGate,
  }) async {
    if (!await trackingGate()) return false;

    state = state.copyWith(busy: true);
    final result = await _repository.startDuty(
      branch: branch,
      vehicle: vehicle,
      vehiclePlate: vehiclePlate,
      openingFloat: openingFloat,
    );

    // Read back what the server created. When the start was queued rather than
    // sent there is no server record yet, so fall back to a local optimistic
    // session — the courier is on the road either way and the run sheet must load.
    final duty = await _repository.activeDuty() ??
        DutySession(
          name: result.action.requestId,
          status: 'Open',
          branch: branch,
          startTime: DateTime.now(),
          vehicle: vehicle,
          vehiclePlate: vehiclePlate,
          openingFloat: openingFloat,
        );

    await _startTracking(duty.name);

    state = DutyState(duty: duty, loading: false, lastOutcome: result.outcome);
    _onDutyOpenChanged(true);
    return true;
  }

  Future<void> endDuty({double? closingCash, String? notes}) async {
    final duty = state.duty;
    if (duty == null) return;

    state = state.copyWith(busy: true);

    // Stop tracking FIRST, and unconditionally. If the network write fails the
    // courier is still off shift and must not still be transmitting — the consent
    // notice says tracking stops when duty ends, full stop.
    await _tracking.stop();
    _onDutyOpenChanged(false);

    final result = await _repository.endDuty(
      dutyName: duty.name,
      closingCash: closingCash,
      notes: notes,
    );

    state = DutyState(
      duty: null,
      loading: false,
      lastOutcome: result.outcome,
    );
  }

  Future<DutySummary?> summary() {
    final duty = state.duty;
    if (duty == null) return Future<DutySummary?>.value();
    return _repository.summary(duty.name);
  }

  Future<void> _startTracking(String dutyName) async {
    await _tracking.start(
      dutyName: dutyName,
      notificationTitle: _strings.trackingNotificationTitle,
      notificationBody: _strings.trackingNotificationBody,
    );
  }
}

final dutyNotifierProvider =
    StateNotifierProvider<DutyNotifier, DutyState>((ref) {
  // Recreate on sign-in/out so a shared handset never shows the previous rider's
  // shift.
  ref.watch(currentCourierPartyProvider);

  return DutyNotifier(
    repository: ref.watch(dutyRepositoryProvider),
    tracking: ref.watch(dutyTrackingServiceProvider),
    // The foreground-service notification is rendered by Android, not Flutter, so
    // its text cannot come from a BuildContext — it is resolved from the stored
    // locale preference here instead.
    notificationStrings:
        AppStrings.forLocale(ref.watch(localeNotifierProvider)),
    onDutyOpenChanged: (open) {
      ref.read(dutyOpenForHealthProvider.notifier).state = open;
    },
  );
});
