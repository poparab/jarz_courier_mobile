import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/confirm_sheet.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../data/models/duty_session.dart';
import '../state/duty_notifier.dart';

/// C2 — end of shift, with the server's reconciliation figures.
///
/// Every number shown here comes from `get_duty_summary`. Nothing is totalled on
/// the handset: a client-side figure that disagrees with the ledger turns a
/// hand-over into an argument, and the courier's phone is never the source of
/// truth for money.
class DutyEndScreen extends ConsumerStatefulWidget {
  const DutyEndScreen({super.key});

  @override
  ConsumerState<DutyEndScreen> createState() => _DutyEndScreenState();
}

class _DutyEndScreenState extends ConsumerState<DutyEndScreen> {
  final _cashController = TextEditingController();
  final _notesController = TextEditingController();
  DutySummary? _summary;
  bool _loadingSummary = true;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  @override
  void dispose() {
    _cashController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadSummary() async {
    final summary = await ref.read(dutyNotifierProvider.notifier).summary();
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _loadingSummary = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final duty = ref.watch(dutyNotifierProvider);
    final summary = _summary;

    return Scaffold(
      appBar: AppBar(title: Text(strings.dutyEndTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            if (duty.duty != null)
              LabelledValue(
                label: strings.dutyBranchLabel,
                value: duty.duty!.branch,
              ),
            if (duty.duty?.startTime != null)
              Text(
                strings.dutyOpenSince(formatClock(strings, duty.duty!.startTime)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const Divider(height: 28),

            if (_loadingSummary)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: LoadingView(),
              )
            else if (summary == null)
              // No summary means no network. Ending a shift must still work — but
              // say plainly that the figures are missing rather than showing zeros
              // that look authoritative.
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: CourierTheme.warning.withValues(alpha: 0.12),
                  border: Border.all(color: CourierTheme.warning, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(strings.commonErrorNoConnection),
              )
            else
              _SummaryBlock(summary: summary),

            const SizedBox(height: 24),
            TextField(
              controller: _cashController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                labelText: strings.dutyClosingCashLabel,
                prefixIcon: const Icon(Icons.account_balance_wallet, size: 28),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: '${strings.stopNotes} (${strings.commonOptional})',
              ),
            ),
            const SizedBox(height: 32),
            BigActionButton(
              label: strings.dutyEndButton,
              icon: Icons.stop_circle_outlined,
              color: CourierTheme.danger,
              busy: duty.busy,
              onPressed: _end,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _end() async {
    final strings = context.s;
    final confirmed = await confirmAction(
      context,
      title: strings.dutyEndTitle,
      body: strings.dutyEndConfirm,
      confirmLabel: strings.dutyEndButton,
      destructive: true,
      icon: Icons.stop_circle_outlined,
    );
    if (!confirmed) return;

    await ref.read(dutyNotifierProvider.notifier).endDuty(
          closingCash: double.tryParse(_cashController.text.trim()),
          notes: _notesController.text.trim(),
        );

    if (!mounted) return;
    context.go(AppRoutes.dutyStart);
  }
}

class _SummaryBlock extends StatelessWidget {
  const _SummaryBlock({required this.summary});

  final DutySummary summary;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        LabelledValue(
          label: strings.runTitle,
          value: strings.runProgress(summary.stopsDelivered, summary.stopsTotal),
        ),
        if (summary.stopsFailed > 0)
          LabelledValue(
            label: strings.stopFailed,
            value: '${summary.stopsFailed}',
            valueColor: CourierTheme.danger,
          ),
        LabelledValue(
          label: strings.cashOpeningFloat,
          value: formatMoney(strings, summary.openingFloat),
        ),
        LabelledValue(
          label: strings.cashExpectedTotal,
          value: formatMoney(strings, summary.expectedCash),
          emphasise: true,
        ),
        LabelledValue(
          label: strings.cashDeclareDeposit,
          value: formatMoney(strings, summary.declaredCash),
        ),
      ],
    );
  }
}
