import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/confirm_sheet.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../../pod/data/pod_repository.dart';
import '../../tracking/data/foreground_location.dart';
import '../data/contact_launcher.dart';
import '../data/models/run_stop.dart';
import '../state/run_notifier.dart';
import 'action_refusal.dart';
import 'widgets/failure_reason_sheet.dart';
import 'widgets/stop_eta_line.dart';
import 'widgets/stop_map.dart';

/// C4 — one stop, and the three things a courier can do with it.
///
/// Layout order is the order of the job: who and where, then how to reach them,
/// then what to collect, then the actions. The actions are pinned to the bottom
/// because that is where a thumb rests.
class StopDetailScreen extends ConsumerStatefulWidget {
  const StopDetailScreen({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  ConsumerState<StopDetailScreen> createState() => _StopDetailScreenState();
}

class _StopDetailScreenState extends ConsumerState<StopDetailScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final stop = ref.watch(stopProvider(widget.invoiceId));

    if (stop == null) {
      return Scaffold(
        appBar: brandAppBar(title: Text(strings.stopTitle)),
        body: EmptyView(title: strings.runEmpty, hint: strings.runEmptyHint),
      );
    }

    return Scaffold(
      appBar: brandAppBar(
        title: Text(stop.label, textDirection: TextDirection.ltr),
      ),
      body: Column(
        children: <Widget>[
          const SyncStatusBar(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: <Widget>[
                // Who, and how to reach them.
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        stop.customerName,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      if (stop.hasFailed) ...<Widget>[
                        const SizedBox(height: 10),
                        _Banner(
                          colour: CourierTheme.warning,
                          icon: Icons.replay,
                          text: strings.stopAttempt(stop.attemptNo),
                        ),
                      ],
                      if (stop.isDelivered) ...<Widget>[
                        const SizedBox(height: 10),
                        _Banner(
                          colour: CourierTheme.success,
                          icon: Icons.check_circle,
                          text: strings.stopAlreadyDelivered,
                        ),
                      ] else if (stop.hasArrived) ...<Widget>[
                        const SizedBox(height: 10),
                        _Banner(
                          colour: CourierTheme.info,
                          icon: Icons.location_on,
                          text: strings.stopAlreadyArrived,
                        ),
                      ],
                      const SizedBox(height: 14),
                      _ContactRow(stop: stop),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Where.
                if (stop.hasPin)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(CourierTheme.radius),
                      boxShadow: CourierTheme.softShadow(),
                    ),
                    child: StopMap(
                      latitude: stop.latitude!,
                      longitude: stop.longitude!,
                    ),
                  )
                else
                  _Banner(
                    colour: CourierTheme.warning,
                    icon: Icons.location_off,
                    text: strings.stopNoPin,
                  ),
                if (stop.addressText != null ||
                    stop.eta != null ||
                    (stop.landmark != null && stop.landmark!.isNotEmpty)) ...<Widget>[
                  const SizedBox(height: 12),
                  SectionCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (stop.addressText != null)
                          LabelledValue(
                            label: strings.stopAddress,
                            value: stop.addressText!,
                            icon: Icons.place_outlined,
                          ),
                        if (stop.landmark != null && stop.landmark!.isNotEmpty)
                          LabelledValue(
                            label: strings.stopLandmark,
                            value: stop.landmark!,
                            icon: Icons.storefront_outlined,
                          ),
                        if (stop.eta != null && !stop.isDelivered)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: StopEtaLine(stop: stop),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // What to collect — the figure a courier must not get wrong.
                _AmountPanel(
                  label: strings.stopAmountToCollect,
                  value: stop.isPaid
                      ? strings.stopPaid
                      : formatMoney(strings, stop.amountToCollect),
                  colour:
                      stop.isPaid ? CourierTheme.success : CourierTheme.danger,
                  icon: stop.isPaid ? Icons.verified : Icons.payments_outlined,
                ),
                if (stop.items.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  SectionCard(
                    title: strings.stopItems,
                    icon: Icons.shopping_bag_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (final item in stop.items)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: <Widget>[
                                Container(
                                  constraints:
                                      const BoxConstraints(minWidth: 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: CourierBrand.blush,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${item.qty.toStringAsFixed(item.qty % 1 == 0 ? 0 : 2)}×',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: CourierBrand.berryDeep,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.description,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (stop.notes != null && stop.notes!.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  InfoBanner(
                    tone: CourierBrand.gold,
                    icon: Icons.sticky_note_2_outlined,
                    title: strings.stopNotes,
                    text: stop.notes!.trim(),
                  ),
                ],
              ],
            ),
          ),
          _ActionBar(
            stop: stop,
            busy: _busy,
            onStartLeg: () => _startLeg(stop),
            onStopSharing: () => _stopSharing(stop),
            onArrived: () => _markArrived(stop),
            onDelivered: () =>
                context.push(AppRoutes.podCapture(stop.invoiceId)),
            onFailed: () => _markFailed(stop),
          ),
        ],
      ),
    );
  }

  Future<void> _startLeg(RunStop stop) async {
    final strings = context.s;
    // Confirmed rather than instant: it turns on a live map for a member of the
    // public, so a mis-tap in a pocket should not start broadcasting.
    final confirmed = await confirmAction(
      context,
      title: strings.stopConfirmStartTitle,
      body: strings.stopConfirmStartBody,
      confirmLabel: strings.stopStartDelivery,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(runProvider.notifier).startLeg(stop.invoiceId);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopSharing(RunStop stop) async {
    setState(() => _busy = true);
    try {
      await ref.read(runProvider.notifier).endLeg(stop.invoiceId);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markArrived(RunStop stop) async {
    final strings = context.s;
    final confirmed = await confirmAction(
      context,
      title: strings.stopConfirmArrivedTitle,
      body: strings.stopConfirmArrivedBody,
      confirmLabel: strings.stopArrived,
      icon: Icons.location_on,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final result = await runWithGateHandling(
      context,
      () => ref.read(runProvider.notifier).markArrived(stop.invoiceId),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    _reportOutcome(result);
  }

  Future<void> _markFailed(RunStop stop) async {
    final strings = context.s;
    final requirePhoto = ref.read(runSettingsProvider).requireFailedPhoto;
    final selection = await showFailureReasonSheet(
      context,
      requirePhoto: requirePhoto,
    );
    if (selection == null || !mounted) return;

    final confirmed = await confirmAction(
      context,
      title: strings.stopConfirmFailedTitle,
      confirmLabel: strings.failureSubmit,
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);

    // The photo is queued BEFORE mark_failed: the queue is FIFO by creation time
    // and the dispatcher attempts each send immediately, so when there is signal
    // the proof has landed by the time the server checks for it. Done once,
    // outside the gate-retry loop, so a refused-then-retried failure never
    // uploads the photo twice.
    final photo = selection.photo;
    if (photo != null) {
      final fix = await ref.read(foregroundLocationServiceProvider).capture();
      await ref.read(podRepositoryProvider).uploadProof(
            invoiceId: stop.invoiceId,
            requestId: ref.read(actionDispatcherProvider).newRequestId(),
            proofType: ProofType.failedAttempt,
            capturedAt: DateTime.now(),
            file: photo,
            notes: selection.notes?.isNotEmpty == true
                ? '${selection.reasonName}: ${selection.notes}'
                : selection.reasonName,
            fix: fix,
            label: stop.label,
          );
      if (!mounted) return;
    }

    final result = await runWithGateHandling(
      context,
      () => ref.read(runProvider.notifier).markFailed(
            invoiceId: stop.invoiceId,
            failureReason: selection.reasonName,
            notes: selection.notes,
          ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    // Still refused: the courier closed the explanation. The failure was not
    // recorded, so stay on the stop rather than walking away from it.
    if (result != null && result.refused) {
      if (result.failure?.excType == ApiFailure.failedPhotoRequired) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.failedPhotoRefused),
            backgroundColor: CourierTheme.danger,
          ),
        );
      }
      return;
    }
    _reportOutcome(result);
    if (mounted) context.pop();
  }

  /// Tells the courier whether it went to the server or into the queue. Both are
  /// success; conflating them is how offline-first turns into "did that save?".
  void _reportOutcome(DispatchResult? result) {
    if (result == null || result.refused || !mounted) return;
    final strings = context.s;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.sent ? strings.commonSent : strings.commonSavedWillSend,
        ),
        backgroundColor:
            result.sent ? CourierTheme.success : CourierTheme.info,
      ),
    );
  }
}

/// Call / WhatsApp / Navigate — the three things a courier does before knocking.
class _ContactRow extends ConsumerWidget {
  const _ContactRow({required this.stop});

  final RunStop stop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final launcher = ref.read(contactLauncherProvider);
    final hasPhone = ContactLauncher.toInternational(stop.phone) != null;

    return Row(
      children: <Widget>[
        SquareAction(
          icon: Icons.phone,
          label: strings.stopCall,
          enabled: hasPhone,
          color: CourierTheme.info,
          onTap: () async {
            final ok = await launcher.call(stop.phone);
            if (!ok && context.mounted) {
              _toast(context, strings.stopNoDialer);
            }
          },
        ),
        const SizedBox(width: 10),
        SquareAction(
          icon: Icons.chat,
          label: strings.stopWhatsapp,
          enabled: hasPhone,
          color: CourierTheme.success,
          onTap: () async {
            final ok = await launcher.whatsapp(stop.phone);
            if (!ok && context.mounted) {
              _toast(context, strings.stopNoWhatsapp);
            }
          },
        ),
        const SizedBox(width: 10),
        SquareAction(
          icon: Icons.navigation,
          label: strings.stopNavigate,
          enabled: stop.hasPin,
          color: CourierTheme.brand,
          onTap: () async {
            final ok = await launcher.navigateTo(
              latitude: stop.latitude!,
              longitude: stop.longitude!,
              label: stop.customerName,
            );
            if (!ok && context.mounted) {
              _toast(context, strings.stopNoMapsApp);
            }
          },
        ),
      ],
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

/// The transitions, pinned to the bottom of the screen.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.stop,
    required this.busy,
    required this.onStartLeg,
    required this.onStopSharing,
    required this.onArrived,
    required this.onDelivered,
    required this.onFailed,
  });

  final RunStop stop;
  final bool busy;

  /// "Start delivery". Distinct from Arrived, which is the END of the drive —
  /// this is the moment it begins, and it is the only thing that opens the
  /// customer's live map.
  final VoidCallback onStartLeg;
  final VoidCallback onStopSharing;
  final VoidCallback onArrived;
  final VoidCallback onDelivered;
  final VoidCallback onFailed;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;

    if (stop.isDelivered) {
      // Nothing left to do. Showing disabled buttons would invite tapping.
      return const SizedBox.shrink();
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: CourierTheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: CourierBrand.plum.withValues(alpha: 0.14),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            children: <Widget>[
              // The leg comes first because it happens first: the courier taps
              // it when they set off, and Arrived when they get there. While
              // both are still to do they share one row, which keeps the stop's
              // details visible above the bar on a small screen.
              if (!stop.isLegOpen && !stop.hasArrived)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: BigActionButton(
                        label: strings.stopStartDelivery,
                        icon: Icons.navigation_outlined,
                        color: CourierTheme.info,
                        busy: busy,
                        onPressed: onStartLeg,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BigActionButton(
                        label: strings.stopArrived,
                        icon: Icons.location_on,
                        color: CourierTheme.info,
                        busy: busy,
                        onPressed: onArrived,
                      ),
                    ),
                  ],
                )
              else ...<Widget>[
                if (!stop.isLegOpen)
                  BigActionButton(
                    label: strings.stopStartDelivery,
                    icon: Icons.navigation_outlined,
                    color: CourierTheme.info,
                    busy: busy,
                    onPressed: onStartLeg,
                  )
                else
                  _SharingBanner(busy: busy, onStopSharing: onStopSharing),
                if (!stop.hasArrived) ...<Widget>[
                  const SizedBox(height: 10),
                  BigActionButton(
                    label: strings.stopArrived,
                    icon: Icons.location_on,
                    color: CourierTheme.info,
                    busy: busy,
                    onPressed: onArrived,
                  ),
                ],
              ],
              const SizedBox(height: 10),
              BigActionButton(
                label: strings.stopDelivered,
                icon: Icons.check_circle_outline,
                color: CourierTheme.success,
                busy: busy,
                onPressed: onDelivered,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: busy ? null : onFailed,
                icon: const Icon(Icons.report_problem_outlined, size: 26),
                label: Text(strings.stopFailed),
                style: OutlinedButton.styleFrom(
                  foregroundColor: CourierTheme.danger,
                  backgroundColor: CourierTheme.danger.withValues(alpha: 0.05),
                  side: const BorderSide(color: CourierTheme.danger, width: 2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.colour,
    required this.icon,
    required this.text,
  });

  final Color colour;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return InfoBanner(tone: colour, icon: icon, text: text);
  }
}

/// The amount to collect (or "Paid"), as a tinted panel with the figure large.
class _AmountPanel extends StatelessWidget {
  const _AmountPanel({
    required this.label,
    required this.value,
    required this.colour,
    required this.icon,
  });

  final String label;
  final String value;
  final Color colour;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(CourierTheme.radius),
        border: Border.all(color: colour.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Row(
        children: <Widget>[
          IconBadge(icon: icon, colour: colour, size: 52, filled: true),
          const SizedBox(width: 14),
          Expanded(
            child: LabelledValue(
              label: label,
              value: value,
              emphasise: true,
              valueColor: colour,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown in place of "Start delivery" while this stop's leg is open.
///
/// A courier is broadcasting their position to a customer, so it says so
/// plainly rather than leaving the only evidence to be an absent button. The
/// way out is deliberately understated — delivering is the normal end of a leg,
/// and this is for the courier who set off and changed their mind.
class _SharingBanner extends StatelessWidget {
  const _SharingBanner({required this.busy, required this.onStopSharing});

  final bool busy;
  final VoidCallback onStopSharing;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: CourierTheme.info.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(CourierTheme.radius),
        border: Border.all(
          color: CourierTheme.info.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: Row(
        children: <Widget>[
          const IconBadge(
            icon: Icons.podcasts,
            colour: CourierTheme.info,
            size: 40,
            filled: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              strings.stopSharingLive,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: CourierTheme.info,
              ),
            ),
          ),
          TextButton(
            onPressed: busy ? null : onStopSharing,
            child: Text(strings.stopStopSharing),
          ),
        ],
      ),
    );
  }
}
