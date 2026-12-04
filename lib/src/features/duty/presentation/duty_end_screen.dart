import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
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
      appBar: brandAppBar(title: Text(strings.dutyEndTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
          children: <Widget>[
            if (duty.duty != null)
              SectionCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    LabelledValue(
                      label: strings.dutyBranchLabel,
                      value: duty.duty!.branch,
                      icon: Icons.storefront,
                    ),
                    if (duty.duty?.startTime != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: StatusPill(
                          text: strings.dutyOpenSince(
                            formatClock(strings, duty.duty!.startTime),
                          ),
                          colour: CourierTheme.success,
                          icon: Icons.schedule,
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),

            if (_loadingSummary)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: LoadingView(),
              )
            else if (summary == null)
              // No summary means no network. Ending a shift must still work — but
              // say plainly that the figures are missing rather than showing zeros
              // that look authoritative.
              InfoBanner(
                tone: CourierTheme.warning,
                icon: Icons.wifi_off,
                text: strings.commonErrorNoConnection,
              )
            else
              _SummaryBlock(summary: summary),

            const SizedBox(height: 14),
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // The figure the hand-over is about, as the hero.
        GradientPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                strings.cashExpectedTotal,
                style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 17),
              ),
              const SizedBox(height: 4),
              Text(
                formatMoney(strings, summary.expectedCash),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 38,
                  fontWeight: FontWeight.w800,
                ),
              ),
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
                label: strings.runTitle,
                value: strings.runProgress(
                  summary.stopsDelivered,
                  summary.stopsTotal,
                ),
                icon: Icons.local_shipping_outlined,
              ),
              if (summary.stopsFailed > 0)
                LabelledValue(
                  label: strings.stopFailed,
                  value: '${summary.stopsFailed}',
                  valueColor: CourierTheme.danger,
                  icon: Icons.report_problem_outlined,
                ),
              LabelledValue(
                label: strings.cashOpeningFloat,
                value: formatMoney(strings, summary.openingFloat),
                icon: Icons.account_balance_wallet_outlined,
              ),
              LabelledValue(
                label: strings.cashDeclareDeposit,
                value: formatMoney(strings, summary.declaredCash),
                icon: Icons.upload_file,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
