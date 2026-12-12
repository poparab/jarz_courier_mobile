import 'package:flutter/material.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/locale_notifier.dart';
import '../../../../core/ui/brand_widgets.dart';
import '../../../../core/ui/courier_theme.dart';
import '../../data/models/run_stop.dart';
import 'stop_eta_line.dart';

/// One stop in the run sheet.
///
/// Designed to be readable at arm's length in sun: a numbered badge, the
/// customer in large type, the address, and the amount to collect as the
/// boldest thing on the card — that is the number a courier gets wrong. A
/// colour-coded stripe down the leading edge repeats the status for scanning.
///
/// [isNext] singles out the stop the courier should do now with a berry edge.
///
/// No dense grid, no truncated table columns, no tap targets smaller than the
/// whole card.
class StopCard extends StatelessWidget {
  const StopCard({
    super.key,
    required this.stop,
    required this.onTap,
    this.isNext = false,
  });

  final RunStop stop;
  final VoidCallback onTap;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final theme = Theme.of(context);

    final (Color statusColour, String statusLabel, IconData? statusIcon) =
        switch (stop) {
      final s when s.isDelivered => (
        CourierTheme.success,
        strings.stopAlreadyDelivered,
        Icons.check_circle,
      ),
      final s when s.hasFailed => (
        CourierTheme.danger,
        strings.stopFailed,
        Icons.report_problem,
      ),
      final s when s.hasArrived => (
        CourierTheme.info,
        strings.stopAlreadyArrived,
        Icons.location_on,
      ),
      _ => (isNext ? CourierBrand.berry : CourierBrand.line, '', null),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SectionCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        accent: isNext ? CourierBrand.berry : null,
        color: stop.isDelivered ? CourierTheme.surfaceMuted : CourierTheme.surface,
        // IntrinsicHeight so the status stripe always matches the card, however
        // tall the content grows. A fixed height silently clipped the stripe once
        // a long Arabic address wrapped to a third line.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Status stripe. Colour alone is never the only signal — the pill
              // below repeats it — but it is what makes the list scannable.
              Container(width: 7, color: statusColour),
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 14, 4, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          _SequenceBadge(stop: stop, isNext: isNext),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  stop.customerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: <Widget>[
                                    const Icon(
                                      Icons.receipt_long_outlined,
                                      size: 16,
                                      color: CourierTheme.inkSoft,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        // The WooCommerce order id is what the
                                        // customer quotes on the phone; the
                                        // invoice name means nothing to them.
                                        stop.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                        textDirection: TextDirection.ltr,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (stop.addressText != null) ...<Widget>[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(
                                Icons.place_outlined,
                                size: 20,
                                color: CourierTheme.brand,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                stop.addressText!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (stop.eta != null && !stop.isDelivered) ...<Widget>[
                        const SizedBox(height: 8),
                        StopEtaLine(stop: stop),
                      ],
                      const SizedBox(height: 12),
                      // Wrap, not Row: an Arabic status label plus an attempt
                      // pill plus a four-figure amount does not fit across a
                      // 320 dp screen, and a RenderFlex overflow stripe on the
                      // card a courier reads all day is not acceptable. Let it
                      // flow to a second line instead.
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (stop.isPaid)
                            StatusPill(
                              text: strings.stopPaid,
                              colour: CourierTheme.success,
                              icon: Icons.verified,
                            )
                          else
                            _AmountChip(
                              amount: formatMoney(strings, stop.amountToCollect),
                            ),
                          if (statusLabel.isNotEmpty)
                            StatusPill(
                              text: statusLabel,
                              colour: statusColour,
                              icon: statusIcon,
                            ),
                          if (stop.attemptNo > 1)
                            StatusPill(
                              text: strings.stopAttempt(stop.attemptNo),
                              colour: CourierTheme.warning,
                              icon: Icons.replay,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.chevron_right,
                  size: 30,
                  color: CourierTheme.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The stop number in a disc — plum to do, berry when it is next, green with a
/// tick once delivered, red when the last attempt failed.
class _SequenceBadge extends StatelessWidget {
  const _SequenceBadge({required this.stop, required this.isNext});

  final RunStop stop;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final Color fill = stop.isDelivered
        ? CourierTheme.success
        : stop.hasFailed
            ? CourierTheme.danger
            : isNext
                ? CourierBrand.berryDeep
                : CourierTheme.brand;

    final Widget glyph = stop.isDelivered
        ? const Icon(Icons.check, color: Colors.white, size: 26)
        : (stop.routePosition ?? stop.sequence) > 0
            ? Text(
                '${stop.routePosition ?? stop.sequence}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              )
            : const Icon(Icons.local_shipping, color: Colors.white, size: 22);

    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      child: glyph,
    );
  }
}

/// The amount to collect: the boldest thing on the card.
class _AmountChip extends StatelessWidget {
  const _AmountChip({required this.amount});

  final String amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: CourierTheme.danger.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.payments_outlined, size: 22, color: CourierTheme.danger),
          const SizedBox(width: 6),
          Text(
            amount,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: CourierTheme.danger,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
          ),
        ],
      ),
    );
  }
}
