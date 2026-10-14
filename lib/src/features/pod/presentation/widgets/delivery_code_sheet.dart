import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/ui/big_action_button.dart';
import '../../../../core/ui/courier_theme.dart';
import '../../data/delivery_code.dart';

/// Asks the courier for the customer's 4-digit delivery code.
///
/// Resolves to the **normalised** code (ASCII digits, length 4), or null when the
/// courier dismisses the sheet. [error] is shown inline and is the server's own
/// message on a wrong code, because that message carries the attempts left —
/// the one fact the courier needs and the app cannot know.
Future<String?> showDeliveryCodeSheet(
  BuildContext context, {
  String? error,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DeliveryCodeSheet(error: error),
  );
}

/// The blocking message for `DeliveryCodeLocked`. Not dismissible by tapping
/// outside: the courier must read it, because the next step (ring the branch) is
/// not something the app can do for them.
Future<void> showDeliveryCodeLockedDialog(BuildContext context) {
  final strings = context.s;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.lock, size: 40, color: CourierTheme.danger),
      title: Text(strings.deliveryCodeLockedTitle),
      content: Text(
        strings.deliveryCodeLockedBody,
        style: const TextStyle(fontSize: 18),
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(strings.commonOk),
        ),
      ],
    ),
  );
}

class DeliveryCodeSheet extends StatefulWidget {
  const DeliveryCodeSheet({super.key, this.error});

  final String? error;

  @override
  State<DeliveryCodeSheet> createState() => _DeliveryCodeSheetState();
}

class _DeliveryCodeSheetState extends State<DeliveryCodeSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _complete => isCompleteDeliveryCode(_controller.text);

  void _submit() {
    if (!_complete) return;
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              strings.deliveryCodeTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              strings.deliveryCodeBody,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey<String>('deliveryCodeField'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                letterSpacing: 12,
              ),
              inputFormatters: const <TextInputFormatter>[
                DeliveryCodeInputFormatter(),
              ],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: strings.deliveryCodeLabel,
                errorText: widget.error,
                errorMaxLines: 3,
                prefixIcon: const Icon(Icons.pin, size: 28),
              ),
            ),
            const SizedBox(height: 16),
            BigActionButton(
              label: strings.deliveryCodeConfirm,
              icon: Icons.check_circle_outline,
              color: CourierTheme.success,
              onPressed: _complete ? _submit : null,
            ),
          ],
        ),
      ),
    );
  }
}
