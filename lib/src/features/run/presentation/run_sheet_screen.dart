import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../data/models/run_route.dart';
import '../state/run_notifier.dart';
import 'widgets/courier_status_bar.dart';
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
    final route = ref.watch(runRouteProvider);

    return Scaffold(
      body: Column(
        children: <Widget>[
          _RunHeader(
            done: progress.done,
            total: progress.total,
            toCollect: progress.toCollect,
            route: route,
          ),
          const SyncStatusBar(),
          const LocationGateBanner(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(runProvider.notifier).refresh(),
              child: runAsync.when(
                // Card-shaped placeholders: the courier sees where the orders
                // will land instead of a lone spinner.
                loading: () => const SkeletonList(),
                error: (error, _) => ListView(
                  children: <Widget>[
                    SizedBox(
                      height: 440,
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
                          height: 400,
                          child: EmptyView(
                            title: strings.runEmpty,
                            hint: strings.runEmptyHint,
                            icon: Icons.local_shipping_outlined,
                          ),
                        ),
                      ],
                    );
                  }

                  // The first stop still to do is "next". The list order is the
                  // server's (delivered stops already sink to the bottom), so
                  // the highlight never reorders anything under a thumb.
                  final nextIndex = stops.indexWhere(
                    (s) => !s.isDelivered && !s.hasFailed,
                  );
                  final labelled = nextIndex == 0;

                  return ListView.builder(
                    // Room under the last card for the End-shift button.
                    padding: const EdgeInsets.only(top: 8, bottom: 104),
                    itemCount: stops.length,
                    itemBuilder: (context, index) {
                      final stop = stops[index];
                      final card = StopCard(
                        stop: stop,
                        isNext: index == nextIndex,
                        onTap: () =>
                            context.push(AppRoutes.stopDetail(stop.invoiceId)),
                      );
                      if (!labelled || index > 1) return card;
                      if (index == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _ListLabel(
                              text: strings.runNextStop,
                              icon: Icons.near_me,
                              colour: CourierBrand.berryDeep,
                            ),
                            card,
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _ListLabel(
                            text: strings.runOtherStops,
                            icon: Icons.format_list_numbered,
                            colour: CourierTheme.inkSoft,
                          ),
                          card,
                        ],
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

/// The gradient header of the home screen: brand, the three shortcuts, the
/// status bar (shift • tracking • orders) and today's progress.
///
/// Custom rather than an [AppBar] because it carries the status bar and the
/// progress figures; everything a courier checks between stops is in this one
/// block at the top.
class _RunHeader extends StatelessWidget {
  const _RunHeader({
    required this.done,
    required this.total,
    required this.toCollect,
    this.route,
  });

  final int done;
  final int total;
  final double toCollect;
  final RouteSummary? route;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;

    // Light status-bar icons over the plum header; there is no AppBar here to
    // set them.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        decoration: const BoxDecoration(
          gradient: CourierBrand.headerGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 4, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const JarzLogo(size: 42, elevated: false),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        strings.runTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _HeaderAction(
                      icon: Icons.account_balance_wallet_outlined,
                      tooltip: strings.cashTitle,
                      onPressed: () => context.push(AppRoutes.cash),
                    ),
                    _HeaderAction(
                      icon: Icons.person_outline,
                      tooltip: strings.accountTitle,
                      onPressed: () => context.push(AppRoutes.account),
                    ),
                    _HeaderAction(
                      icon: Icons.more_vert,
                      tooltip: strings.settingsTitle,
                      onPressed: () => context.push(AppRoutes.settings),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 12),
                  child: CourierStatusBar(),
                ),
                if (total > 0) ...<Widget>[
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                strings.runProgress(done, total),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: total == 0 ? 0 : done / total,
                                  minHeight: 10,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.22),
                                  color: const Color(0xFF7CF0AE),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              strings.runToCollect,
                              style: const TextStyle(
                                color: Color(0xE6FFFFFF),
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              formatMoney(strings, toCollect),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (route != null && done < total)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12, top: 10),
                      child: _RouteLine(route: route!),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "الرحلة 42 د · 18.3 كم · تخلص 7:47 م (تقريبي)" and, when the optimised order
/// beats the list order by two minutes or more, how much it saves.
class _RouteLine extends StatelessWidget {
  const _RouteLine({required this.route});

  final RouteSummary route;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final seconds = route.totalDurationS;
    if (seconds == null || seconds <= 0) return const SizedBox.shrink();

    final meters = route.totalDistanceM;
    final parts = <String>[
      strings.routeSummaryLine(
        formatDurationSeconds(strings, seconds),
        meters == null
            ? ''
            : strings.distanceKm((meters / 1000).toStringAsFixed(1)),
      ),
      if (route.finishAt != null)
        strings.routeFinishAt(formatClock12(strings, route.finishAt)),
      if (route.isApproximate) strings.routeApproximate,
    ];
    final saving = route.savingS ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(Icons.alt_route, size: 18, color: Color(0xE6FFFFFF)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                parts.join(' · '),
                style: const TextStyle(
                  color: Color(0xE6FFFFFF),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (saving >= 120)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              strings.routeSaving((saving / 60).round()),
              style: const TextStyle(
                color: Color(0xFF7CF0AE),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 28, color: Colors.white),
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}

class _ListLabel extends StatelessWidget {
  const _ListLabel({
    required this.text,
    required this.icon,
    required this.colour,
  });

  final String text;
  final IconData icon;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 18, 2),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: colour),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: colour,
            ),
          ),
        ],
      ),
    );
  }
}
