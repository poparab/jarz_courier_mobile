import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/platform/native_platform.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/courier_theme.dart';
import '../../../core/ui/status_views.dart';
import '../data/app_update_service.dart';
import '../state/app_update_provider.dart';

/// Puts a full-screen, non-dismissible "update required" page over the whole
/// app when the server says this build may no longer run.
///
/// The app underneath stays **mounted** (hidden, not removed): a courier on
/// duty keeps their foreground tracking service and offline queue while the
/// page is up, and the router keeps its place when the block is lifted. The
/// page only goes up on a definite "no", never on the absence of an answer.
class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Throttled inside the notifier. Lives here rather than in the signed-in
      // shell so a phone left on the login screen overnight is checked too.
      ref.read(appUpdateProvider.notifier).recheck(force: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the check alive from the first frame, even while not blocked.
    final blocked = ref.watch(appUpdateBlockedProvider);
    final requirement =
        ref.watch(appUpdateProvider).valueOrNull ?? AppUpdateRequirement.none;

    return Stack(
      children: <Widget>[
        Offstage(
          offstage: blocked,
          child: TickerMode(enabled: !blocked, child: widget.child),
        ),
        if (blocked) _ForcedUpdateScreen(requirement: requirement),
      ],
    );
  }
}

class _ForcedUpdateScreen extends ConsumerStatefulWidget {
  const _ForcedUpdateScreen({required this.requirement});

  final AppUpdateRequirement requirement;

  @override
  ConsumerState<_ForcedUpdateScreen> createState() =>
      _ForcedUpdateScreenState();
}

class _ForcedUpdateScreenState extends ConsumerState<_ForcedUpdateScreen> {
  bool _rechecking = false;

  /// The download page, unless the server named another. The server defaults
  /// it to `<site>/courier/download/`, so an empty value only happens against
  /// an old backend; the app then has no safe URL to guess.
  Future<void> _openDownload() async {
    final strings = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final url = widget.requirement.downloadUrl;
    var opened = false;
    final uri = url.isEmpty ? null : Uri.tryParse(url);
    if (uri != null) {
      try {
        // External app: on Android the browser owns the "install unknown apps"
        // consent; on iPhone the backend URL opens the App Store / TestFlight page.
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        opened = false;
      }
    }
    if (!opened) {
      messenger.showSnackBar(SnackBar(content: Text(strings.updateOpenFailed)));
    }
  }

  Future<void> _recheck() async {
    setState(() => _rechecking = true);
    try {
      await ref.read(appUpdateProvider.notifier).recheck();
    } finally {
      if (mounted) setState(() => _rechecking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final requirement = widget.requirement;
    final current = ref
        .watch(appBuildIdentityProvider)
        .valueOrNull
        ?.buildNumber;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: CourierBrand.canvas,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Center(child: JarzLogo(size: 72)),
                    const SizedBox(height: 20),
                    const Center(
                      child: StateIllustration(
                        icon: Icons.system_update,
                        size: 120,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      strings.updateRequiredTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      // A message set on the server replaces the generic text
                      // so the office can say what actually changed.
                      requirement.message.isNotEmpty
                          ? requirement.message
                          : (isNativeIos
                              ? strings.updateRequiredBodyIos
                              : strings.updateRequiredBody),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (current != null ||
                        requirement.minimumBuild > 0) ...<Widget>[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: CourierTheme.surfaceMuted,
                          borderRadius: BorderRadius.circular(
                            CourierTheme.radiusSmall,
                          ),
                        ),
                        child: Text(
                          strings.updateBuildLine(
                            '${current ?? '-'}',
                            '${requirement.minimumBuild}',
                          ),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    BigActionButton(
                      label: isNativeIos
                          ? strings.updateDownloadButtonIos
                          : strings.updateDownloadButton,
                      icon: isNativeIos ? Icons.system_update : Icons.download,
                      onPressed: _openDownload,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: CourierTheme.minTapTarget,
                      child: OutlinedButton(
                        onPressed: _rechecking ? null : _recheck,
                        child: _rechecking
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
                              )
                            : Text(strings.updateRecheckButton),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      isNativeIos
                          ? strings.updateInstallHintIos
                          : strings.updateInstallHint,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: CourierTheme.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
