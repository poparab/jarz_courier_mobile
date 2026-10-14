import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../state/run_notifier.dart';
import 'widgets/location_gate_banner.dart';
import 'widgets/stop_card.dart';

/// C3 — today's stops.
///
/// The app's home screen. A courier opens the phone and the next job is the top
/// card; delivered stops sink to the bottom. Pull-to-refresh rather than a refresh
/// button, because a wet or gloved thumb hits a swipe more reliably than a 24 dp
/// icon.
class RunSheetScreen extends ConsumerWidget {
  const RunSheetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final runAsync = ref.watch(runProvider);
    final progress = ref.watch(runProgressProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.runTitle),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.account_balance_wallet_outlined, size: 28),
            tooltip: strings.cashTitle,
            onPressed: () => context.push(AppRoutes.cash),
          ),
          IconButton(
            icon: const Icon(Icons.person_outline, size: 28),
            tooltip: strings.accountTitle,
            onPressed: () => context.push(AppRoutes.account),
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, size: 28),
            tooltip: strings.settingsTitle,
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          const SyncStatusBar(),
          const LocationGateBanner(),
          _ProgressHeader(
            done: progress.done,
            total: progress.total,
            toCollect: progress.toCollect,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(runProvider.notifier).refresh(),
              child: runAsync.when(
                loading: () => const LoadingView(),
                error: (error, _) => ListView(
                  children: <Widget>[
                    SizedBox(
                      height: 360,
                      child: ErrorRetryView(
                        // A 403 here is not a transport problem and retrying will
                        // never fix it: the login is valid but is not provisioned
                        // as a courier. Saying so, and naming who can fix it,
                        // turns a dead end into one message to a manager.
                        message: (error is ApiFailure && error.isNotProvisioned)
                            ? AppStrings.of(context).commonErrorNotProvisioned
                            : null,
                        onRetry: () => ref.read(runProvider.notifier).refresh(),
                      ),
                    ),
                  ],
                ),
                data: (stops) {
                  if (stops.isEmpty) {
                    // Still inside a ListView so pull-to-refresh works on the
                    // empty state — the case where a courier most wants to retry.
                    return ListView(
                      children: <Widget>[
                        SizedBox(
                          height: 360,
                          child: EmptyView(
                            title: strings.runEmpty,
                            hint: strings.runEmptyHint,
                            icon: Icons.local_shipping_outlined,
                          ),
                        ),
                      ],
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.only(top: 6, bottom: 24),
                    itemCount: stops.length,
                    itemBuilder: (context, index) {
                      final stop = stops[index];
                      return StopCard(
                        stop: stop,
                        onTap: () =>
                            context.push(AppRoutes.stopDetail(stop.invoiceId)),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.dutyEnd),
        backgroundColor: CourierTheme.danger,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.stop_circle_outlined, size: 28),
        label: Text(
          strings.dutyEndButton,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({
    required this.done,
    required this.total,
    required this.toCollect,
  });

  final int done;
  final int total;
  final double toCollect;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    if (total == 0) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      color: CourierTheme.surfaceMuted,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  strings.runProgress(done, total),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : done / total,
                    minHeight: 10,
                    backgroundColor: CourierTheme.border,
                    color: CourierTheme.success,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(strings.runToCollect,
                  style: Theme.of(context).textTheme.bodySmall),
              Text(
                formatMoney(strings, toCollect),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: CourierTheme.danger,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
