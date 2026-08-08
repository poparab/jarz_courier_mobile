import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../../account/state/statement_notifier.dart';
import '../../duty/state/duty_notifier.dart';
import '../../run/state/run_notifier.dart';

/// C6 — cash.
///
/// Three facts and one button.
///
/// The **expected** total comes from the server's statement; the **still to
/// collect** total is derived from the run sheet, which is the one derivation this
/// app allows itself — it is a forward-looking sum of what is still on the bike,
/// not an accounting figure, and it is labelled as such. Anything the ledger owns
/// (collected, expected cash, unsettled) is displayed verbatim.
class CashScreen extends ConsumerWidget {
  const CashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final statementAsync = ref.watch(statementProvider);
    final progress = ref.watch(runProgressProvider);
    final duty = ref.watch(dutyNotifierProvider).duty;

    return Scaffold(
      appBar: AppBar(title: Text(strings.cashTitle)),
      body: Column(
        children: <Widget>[
          const SyncStatusBar(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(statementProvider.notifier).refresh(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  statementAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: LoadingView(),
                    ),
                    error: (_, _) => ErrorRetryView(
                      onRetry: () =>
                          ref.read(statementProvider.notifier).refresh(),
                    ),
                    data: (statement) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _BigNumber(
                          label: strings.cashExpectedTotal,
                          value: formatMoney(strings, statement.expectedCash),
                          colour: CourierTheme.brand,
                        ),
                        const SizedBox(height: 12),
                        LabelledValue(
                          label: strings.cashCollectedToday,
                          value:
                              formatMoney(strings, statement.collectedToday),
                        ),
                        if (duty != null)
                          LabelledValue(
                            label: strings.cashOpeningFloat,
                            value: formatMoney(strings, duty.openingFloat),
                          ),
                        LabelledValue(
                          // Explicitly the *remaining* run total, not a ledger
                          // figure.
                          label: strings.runToCollect,
                          value: formatMoney(strings, progress.toCollect),
                          valueColor: CourierTheme.danger,
                        ),
                        if (statement.pendingDeposits.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color:
                                  CourierTheme.warning.withValues(alpha: 0.12),
                              border: Border.all(
                                color: CourierTheme.warning,
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              strings.cashDeclaredPending,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: CourierTheme.warning,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  BigActionButton(
                    label: strings.cashDeclareDeposit,
                    icon: Icons.upload_file,
                    onPressed: () => context.push(AppRoutes.declareDeposit),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => context.push(AppRoutes.account),
                    icon: const Icon(Icons.receipt_long, size: 26),
                    label: Text(strings.accountTitle),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BigNumber extends StatelessWidget {
  const _BigNumber({
    required this.label,
    required this.value,
    required this.colour,
  });

  final String label;
  final String value;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colour,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 17),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 40,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
