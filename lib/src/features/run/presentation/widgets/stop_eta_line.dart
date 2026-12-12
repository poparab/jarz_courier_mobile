import 'package:flutter/material.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/locale_notifier.dart';
import '../../../../core/ui/courier_theme.dart';
import '../../data/models/run_stop.dart';

/// "يوصل حوالي 7:18 م · بعد 13 د", with a red "متأخر 10 د" beside it when the
/// arrival runs past the order's delivery slot.
///
/// Renders nothing when the server sent no ETA (older server, no live fix) or the
/// stop is already delivered, so callers can drop it in unconditionally.
class StopEtaLine extends StatelessWidget {
  const StopEtaLine({super.key, required this.stop});

  final RunStop stop;

  @override
  Widget build(BuildContext context) {
    final eta = stop.eta;
    if (eta == null || stop.isDelivered) return const SizedBox.shrink();

    final strings = context.s;
    final time = formatClock12(strings, eta);
    final minutes = stop.etaMinutes;
    final text = (minutes != null && minutes >= 1)
        ? strings.stopEta(time, minutes)
        : strings.stopEtaAt(time);
    final late = stop.isLate;
    final colour = late ? CourierTheme.danger : CourierTheme.inkSoft;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: colour,
          fontWeight: late ? FontWeight.w800 : FontWeight.w600,
        );

    // Wrap so the late note drops to a second line on a 320 dp screen instead of
    // overflowing.
    return Wrap(
      spacing: 10,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.schedule, size: 18, color: colour),
            const SizedBox(width: 4),
            Flexible(child: Text(text, style: style)),
          ],
        ),
        if (late)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: CourierTheme.danger,
              ),
              const SizedBox(width: 2),
              Text(
                strings.stopLateBy((stop.lateBySec / 60).ceil()),
                style: style,
              ),
            ],
          ),
      ],
    );
  }
}
