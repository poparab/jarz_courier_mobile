import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../data/models/courier_statement.dart';
import '../state/statement_notifier.dart';

/// C7 — My Account.
///
/// **Read-only, and it says so.** Every number is the server's; there is no
/// arithmetic on this screen and no editable field. The note at the bottom tells
/// the courier what to do if a figure looks wrong — talk to a manager — because the
/// alternative is a courier deciding for themselves that the app is stealing from
/// them.
class MyAccountScreen extends ConsumerWidget {
  const MyAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final statementAsync = ref.watch(statementProvider);

    return Scaffold(
      appBar: brandAppBar(title: Text(strings.accountTitle)),
      body: Column(
        children: <Widget>[
          const SyncStatusBar(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(statementProvider.notifier).refresh(),
              child: statementAsync.when(
                loading: () => const LoadingView(),
                error: (_, _) => ListView(
                  children: <Widget>[
                    SizedBox(
                      height: 440,
                      child: ErrorRetryView(
                        onRetry: () =>
                            ref.read(statementProvider.notifier).refresh(),
                      ),
                    ),
                  ],
                ),
                data: (statement) => _StatementBody(statement: statement),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatementBody extends StatelessWidget {
  const _StatementBody({required this.statement});

  final CourierStatement statement;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
      children: <Widget>[
        // The headline figure, and the only one that gets full-screen treatment:
        // it is what a courier is actually asking when they open this screen.
        GradientPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                strings.accountUnsettled,
                style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 17),
              ),
              const SizedBox(height: 4),
              Text(
                formatMoney(strings, statement.unsettledBalance),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (statement.asOf != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  formatAgo(strings, statement.asOf),
                  style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 15),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LabelledValue(
                label: strings.accountCollectedToday,
                value: formatMoney(strings, statement.collectedToday),
                icon: Icons.payments_outlined,
              ),
              LabelledValue(
                label: strings.accountFeesEarned,
                value: formatMoney(strings, statement.feesEarned),
                valueColor: CourierTheme.success,
                icon: Icons.trending_up,
              ),
              if (statement.deductions != 0)
                LabelledValue(
                  label: strings.accountDeductions,
                  value: formatMoney(strings, statement.deductions),
                  valueColor: CourierTheme.danger,
                  icon: Icons.trending_down,
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: strings.cashDeclareDeposit,
          icon: Icons.upload_file,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (statement.deposits.isEmpty)
                Text(
                  strings.cashNoDeposits,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final deposit in statement.deposits)
                  _DepositRow(deposit: deposit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: strings.accountSettlementHistory,
          icon: Icons.history,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (statement.settlements.isEmpty)
                Text(
                  strings.accountNoHistory,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final entry in statement.settlements)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(formatMoney(strings, entry.amount)),
                    subtitle: Text(
                      <String>[
                        if (entry.postedOn != null)
                          formatClock(strings, entry.postedOn),
                        if (entry.description != null) entry.description!,
                        if (entry.journalEntry != null) entry.journalEntry!,
                      ].join(' · '),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: CourierTheme.surfaceMuted,
            borderRadius: BorderRadius.circular(CourierTheme.radius),
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.info_outline, size: 26, color: CourierTheme.inkSoft),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  strings.accountReadOnlyNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _DepositRow extends StatelessWidget {
  const _DepositRow({required this.deposit});

  final DepositDeclaration deposit;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;

    final (Color colour, String label) = switch (deposit.status) {
      'Confirmed' => (CourierTheme.success, strings.cashStatusConfirmed),
      'Rejected' => (CourierTheme.danger, strings.cashStatusRejected),
      _ => (CourierTheme.warning, strings.cashStatusPending),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          IconBadge(
            icon: deposit.method == DepositMethod.instapay.wireName
                ? Icons.smartphone
                : Icons.payments,
            colour: colour,
            size: 44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  formatMoney(strings, deposit.amount),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  <String>[
                    label,
                    if (deposit.declaredOn != null)
                      formatClock(strings, deposit.declaredOn),
                    if (deposit.reference != null) deposit.reference!,
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (deposit.rejectionReason != null &&
                    deposit.rejectionReason!.trim().isNotEmpty)
                  Text(
                    deposit.rejectionReason!,
                    style: const TextStyle(
                      fontSize: 16,
                      color: CourierTheme.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
