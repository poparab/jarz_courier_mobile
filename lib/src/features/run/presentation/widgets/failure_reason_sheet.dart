import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/ui/big_action_button.dart';
import '../../../../core/ui/courier_theme.dart';
import '../../data/models/run_stop.dart';
import '../../state/run_notifier.dart';

/// What the courier picked when a delivery failed.
class FailureSelection {
  const FailureSelection({required this.reasonName, this.notes});

  /// A `Delivery Failure Reason` **name**, resolved server-side.
  final String reasonName;
  final String? notes;
}

/// Reason picker for a failed delivery.
///
/// **The list comes from the server** (`get_failure_reasons`, backed by the seed
/// set in COURIER_CONTRACTS.md §6) and is cached to disk after the first fetch.
/// Hardcoding it would drift the moment the seeder changes on `after_migrate`, and
/// `_resolve_failure_reason` would then reject the stale code with an English error
/// the courier cannot act on.
///
/// Each reason is a full-width row, not a radio list: this is chosen once, at a
/// door, under time pressure.
Future<FailureSelection?> showFailureReasonSheet(BuildContext context) {
  return showModalBottomSheet<FailureSelection>(
    context: context,
    isScrollControlled: true,
    backgroundColor: CourierTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _FailureReasonSheet(),
  );
}

class _FailureReasonSheet extends ConsumerStatefulWidget {
  const _FailureReasonSheet();

  @override
  ConsumerState<_FailureReasonSheet> createState() =>
      _FailureReasonSheetState();
}

class _FailureReasonSheetState extends ConsumerState<_FailureReasonSheet> {
  final _notesController = TextEditingController();
  FailureReason? _selected;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final reasonsAsync = ref.watch(failureReasonsProvider);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 20,
          // Keep the confirm button above the keyboard when notes are focused.
          bottom: 16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              strings.failureTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            reasonsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Text(
                strings.failureReasonsUnavailable,
                style: const TextStyle(
                  fontSize: 18,
                  color: CourierTheme.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
              data: (reasons) {
                if (reasons.isEmpty) {
                  // No cache and no network. Say why rather than showing an empty
                  // list that looks like a bug.
                  return Text(
                    strings.failureReasonsUnavailable,
                    style: const TextStyle(
                      fontSize: 18,
                      color: CourierTheme.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  );
                }
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      for (final reason in reasons)
                        _ReasonRow(
                          reason: reason,
                          selected: _selected?.name == reason.name,
                          onTap: () => setState(() => _selected = reason),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText:
                    '${strings.failureNotesLabel} (${strings.commonOptional})',
              ),
            ),
            const SizedBox(height: 20),
            BigActionButton(
              label: strings.failureSubmit,
              icon: Icons.report_problem_outlined,
              color: CourierTheme.danger,
              onPressed: _selected == null ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final selected = _selected;
    if (selected == null) return;
    Navigator.of(context).pop(
      FailureSelection(
        reasonName: selected.name,
        notes: _notesController.text.trim(),
      ),
    );
  }
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    required this.reason,
    required this.selected,
    required this.onTap,
  });

  final FailureReason reason;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CourierTheme.radius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? CourierTheme.brand.withValues(alpha: 0.10)
                : CourierTheme.surface,
            border: Border.all(
              color: selected ? CourierTheme.brand : CourierTheme.border,
              width: selected ? 3 : 2,
            ),
            borderRadius: BorderRadius.circular(CourierTheme.radius),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 28,
                color: selected ? CourierTheme.brand : CourierTheme.inkSoft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  reason.labelFor(strings.localeName),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
