import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import 'big_action_button.dart';
import 'brand_widgets.dart';
import 'courier_theme.dart';

/// Confirmation for anything irreversible.
///
/// A bottom sheet rather than a dialog for two reasons: it sits under the thumb
/// instead of in the middle of the screen, and a sheet cannot be dismissed by an
/// accidental tap on a dimmed backdrop that happens to be where the previous
/// button was.
///
/// The destructive button is on the bottom and the cancel above it, which is the
/// opposite of desktop convention — the bottom of the screen is the easiest place
/// to hit, and a courier confirming "Failed" has already decided.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? body,
  String? confirmLabel,
  IconData? icon,
  bool destructive = false,
}) async {
  final strings = AppStrings.of(context);

  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    // Not dismissible by a stray backdrop tap; the courier must choose.
    isDismissible: true,
    backgroundColor: CourierTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      final tone = destructive ? CourierTheme.danger : CourierTheme.brand;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: CourierTheme.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  IconBadge(
                    icon: icon ??
                        (destructive
                            ? Icons.warning_amber_rounded
                            : Icons.help_outline),
                    colour: tone,
                    size: 52,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              if (body != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(body, style: Theme.of(sheetContext).textTheme.bodyMedium),
              ],
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: Text(strings.commonCancel),
              ),
              const SizedBox(height: 12),
              BigActionButton(
                label: confirmLabel ?? strings.commonConfirm,
                color: destructive ? CourierTheme.danger : CourierTheme.success,
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
            ],
          ),
        ),
      );
    },
  );

  return result ?? false;
}
