import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/network/frappe_envelope.dart';
import '../../../core/offline/action_dispatcher.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/courier_theme.dart';
import '../../tracking/data/fresh_fix_pusher.dart';
import '../../tracking/data/iphone_setup_repository.dart';
import '../../tracking/service/duty_tracking_service.dart';

/// The refusals the location gate can raise on arrived / delivered / failed.
///
/// Code refusals (`DeliveryCode*`) are deliberately not here: they belong to the
/// POD screen, which owns the code sheet.
bool isGateRefusal(ApiFailure? failure) {
  switch (failure?.excType) {
    case ApiFailure.trackingStale:
    case ApiFailure.tooFar:
    case ApiFailure.locationMismatch:
    case ApiFailure.mockLocation:
      return true;
  }
  return false;
}

/// Runs [action] and, while the server refuses it for a location-gate reason,
/// explains the refusal and lets the courier fix it and go again.
///
/// Returns the last result. A result that is still `refused` means the courier
/// gave up, so the caller must not announce success or navigate away. Any other
/// outcome — sent, queued, or a refusal this helper does not own — comes straight
/// back.
Future<DispatchResult?> runWithGateHandling(
  BuildContext context,
  Future<DispatchResult?> Function() action,
) async {
  while (true) {
    final result = await action();
    if (result == null || !result.refused || !isGateRefusal(result.failure)) {
      return result;
    }
    if (!context.mounted) return result;
    final retry = await showActionRefusalSheet(context, result.failure!);
    if (!retry) return result;
  }
}

/// Explains one gate refusal. Resolves to true when the courier chose to try again.
Future<bool> showActionRefusalSheet(
  BuildContext context,
  ApiFailure failure,
) async {
  final retry = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ActionRefusalSheet(failure: failure),
  );
  return retry ?? false;
}

class ActionRefusalSheet extends ConsumerStatefulWidget {
  const ActionRefusalSheet({super.key, required this.failure});

  final ApiFailure failure;

  @override
  ConsumerState<ActionRefusalSheet> createState() => _ActionRefusalSheetState();
}

class _ActionRefusalSheetState extends ConsumerState<ActionRefusalSheet> {
  bool _busy = false;
  String? _note;

  String? get _excType => widget.failure.excType;

  /// Takes a fresh fix and gets it to the server, then closes the sheet with
  /// "retry" if the server can now see it. The gate judges the ping the server
  /// holds, so a fix that stayed on the phone would only earn a second refusal.
  Future<void> _refreshAndRetry() async {
    final strings = context.s;
    setState(() {
      _busy = true;
      _note = null;
    });
    final result = await ref.read(freshFixPusherProvider).pushNow();
    if (!mounted) return;
    if (!result.gotFix) {
      setState(() {
        _busy = false;
        _note = strings.gateLocationUnavailable;
      });
      return;
    }
    if (!result.uploaded) {
      setState(() {
        _busy = false;
        _note = strings.gateLocationNotUploaded;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _openOwnTracks() async {
    try {
      final setup = await ref.read(owntracksSetupProvider.future);
      final uri = Uri.tryParse(setup.inlineUrl);
      if (uri == null) return;
      // A custom scheme has to navigate the current tab on iOS Safari; a popup
      // to `owntracks:///` is silently blocked.
      await launchUrl(
        uri,
        mode: LaunchMode.platformDefault,
        webOnlyWindowName: '_self',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _note = context.s.iphoneSetupFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final nativeService =
        ref.watch(dutyTrackingServiceProvider).supportsForegroundService;

    final (IconData icon, String title, String body) = switch (_excType) {
      ApiFailure.trackingStale => (
          Icons.location_disabled,
          strings.gateStaleTitle,
          strings.gateStaleBody,
        ),
      ApiFailure.tooFar => (
          Icons.near_me_disabled,
          strings.gateTooFarTitle,
          strings.gateTooFarBody,
        ),
      ApiFailure.locationMismatch => (
          Icons.wrong_location,
          strings.gateMismatchTitle,
          strings.gateMismatchBody,
        ),
      _ => (
          Icons.gpp_bad,
          strings.gateMockTitle,
          strings.gateMockBody,
        ),
    };

    final stale = _excType == ApiFailure.trackingStale;
    final mismatch = _excType == ApiFailure.locationMismatch;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(icon, size: 34, color: CourierTheme.danger),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(body, style: const TextStyle(fontSize: 17)),
              if (stale && !nativeService) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  strings.gateStaleIphoneHint,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              if (_note != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _note!,
                  key: const ValueKey<String>('gateNote'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: CourierTheme.danger,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (stale && nativeService)
                BigActionButton(
                  key: const ValueKey<String>('gateRefreshButton'),
                  label: strings.gateRefreshAndRetry,
                  icon: Icons.my_location,
                  color: CourierTheme.info,
                  busy: _busy,
                  onPressed: _refreshAndRetry,
                )
              else if (stale) ...<Widget>[
                BigActionButton(
                  key: const ValueKey<String>('gateSendNowButton'),
                  label: strings.gateSendLocationNow,
                  icon: Icons.my_location,
                  color: CourierTheme.info,
                  busy: _busy,
                  onPressed: _refreshAndRetry,
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey<String>('gateOpenOwnTracksButton'),
                  onPressed: _busy ? null : _openOwnTracks,
                  icon: const Icon(Icons.open_in_new, size: 24),
                  label: Text(strings.gateOpenOwnTracks),
                ),
              ] else if (mismatch)
                BigActionButton(
                  key: const ValueKey<String>('gateRefreshButton'),
                  label: strings.gateRefreshAndRetry,
                  icon: Icons.my_location,
                  color: CourierTheme.info,
                  busy: _busy,
                  onPressed: _refreshAndRetry,
                )
              else
                BigActionButton(
                  key: const ValueKey<String>('gateRetryButton'),
                  label: strings.commonRetry,
                  icon: Icons.refresh,
                  color: CourierTheme.info,
                  busy: _busy,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                child: Text(strings.commonClose),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
