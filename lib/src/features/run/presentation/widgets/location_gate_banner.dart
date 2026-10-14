import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/ui/courier_theme.dart';
import '../../../tracking/data/tracking_diagnostics.dart';
import '../../state/run_notifier.dart';

/// How the banner learns when the app last took a fix. A provider so a test can
/// supply the clock instead of the foreground-service store.
final lastFixReaderProvider =
    Provider<Future<DateTime?> Function()>((ref) => TrackingDiagnostics.lastFixAt);

/// "Location not updating" — shown before the courier finds out the hard way.
///
/// When the server's action gate is on and this app's own newest fix is older than
/// the gate's age limit, the delivery buttons *will* be refused. Saying so on the
/// run sheet costs one line; discovering it at a customer's door costs the
/// courier a failed tap and a conversation. Silent whenever the gate is off, the
/// limit is unknown, or there has been no fix yet this session.
class LocationGateBanner extends ConsumerStatefulWidget {
  const LocationGateBanner({super.key, this.pollInterval = const Duration(seconds: 30)});

  final Duration pollInterval;

  @override
  ConsumerState<LocationGateBanner> createState() => _LocationGateBannerState();
}

class _LocationGateBannerState extends ConsumerState<LocationGateBanner> {
  DateTime? _lastFixAt;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(widget.pollInterval, (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    DateTime? at;
    try {
      at = await ref.read(lastFixReaderProvider)();
    } catch (_) {
      at = null;
    }
    if (!mounted || at == _lastFixAt) return;
    setState(() => _lastFixAt = at);
  }

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(actionGateProvider);
    if (!gate.isStale(_lastFixAt)) return const SizedBox.shrink();

    return Container(
      key: const ValueKey<String>('locationGateBanner'),
      width: double.infinity,
      color: CourierTheme.warning.withValues(alpha: 0.15),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          const Icon(Icons.location_disabled, color: CourierTheme.warning, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.s.gateRunBanner,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
