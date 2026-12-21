import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/platform/native_platform.dart';
import '../../../core/ui/courier_theme.dart';
import '../data/iphone_setup_repository.dart';
import '../service/duty_tracking_service.dart';

/// The iPhone half of tracking, shown only where there is no foreground service.
///
/// Two cards. The first gets OwnTracks installed and configured in two taps —
/// the `owntracks:///config?inline=` link imports endpoint, credentials, mode and
/// the remote-command switches at once, which removes the hand-configuration
/// failure mode entirely. The second answers the only question a courier can
/// actually ask: *is it working?* — with what the **server** last received,
/// because OwnTracks has no UI of ours and a green tick here that came from the
/// phone would prove nothing.
class IphoneTrackingSection extends ConsumerWidget {
  const IphoneTrackingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Hidden on Android (foreground service) and in the native iPhone app, where
    // built-in tracking replaces OwnTracks. Kept for the web build.
    if (isNativeIos ||
        ref.watch(dutyTrackingServiceProvider).supportsForegroundService) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: const <Widget>[
        _SetupCard(),
        _StatusCard(),
      ],
    );
  }
}

class _SetupCard extends ConsumerWidget {
  const _SetupCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final setup = ref.watch(owntracksSetupProvider);

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.phone_iphone, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    strings.iphoneSetupTitle,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(strings.iphoneSetupIntro, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 14),
            setup.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (_, _) => Column(
                children: <Widget>[
                  Text(strings.iphoneSetupFailed),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(owntracksSetupProvider),
                    child: Text(strings.commonRefresh),
                  ),
                ],
              ),
              data: (data) => _SetupButtons(setup: data),
            ),
            const Divider(height: 28),
            Text(
              strings.iphoneSetupChecklistTitle,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            _Step(strings.iphoneSetupStepAlways),
            _Step(strings.iphoneSetupStepPrecise),
            _Step(strings.iphoneSetupStepBackgroundRefresh),
            _Step(strings.iphoneSetupStepLowPower),
            _Step(strings.iphoneSetupStepHomeScreen),
          ],
        ),
      ),
    );
  }
}

class _SetupButtons extends StatelessWidget {
  const _SetupButtons({required this.setup});

  final OwnTracksSetup setup;

  Future<void> _open(String url, {required bool sameTab}) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    // A custom scheme (`owntracks:///`) has to navigate the *current* tab: a
    // popup to a non-http scheme is what iOS Safari blocks, and blocked means
    // silently nothing happens. The App Store link is fine in a new tab.
    await launchUrl(
      uri,
      mode: LaunchMode.platformDefault,
      webOnlyWindowName: sameTab ? '_self' : '_blank',
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FilledButton.icon(
          onPressed: () => _open(setup.appStoreUrl, sameTab: false),
          icon: const Icon(Icons.download, size: 26),
          label: Text(strings.iphoneSetupInstall),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: CourierTheme.success),
          onPressed: () => _open(setup.inlineUrl, sameTab: true),
          icon: const Icon(Icons.settings_suggest, size: 26),
          label: Text(strings.iphoneSetupImport),
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: setup.inlineUrl));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(strings.iphoneSetupLinkCopied)),
            );
          },
          icon: const Icon(Icons.copy, size: 22),
          label: Text(strings.iphoneSetupCopyLink),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.check_circle_outline, size: 22),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
  }
}

class _StatusCard extends ConsumerWidget {
  const _StatusCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final status = ref.watch(trackingStatusProvider);

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    strings.iphoneStatusTitle,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: strings.commonRefresh,
                  icon: const Icon(Icons.refresh, size: 28),
                  onPressed: () => ref.invalidate(trackingStatusProvider),
                ),
              ],
            ),
            const SizedBox(height: 6),
            status.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (_, _) => Text(strings.iphoneSetupFailed),
              data: (data) => _StatusRows(status: data),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRows extends StatelessWidget {
  const _StatusRows({required this.status});

  final TrackingStatus status;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final live = status.isLive;
    final heard = status.everHeard
        ? strings.iphoneStatusHeardAgo(status.lastPositionAgeSec!.round())
        : strings.iphoneStatusNever;
    final mode = switch (status.deviceMode) {
      TrackingStatus.modeMove => strings.iphoneStatusModeMove,
      TrackingStatus.modeSignificant => strings.iphoneStatusModeSignificant,
      _ => strings.iphoneStatusModeUnknown,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _StatusRow(
          icon: live ? Icons.gps_fixed : Icons.gps_off,
          color: live ? CourierTheme.success : CourierTheme.warning,
          text: heard,
          emphasis: true,
        ),
        _StatusRow(icon: Icons.route, text: mode),
        _StatusRow(
          icon: Icons.inventory_2_outlined,
          text: strings.iphoneStatusStops(status.openStops, status.pinnedStops),
        ),
        _StatusRow(
          icon: status.dutyOpen ? Icons.play_circle_outline : Icons.pause_circle_outline,
          text: status.dutyOpen ? strings.iphoneStatusDutyOpen : strings.iphoneStatusDutyClosed,
        ),
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.text,
    this.color,
    this.emphasis = false,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 26, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: emphasis ? 17 : 16,
                fontWeight: emphasis ? FontWeight.w700 : FontWeight.w400,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
