import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/courier_theme.dart';
import '../../auth/state/auth_notifier.dart';
import '../../tracking/health/tracking_health.dart';
import '../../tracking/presentation/ios_location_prompt.dart';
import '../../tracking/state/tracking_notifier.dart';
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
  final _floatController = TextEditingController();

  @override
  void dispose() {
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
      appBar: brandAppBar(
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
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
          children: <Widget>[
            // Who and where: the courier, their branch, and that they are not
            // on shift yet.
            GradientPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      _Avatar(name: profile?.displayName),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          profile == null
                              ? strings.dutyStartTitle
                              : strings.dutyGreeting(profile.displayName),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(Icons.storefront, size: 26),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                strings.dutyBranchLabel,
                                style: const TextStyle(
                                  color: Color(0xE6FFFFFF),
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                branch ?? strings.commonNone,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        StatusPill(
                          text: strings.statusOffShift,
                          colour: Colors.white,
                          icon: Icons.schedule,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // The tracking gate, stated before the courier fills anything in.
            if (health != null && !health.canStartDuty) ...<Widget>[
              const SizedBox(height: 14),
              _TrackingBlocker(problems: health.blockers.length),
            ],

            const SizedBox(height: 14),
            SectionCard(
              child: TextField(
                controller: _floatController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: InputDecoration(
                  labelText: strings.dutyOpeningFloatLabel,
                  prefixIcon: const Icon(Icons.payments_outlined, size: 28),
                ),
              ),
            ),
            const SizedBox(height: 24),
            BigActionButton(
              label: strings.dutyStartButton,
              icon: Icons.play_arrow_rounded,
              color: CourierTheme.success,
              busy: duty.busy,
              onPressed: (branch == null || branch.isEmpty) ? null : _start,
            ),
            if (branch == null || branch.isEmpty) ...<Widget>[
              const SizedBox(height: 12),
              InfoBanner(
                tone: CourierTheme.danger,
                icon: Icons.person_off_outlined,
                text: strings.loginNotACourier,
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
    // iPhone only: explain before the system sheet appears (no-op elsewhere).
    if (mounted) await promptForIosBackgroundLocation(context);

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
    return InfoBanner(
      tone: CourierTheme.danger,
      icon: Icons.gps_off,
      title: strings.dutyBlockedByTrackingTitle,
      text: '${strings.dutyBlockedByTrackingBody}\n'
          '${strings.healthProblemCount(problems)}',
      action: OutlinedButton.icon(
        onPressed: () => context.push(AppRoutes.trackingHealth),
        icon: const Icon(Icons.health_and_safety_outlined, size: 24),
        label: Text(strings.dutyOpenTrackingHealth),
      ),
    );
  }
}

/// The courier's initial in a white disc — a friendly anchor for the card.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name});

  final String? name;

  @override
  Widget build(BuildContext context) {
    final trimmed = name?.trim() ?? '';
    final initial = trimmed.isEmpty ? '' : trimmed.characters.first;
    return Container(
      width: 58,
      height: 58,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: initial.isEmpty
          ? const Icon(Icons.delivery_dining, color: CourierTheme.brand, size: 32)
          : Text(
              initial,
              style: const TextStyle(
                color: CourierTheme.brand,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
    );
  }
}
