import 'package:flutter/material.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/locale_notifier.dart';
import '../../../../core/ui/courier_theme.dart';
import '../../data/models/run_stop.dart';

/// One stop in the run sheet.
///
/// Designed to be readable at arm's length in sun: three lines of large text, a
/// colour-coded status bar down the leading edge, and the amount to collect as the
/// biggest thing on the card — that is the number a courier gets wrong.
///
/// No dense grid, no truncated table columns, no tap targets smaller than the
/// whole card.
class StopCard extends StatelessWidget {
  const StopCard({super.key, required this.stop, required this.onTap});

  final RunStop stop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final theme = Theme.of(context);

    final (Color statusColour, String statusLabel) = switch (stop) {
      final s when s.isDelivered => (
        CourierTheme.success,
        strings.stopAlreadyDelivered,
      ),
      final s when s.hasFailed => (CourierTheme.danger, strings.stopFailed),
      final s when s.hasArrived => (
        CourierTheme.info,
        strings.stopAlreadyArrived,
      ),
      _ => (CourierTheme.inkSoft, ''),
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        // IntrinsicHeight so the status stripe always matches the card, however
        // tall the content grows. A fixed height silently clipped the stripe once
        // a long Arabic address wrapped to a third line.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Status stripe. Colour alone is never the only signal — the label
              // below repeats it — but it is what makes the list scannable at speed.
              Container(width: 10, color: statusColour),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          if (stop.sequence > 0)
                            Container(
                              margin: const EdgeInsetsDirectional.only(end: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: CourierTheme.brand,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${stop.sequence}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              stop.customerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        // The WooCommerce order id is what the customer quotes on
                        // the phone; the invoice name means nothing to them.
                        stop.label,
                        style: theme.textTheme.bodySmall,
                        textDirection: TextDirection.ltr,
                      ),
                      if (stop.addressText != null) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          stop.addressText!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                      const SizedBox(height: 8),
                      // Wrap, not Row: an Arabic status label plus an attempt pill
                      // plus a four-figure amount does not fit across a 320 dp
                      // screen, and a RenderFlex overflow stripe on the card a
                      // courier reads all day is not acceptable. Let it flow to a
                      // second line instead.
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (stop.isPaid)
                            _Pill(
                              text: strings.stopPaid,
                              colour: CourierTheme.success,
                            )
                          else
                            Text(
                              formatMoney(strings, stop.amountToCollect),
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: CourierTheme.danger,
                              ),
                            ),
                          if (statusLabel.isNotEmpty)
                            _Pill(text: statusLabel, colour: statusColour),
                          if (stop.attemptNo > 1)
                            _Pill(
                              text: strings.stopAttempt(stop.attemptNo),
                              colour: CourierTheme.warning,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.chevron_right,
                  size: 32,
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

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.colour});

  final String text;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.14),
        border: Border.all(color: colour, width: 2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: colour,
        ),
      ),
    );
  }
}
