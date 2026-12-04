import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/offline/offline_queue.dart';
import '../../../core/offline/queued_action.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/confirm_sheet.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../data/oem_autostart.dart';
import '../health/tracking_health.dart';
import '../state/tracking_notifier.dart';
import 'iphone_tracking_section.dart';

/// C10 — the self-diagnosis screen.
///
/// A courier cannot debug a foreground service, and every real failure here is
/// invisible from the run sheet: a revoked permission, an OEM app killer, a
/// battery optimiser, a stale flush. So the app diagnoses itself and each row is
/// a plain statement plus one button that fixes that exact thing.
///
/// No log dumps, no stack traces, no English error strings. If a row cannot be
/// fixed from the app (OEM autostart), it says in words where to look.
class TrackingHealthScreen extends ConsumerWidget {
  const TrackingHealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final healthAsync = ref.watch(trackingHealthProvider);

    return Scaffold(
      appBar: brandAppBar(
        title: Text(strings.healthTitle),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh, size: 28),
            tooltip: strings.commonRefresh,
            onPressed: () => ref.invalidate(trackingHealthProvider),
          ),
        ],
      ),
      body: healthAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorRetryView(
          onRetry: () => ref.invalidate(trackingHealthProvider),
        ),
        data: (health) => _HealthBody(health: health),
      ),
    );
  }
}

class _HealthBody extends ConsumerWidget {
  const _HealthBody({required this.health});

  final TrackingHealth health;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final problems = health.problems.length;

    final tone = health.isHealthy ? CourierTheme.success : CourierTheme.warning;
    return ListView(
      padding: const EdgeInsets.only(top: 14, bottom: 24),
      children: <Widget>[
        // The verdict first, as a coloured hero: green all good, amber not.
        GradientPanel(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          gradient: LinearGradient(
            colors: <Color>[tone, Color.lerp(tone, Colors.black, 0.25)!],
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  health.isHealthy
                      ? Icons.verified
                      : Icons.warning_amber_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  health.isHealthy
                      ? strings.healthAllGood
                      : strings.healthProblemCount(problems),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final check in health.checks)
          _CheckRow(check: check, health: health),
        // Renders nothing on Android. On web it is the whole tracking story:
        // OwnTracks setup in two taps, and what the server last heard.
        const IphoneTrackingSection(),
        const SizedBox(height: 16),
        const _FailedActionsSection(),
      ],
    );
  }
}

class _CheckRow extends ConsumerStatefulWidget {
  const _CheckRow({required this.check, required this.health});

  final HealthCheck check;
  final TrackingHealth health;

  @override
  ConsumerState<_CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends ConsumerState<_CheckRow> {
  bool _busy = false;
  bool _fixFailed = false;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final check = widget.check;
    final ok = check.ok;

    final colour = ok
        ? CourierTheme.success
        : switch (check.severity) {
            HealthSeverity.blocker => CourierTheme.danger,
            HealthSeverity.warning => CourierTheme.warning,
            HealthSeverity.info => CourierTheme.inkSoft,
          };

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: SectionCard(
        accent: ok ? null : colour,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                IconBadge(
                  icon: ok ? Icons.check_rounded : Icons.priority_high_rounded,
                  colour: colour,
                  size: 40,
                  filled: !ok,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _label(strings, check.id),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            _details(context, strings),
          ],
        ),
      ),
    );
  }

  /// Detail line plus the fix button. Split out only to keep [build] readable.
  Widget _details(BuildContext context, AppStrings strings) {
    final check = widget.check;
    final explanation = _explanation(strings, check);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (explanation != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(explanation, style: Theme.of(context).textTheme.bodySmall),
        ],
        if (_fixFailed) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            check.id == HealthCheckId.oemAutostart
                ? strings.healthOemUnknown
                : strings.commonErrorGeneric,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: CourierTheme.danger,
            ),
          ),
        ],
        if (!check.ok && check.fix != HealthFixAction.none) ...<Widget>[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _applyFix,
            icon: const Icon(Icons.build, size: 24),
            label: Text(_fixLabel(strings, check.fix)),
          ),
        ],
      ],
    );
  }

  Future<void> _applyFix() async {
    setState(() {
      _busy = true;
      _fixFailed = false;
    });
    final ok = await ref.read(healthFixerProvider).apply(
          widget.check.fix,
          manufacturer: widget.health.manufacturer,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _fixFailed = !ok;
    });
  }

  String _label(AppStrings s, HealthCheckId id) => switch (id) {
        HealthCheckId.locationPermission => s.healthCheckLocationPermission,
        HealthCheckId.locationServices => s.healthCheckLocationServices,
        HealthCheckId.notificationPermission =>
          s.healthCheckNotificationPermission,
        HealthCheckId.batteryExemption => s.healthCheckBatteryExemption,
        HealthCheckId.oemAutostart => s.healthCheckAutostart,
        HealthCheckId.lastPing => s.healthCheckLastPing,
        HealthCheckId.queueDepth => s.healthCheckQueue,
        HealthCheckId.storage => s.healthCheckStorage,
      };

  String? _explanation(AppStrings s, HealthCheck check) {
    switch (check.id) {
      case HealthCheckId.lastPing:
        final ago = widget.health.lastPingAt == null
            ? s.healthNeverPinged
            : s.healthLastPingAgo(formatAgo(s, widget.health.lastPingAt));
        return check.ok ? ago : '$ago · ${s.healthStalePing}';
      case HealthCheckId.oemAutostart:
        final target = OemAutostart.targetFor(widget.health.manufacturer);
        return target == null
            ? s.healthAutostartHint
            : '${s.healthAutostartHint} (${target.label})';
      case HealthCheckId.queueDepth:
        return s.queuedActions(widget.health.queueDepth);
      case HealthCheckId.storage:
        return check.ok ? null : s.healthQueueEphemeral;
      case HealthCheckId.locationPermission:
      case HealthCheckId.locationServices:
      case HealthCheckId.notificationPermission:
      case HealthCheckId.batteryExemption:
        return null;
    }
  }

  String _fixLabel(AppStrings s, HealthFixAction action) => switch (action) {
        HealthFixAction.requestLocationPermission ||
        HealthFixAction.requestNotificationPermission ||
        HealthFixAction.requestBatteryExemption =>
          s.healthGrant,
        HealthFixAction.openLocationSettings ||
        HealthFixAction.openOemAutostart ||
        HealthFixAction.openAppSettings =>
          s.healthOpenSettings,
        HealthFixAction.flushQueue => s.pendingRetryAll,
        HealthFixAction.none => s.healthFix,
      };
}

/// The parked-actions list. This is the escape hatch that stops an exhausted
/// retry from silently becoming data loss.
class _FailedActionsSection extends ConsumerStatefulWidget {
  const _FailedActionsSection();

  @override
  ConsumerState<_FailedActionsSection> createState() =>
      _FailedActionsSectionState();
}

class _FailedActionsSectionState extends ConsumerState<_FailedActionsSection> {
  List<QueuedAction> _failed = const <QueuedAction>[];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final failed = await ref.read(offlineQueueProvider).failed();
    if (!mounted) return;
    setState(() {
      _failed = failed;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    if (!_loaded) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
            strings.pendingTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        if (_failed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Text(
              strings.pendingEmpty,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          for (final action in _failed)
            ListTile(
              leading: const Icon(
                Icons.error_outline,
                color: CourierTheme.danger,
                size: 30,
              ),
              title: Text(action.label ?? action.kind.wireName),
              subtitle: Text(
                strings.pendingAttempts(
                  action.attempts,
                  OfflineQueue.maxReplayAttempts,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 28),
                    tooltip: strings.pendingRetry,
                    onPressed: () => _retry(action),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 28),
                    tooltip: strings.pendingDiscard,
                    onPressed: () => _discard(action),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Future<void> _retry(QueuedAction action) async {
    await ref.read(offlineQueueProvider).requeue(action.id);
    await ref.read(healthFixerProvider).apply(HealthFixAction.flushQueue);
    await _load();
  }

  Future<void> _discard(QueuedAction action) async {
    final strings = context.s;
    final confirmed = await confirmAction(
      context,
      title: strings.pendingDiscard,
      body: strings.pendingDiscardConfirm,
      destructive: true,
      confirmLabel: strings.pendingDiscard,
    );
    if (!confirmed) return;
    await ref.read(offlineQueueProvider).discard(action.id);
    await _load();
  }
}
