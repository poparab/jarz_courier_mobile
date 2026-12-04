import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_routes.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../duty/state/duty_notifier.dart';
import '../../../tracking/service/duty_tracking_service.dart';
import '../../state/run_notifier.dart';

/// Whether the tracking service is running, for the status bar only.
///
/// Its own auto-disposing provider (rather than `trackingServiceRunningProvider`,
/// which caches its first answer for the life of the app) so the chip reflects
/// the service *now*. Reading it is a single cheap platform call; it never
/// starts, stops or reconfigures anything.
final statusTrackingRunningProvider = FutureProvider.autoDispose<bool>((ref) {
  return ref.watch(dutyTrackingServiceProvider).isRunning;
});

/// The persistent at-a-glance strip on the run sheet header:
/// **shift • tracking • orders in hand**.
///
/// Drawn for the plum header (white text on translucent chips, ≥ 7.9:1). The
/// tracking chip opens the health screen, which is where a red chip is fixed.
class CourierStatusBar extends ConsumerStatefulWidget {
  const CourierStatusBar({
    super.key,
    this.pollInterval = const Duration(seconds: 30),
  });

  final Duration pollInterval;

  @override
  ConsumerState<CourierStatusBar> createState() => _CourierStatusBarState();
}

class _CourierStatusBarState extends ConsumerState<CourierStatusBar> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.pollInterval, (_) {
      if (mounted) ref.invalidate(statusTrackingRunningProvider);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final onShift = ref.watch(dutyNotifierProvider).isOpen;
    final running = ref.watch(statusTrackingRunningProvider).valueOrNull;
    final progress = ref.watch(runProgressProvider);
    final inHand = (progress.total - progress.done).clamp(0, 1 << 20);

    const good = Color(0xFF7CF0AE);
    const bad = Color(0xFFFFA19A);
    const unknown = Color(0xFFD9D4E4);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        _Chip(
          key: const ValueKey<String>('status.shift'),
          dot: onShift ? good : bad,
          icon: Icons.badge_outlined,
          text: onShift ? strings.statusOnShift : strings.statusOffShift,
        ),
        _Chip(
          key: const ValueKey<String>('status.tracking'),
          dot: running == null ? unknown : (running ? good : bad),
          icon: Icons.my_location,
          text: running == false
              ? strings.trackingStopped
              : strings.trackingRunning,
          onTap: () => context.push(AppRoutes.trackingHealth),
        ),
        _Chip(
          key: const ValueKey<String>('status.orders'),
          dot: inHand > 0 ? const Color(0xFFFFD27A) : good,
          icon: Icons.shopping_bag_outlined,
          text: strings.statusOrdersInHand(inHand),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.dot,
    required this.icon,
    required this.text,
    this.onTap,
  });

  final Color dot;
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: StadiumBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Icon(icon, size: 18, color: Colors.white),
              const SizedBox(width: 5),
              Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
