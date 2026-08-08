import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../../auth/state/auth_notifier.dart';
import '../../tracking/health/tracking_health.dart';
import '../../tracking/state/tracking_notifier.dart';
import '../data/models/duty_session.dart';
import '../state/duty_notifier.dart';

/// C2 — start of shift.
///
/// The branch is **not** a picker: it comes from the courier's `Employee.branch` /
/// `POS Profile User` link, resolved server-side. Letting a courier choose their
/// own branch would let them see another branch's orders, and the backend would
/// reject it anyway.
class DutyStartScreen extends ConsumerStatefulWidget {
  const DutyStartScreen({super.key});

  @override
  ConsumerState<DutyStartScreen> createState() => _DutyStartScreenState();
}

class _DutyStartScreenState extends ConsumerState<DutyStartScreen> {
  final _plateController = TextEditingController();
  final _floatController = TextEditingController();
  String? _vehicle;

  @override
  void dispose() {
    _plateController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final duty = ref.watch(dutyNotifierProvider);
    final profile = ref.watch(authNotifierProvider).profile;
    final healthAsync = ref.watch(trackingHealthProvider);
    final health = healthAsync.valueOrNull;
    final branch = profile?.branch;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.dutyStartTitle),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.health_and_safety_outlined, size: 28),
            tooltip: strings.healthTitle,
            onPressed: () => context.push(AppRoutes.trackingHealth),
          ),
          IconButton(
            icon: const Icon(Icons.settings, size: 28),
            tooltip: strings.settingsTitle,
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            if (profile != null)
              Text(
                profile.displayName,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            const SizedBox(height: 4),
            LabelledValue(
              label: strings.dutyBranchLabel,
              value: branch ?? strings.commonNone,
            ),
            const Divider(height: 28),

            // The tracking gate, stated before the courier fills anything in.
            if (health != null && !health.canStartDuty)
              _TrackingBlocker(problems: health.blockers.length),

            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _vehicle,
              isExpanded: true,
              decoration: InputDecoration(labelText: strings.dutyVehicleLabel),
              items: <DropdownMenuItem<String>>[
                for (final option in VehicleOptions.all)
                  DropdownMenuItem<String>(
                    value: option,
                    child: Text(option, style: const TextStyle(fontSize: 20)),
                  ),
              ],
              onChanged: (value) => setState(() => _vehicle = value),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _plateController,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: '${strings.dutyPlateLabel} (${strings.commonOptional})',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _floatController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                labelText: strings.dutyOpeningFloatLabel,
                prefixIcon: const Icon(Icons.payments_outlined, size: 28),
              ),
            ),
            const SizedBox(height: 32),
            BigActionButton(
              label: strings.dutyStartButton,
              icon: Icons.play_circle_outline,
              color: CourierTheme.success,
              busy: duty.busy,
              onPressed: (branch == null || branch.isEmpty) ? null : _start,
            ),
            if (branch == null || branch.isEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                strings.loginNotACourier,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: CourierTheme.danger,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _start() async {
    final branch = ref.read(authNotifierProvider).profile?.branch;
    if (branch == null || branch.isEmpty) return;

    final started = await ref.read(dutyNotifierProvider.notifier).startDuty(
          branch: branch,
          vehicle: _vehicle,
          vehiclePlate: _plateController.text.trim(),
          openingFloat: double.tryParse(_floatController.text.trim()) ?? 0,
          trackingGate: _trackingGate,
        );

    if (!mounted) return;
    if (started) {
      context.go(AppRoutes.runSheet);
    }
  }

  /// Re-runs the diagnosis at the moment of the tap rather than trusting the
  /// value the screen was built with — a courier who flipped GPS off while filling
  /// in the form would otherwise slip through.
  Future<bool> _trackingGate() async {
    final health = await ref
        .read(trackingHealthCheckerProvider)
        .diagnose(dutyOpen: false);

    if (health.canStartDuty) return true;

    // Try to fix the blockers in place: a permission prompt is a far better
    // outcome than a screen telling the courier to go and find a settings page.
    for (final blocker in health.blockers) {
      await ref.read(healthFixerProvider).apply(
            blocker.fix,
            manufacturer: health.manufacturer,
          );
    }

    final recheck = await ref
        .read(trackingHealthCheckerProvider)
        .diagnose(dutyOpen: false);
    ref.invalidate(trackingHealthProvider);

    if (recheck.canStartDuty) return true;

    if (mounted) {
      // Deliberately not awaited: the gate has already failed and must return
      // now. Awaiting would block until the courier closed the health screen,
      // leaving the "Start shift" button spinning behind it.
      unawaited(context.push(AppRoutes.trackingHealth));
    }
    return false;
  }
}

class _TrackingBlocker extends StatelessWidget {
  const _TrackingBlocker({required this.problems});

  final int problems;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CourierTheme.danger.withValues(alpha: 0.10),
        border: Border.all(color: CourierTheme.danger, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.gps_off,
                color: CourierTheme.danger,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  strings.dutyBlockedByTrackingTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: CourierTheme.danger,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(strings.dutyBlockedByTrackingBody),
          const SizedBox(height: 4),
          Text(
            strings.healthProblemCount(problems),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push(AppRoutes.trackingHealth),
            icon: const Icon(Icons.health_and_safety_outlined, size: 24),
            label: Text(strings.dutyOpenTrackingHealth),
          ),
        ],
      ),
    );
  }
}
