import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/courier_theme.dart';
import '../data/consent_store.dart';

/// First-run location-sharing notice.
///
/// Deliberately not a checkbox in a settings page. It is a blocking screen with
/// four concrete promises, because the whole point is that the courier can later
/// hold the company to them.
///
/// There is no "skip" and no "later": the app does not function without tracking,
/// so offering a decline that silently continues would be a lie. Declining shows
/// the courier what to do instead (talk to a manager).
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  bool _declined = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;

    return Scaffold(
      appBar: brandAppBar(title: Text(strings.consentTitle)),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                children: <Widget>[
                  GradientPanel(
                    child: Row(
                      children: <Widget>[
                        const JarzLogo(size: 64, elevated: false),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            strings.consentIntro,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _ConsentPoint(
                    icon: Icons.schedule,
                    text: strings.consentPointOnlyOnDuty,
                    tone: CourierTheme.info,
                  ),
                  _ConsentPoint(
                    icon: Icons.stop_circle_outlined,
                    text: strings.consentPointStopsAtEnd,
                    tone: CourierTheme.success,
                  ),
                  _ConsentPoint(
                    icon: Icons.storage,
                    text: strings.consentPointWhatIsStored,
                    tone: CourierTheme.inkSoft,
                  ),
                  _ConsentPoint(
                    icon: Icons.pin_drop_outlined,
                    text: strings.consentPointWhyDoorPin,
                    tone: CourierTheme.brand,
                  ),
                  if (_declined) ...<Widget>[
                    const SizedBox(height: 16),
                    InfoBanner(
                      tone: CourierTheme.warning,
                      icon: Icons.support_agent,
                      text: strings.consentDeclineExplain,
                    ),
                  ],
                ],
              ),
            ),
            _BottomBar(
              child: Column(
                children: <Widget>[
                  BigActionButton(
                    label: strings.consentAccept,
                    icon: Icons.check_circle_outline,
                    color: CourierTheme.success,
                    busy: _busy,
                    onPressed: _accept,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => setState(() => _declined = true),
                    child: Text(strings.consentDecline),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    await ref.read(consentStoreProvider).accept();
    // Invalidate so the router's gate re-reads storage rather than trusting a
    // cached `false`.
    ref.invalidate(consentAcceptedProvider);
    if (mounted) setState(() => _busy = false);
  }
}

class _ConsentPoint extends StatelessWidget {
  const _ConsentPoint({
    required this.icon,
    required this.text,
    required this.tone,
  });

  final IconData icon;
  final String text;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            IconBadge(icon: icon, colour: tone, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// White bar pinned under the list, lifted by a soft upward shadow.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: CourierTheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: CourierBrand.plum.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: child,
    );
  }
}
