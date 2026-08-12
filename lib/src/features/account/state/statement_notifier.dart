import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/action_dispatcher.dart';
import '../../auth/state/auth_notifier.dart';
import '../../duty/state/duty_notifier.dart';
import '../../pod/data/captured_file.dart';
import '../data/models/courier_statement.dart';
import '../data/statement_repository.dart';

/// C7 — the statement.
///
/// Read-only by construction: this notifier exposes no mutator for any figure, and
/// the only write in the feature ([declareDeposit]) does not touch the numbers — it
/// files a claim and then re-reads the server.
class StatementNotifier extends AsyncNotifier<CourierStatement> {
  StatementRepository get _repository => ref.read(statementRepositoryProvider);

  @override
  Future<CourierStatement> build() {
    // Rebind on sign-out — a shared handset must never show the previous rider's
    // balance.
    ref.watch(currentCourierPartyProvider);
    return _repository.getStatement();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() => _repository.getStatement());
  }

  /// Files a hand-over claim, then re-reads the statement from the server.
  ///
  /// The local figures are deliberately **not** adjusted optimistically. A courier
  /// who sees their balance drop the moment they declare would believe the money is
  /// accounted for; it is not, until a manager confirms and `jarz_pos` posts.
  Future<DispatchResult> declareDeposit({
    required double amount,
    required DepositMethod method,
    String? reference,
    String? notes,
    CapturedFile? photo,
  }) async {
    final duty = ref.read(dutyNotifierProvider).duty;

    final result = await _repository.declareDeposit(
      amount: amount,
      method: method,
      reference: reference,
      notes: notes,
      photo: photo,
      dutyName: duty?.name,
    );

    if (result.sent) {
      await refresh();
    }
    return result;
  }
}

final statementProvider =
    AsyncNotifierProvider<StatementNotifier, CourierStatement>(
  StatementNotifier.new,
);
