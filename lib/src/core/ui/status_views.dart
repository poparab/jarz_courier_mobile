import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../connectivity/connectivity_service.dart';
import '../constants/app_routes.dart';
import '../localization/app_strings.dart';
import '../sync/offline_sync_service.dart';
import 'big_action_button.dart';
import 'brand_widgets.dart';
import 'courier_theme.dart';

/// Full-screen busy state. Deliberately wordy — a blank spinner tells a courier
/// nothing, and "loading" is what stops them tapping the button four more times.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 76,
            height: 76,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: CourierTheme.surface,
              shape: BoxShape.circle,
              boxShadow: CourierTheme.softShadow(),
            ),
            child: const CircularProgressIndicator(strokeWidth: 4),
          ),
          const SizedBox(height: 20),
          Text(
            message ?? AppStrings.of(context).commonLoading,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

/// The large "illustration" used by the empty and error states: an icon in
/// two soft concentric discs. Pure shapes — no image asset to load or scale.
class StateIllustration extends StatelessWidget {
  const StateIllustration({
    super.key,
    required this.icon,
    this.colour = CourierTheme.brand,
    this.size = 132,
  });

  final IconData icon;
  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.07),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: size * 0.7,
        height: size * 0.7,
        decoration: BoxDecoration(
          color: colour.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: size * 0.36, color: colour),
      ),
    );
  }
}

/// Full-screen error with a retry.
///
/// Never shows the server's own message: `jarz_courier` returns English-only
/// reasons and rendering one in an Arabic UI is worse than saying nothing.
class ErrorRetryView extends StatelessWidget {
  const ErrorRetryView({super.key, required this.onRetry, this.message});

  final VoidCallback onRetry;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const StateIllustration(
              icon: Icons.cloud_off_rounded,
              colour: CourierTheme.danger,
              size: 96,
            ),
            const SizedBox(height: 16),
            Text(
              message ?? strings.commonErrorGeneric,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 24),
            BigActionButton(
              label: strings.commonRetry,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

/// Empty state with an explanation of what to do about it.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.title,
    this.hint,
    this.icon = Icons.inbox_outlined,
  });

  final String title;
  final String? hint;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            StateIllustration(icon: icon),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (hint != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                hint!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Persistent strip under the app bar reporting offline / queued / failed state.
///
/// This is the app's honesty mechanism. Offline-first only works if the courier
/// can tell the difference between "sent" and "saved, will send" — otherwise the
/// queue is indistinguishable from data loss.
class SyncStatusBar extends ConsumerWidget {
  const SyncStatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final online = ref.watch(isOnlineProvider).valueOrNull ?? true;
    final snapshot = ref.watch(queueSnapshotProvider).valueOrNull;

    final failed = snapshot?.failed ?? 0;
    final pending = snapshot?.pending ?? 0;

    if (failed > 0) {
      return _Strip(
        color: CourierTheme.danger,
        icon: Icons.error_outline,
        text: strings.failedActions(failed),
        onTap: () => context.push(AppRoutes.trackingHealth),
      );
    }
    if (!online) {
      return _Strip(
        color: CourierTheme.warning,
        icon: Icons.wifi_off,
        text: strings.commonOffline,
      );
    }
    if (pending > 0) {
      return _Strip(
        color: CourierTheme.info,
        icon: Icons.sync,
        text: strings.queuedActions(pending),
      );
    }
    return const SizedBox.shrink();
  }
}

class _Strip extends StatelessWidget {
  const _Strip({
    required this.color,
    required this.icon,
    required this.text,
    this.onTap,
  });

  final Color color;
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right, color: Colors.white, size: 26),
            ],
          ),
        ),
      ),
    );
  }
}

/// One-line labelled value. The workhorse of the stop-detail and account screens
/// — a table would be denser and completely unreadable outdoors.
class LabelledValue extends StatelessWidget {
  const LabelledValue({
    super.key,
    required this.label,
    required this.value,
    this.emphasise = false,
    this.valueColor,
    this.icon,
  });

  final String label;
  final String value;
  final bool emphasise;
  final Color? valueColor;

  /// Optional leading icon badge, for rows inside cards.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: emphasise
              ? theme.textTheme.headlineMedium?.copyWith(color: valueColor)
              : theme.textTheme.bodyLarge?.copyWith(
                  color: valueColor,
                  fontWeight: FontWeight.w700,
                ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: icon == null
          ? column
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                IconBadge(
                  icon: icon!,
                  colour: valueColor ?? CourierTheme.brand,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(child: column),
              ],
            ),
    );
  }
}
