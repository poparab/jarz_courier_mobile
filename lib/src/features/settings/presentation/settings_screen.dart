import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_routes.dart';
import '../../../core/device/device_identity.dart';
import '../../../core/diagnostics/error_reporter.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/ui/confirm_sheet.dart';
import '../../../core/ui/courier_theme.dart';
import '../../auth/state/auth_notifier.dart';

/// Language, identity, diagnostics, sign-out. Nothing configurable that could
/// break a shift.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final locale = ref.watch(localeNotifierProvider);
    final profile = ref.watch(authNotifierProvider).profile;
    final identity = ref.watch(deviceIdentityProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(strings.settingsTitle)),
      body: ListView(
        children: <Widget>[
          if (profile != null)
            ListTile(
              leading: const Icon(Icons.person, size: 30),
              title: Text(profile.displayName),
              subtitle: Text(profile.branch ?? strings.commonNone),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.language, size: 30),
            title: Text(strings.settingsLanguage),
          ),
          // Hand-rolled instead of RadioListTile: the Radio group API has churned
          // across recent Flutter versions and a deprecation warning fails
          // `flutter analyze` in CI. Two tiles are also a bigger tap target.
          for (final option in const <(String, bool)>[('ar', true), ('en', false)])
            ListTile(
              leading: Icon(
                locale.languageCode == option.$1
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                size: 30,
                color: locale.languageCode == option.$1
                    ? CourierTheme.brand
                    : CourierTheme.inkSoft,
              ),
              title: Text(
                option.$2
                    ? strings.settingsLanguageArabic
                    : strings.settingsLanguageEnglish,
              ),
              onTap: () => ref
                  .read(localeNotifierProvider.notifier)
                  .setLocale(Locale(option.$1)),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.health_and_safety_outlined, size: 30),
            title: Text(strings.healthTitle),
            trailing: const Icon(Icons.chevron_right, size: 30),
            onTap: () => context.push(AppRoutes.trackingHealth),
          ),
          const Divider(),
          if (identity != null) ...<Widget>[
            ListTile(
              leading: const Icon(Icons.smartphone, size: 30),
              title: Text(strings.settingsDeviceId),
              // Truncated: the full UUID is unreadable on a phone and a support
              // agent only needs the prefix to match the Desk record.
              subtitle: Text(
                '${identity.deviceId.substring(0, identity.deviceId.length.clamp(0, 8))}… · '
                '${identity.deviceModel}',
                textDirection: TextDirection.ltr,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline, size: 30),
              title: Text(strings.settingsAppVersion),
              subtitle: Text(
                '${identity.appVersion} · ${identity.osVersion}',
                textDirection: TextDirection.ltr,
              ),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.bug_report_outlined, size: 30),
            title: Text(strings.settingsDiagnostics),
            subtitle: Text('${ErrorReporter.instance.recent.length}'),
            onTap: () => _showDiagnostics(context),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(
              Icons.logout,
              size: 30,
              color: CourierTheme.danger,
            ),
            title: Text(
              strings.logout,
              style: const TextStyle(color: CourierTheme.danger),
            ),
            onTap: () => _signOut(context, ref),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  /// The captured-error ring buffer, verbatim and in English.
  ///
  /// The only place in the app that shows raw server strings — it is a support tool
  /// read out over the phone to someone technical, not courier-facing UI.
  void _showDiagnostics(BuildContext context) {
    final entries = ErrorReporter.instance.recent;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.7,
          child: entries.isEmpty
              ? Center(child: Text(AppStrings.of(sheetContext).commonNone))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: entries.length,
                  itemBuilder: (_, index) {
                    final entry = entries[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${entry.at.toIso8601String()} · ${entry.source}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                          Text(
                            entry.summary,
                            style: const TextStyle(fontSize: 14),
                            textDirection: TextDirection.ltr,
                          ),
                          if (entry.error != null)
                            Text(
                              '${entry.error}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: CourierTheme.danger,
                              ),
                              textDirection: TextDirection.ltr,
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final strings = AppStrings.of(context);
    final confirmed = await confirmAction(
      context,
      title: strings.logout,
      // Warns about the queue: signing out with unsent deliveries is the one way a
      // courier can genuinely lose work, since the next session is a different
      // party.
      body: strings.logoutConfirm,
      confirmLabel: strings.logout,
      destructive: true,
      icon: Icons.logout,
    );
    if (!confirmed) return;
    await ref.read(authNotifierProvider.notifier).signOut();
  }
}
