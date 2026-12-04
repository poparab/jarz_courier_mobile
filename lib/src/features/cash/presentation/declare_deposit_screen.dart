import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_notifier.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
import '../../../core/ui/confirm_sheet.dart';
import '../../../core/ui/courier_theme.dart';
import '../../account/data/models/courier_statement.dart';
import '../../account/state/statement_notifier.dart';
import '../../pod/data/pod_capture_service.dart';
import '../../pod/presentation/widgets/proof_image.dart';

/// C6 — declare a cash hand-over.
///
/// This files a **claim**, not a payment. Nothing moves in the ledger until a
/// manager confirms it and `jarz_pos` posts the entry — and the screen says so, so
/// a courier does not walk away believing they are square.
class DeclareDepositScreen extends ConsumerStatefulWidget {
  const DeclareDepositScreen({super.key});

  @override
  ConsumerState<DeclareDepositScreen> createState() =>
      _DeclareDepositScreenState();
}

class _DeclareDepositScreenState extends ConsumerState<DeclareDepositScreen> {
  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();
  DepositMethod _method = DepositMethod.cash;
  CapturedFile? _photo;
  bool _busy = false;

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final statement = ref.watch(statementProvider).valueOrNull;

    return Scaffold(
      appBar: brandAppBar(title: Text(strings.cashDeclareDeposit)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            if (statement != null)
              Text(
                '${strings.cashExpectedTotal}: '
                '${formatMoney(strings, statement.expectedCash)}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                labelText: strings.cashAmountLabel,
                prefixIcon: const Icon(Icons.payments, size: 30),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              strings.cashMethodLabel,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            // Two big segments rather than a dropdown: the choice changes what the
            // reference field means, so it must be visible, not hidden behind a tap.
            Row(
              children: <Widget>[
                _MethodTile(
                  icon: Icons.payments,
                  label: strings.cashMethodCash,
                  selected: _method == DepositMethod.cash,
                  onTap: () => setState(() => _method = DepositMethod.cash),
                ),
                const SizedBox(width: 10),
                _MethodTile(
                  icon: Icons.smartphone,
                  label: strings.cashMethodInstapay,
                  selected: _method == DepositMethod.instapay,
                  onTap: () => setState(() => _method = DepositMethod.instapay),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _referenceController,
              decoration: InputDecoration(
                labelText: strings.cashReferenceLabel,
                hintText: _method == DepositMethod.instapay
                    ? strings.cashReferenceHintInstapay
                    : strings.cashReferenceHintCash,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '${strings.cashPhotoLabel} (${strings.commonOptional})',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (_photo != null) ...<Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(CourierTheme.radius),
                child: buildProofImage(
                  _photo!,
                  height: 180,
                  fallback: const SizedBox(
                    height: 180,
                    child: Center(child: Icon(Icons.broken_image, size: 48)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: _takePhoto,
              icon: const Icon(Icons.photo_camera, size: 28),
              label: Text(
                _photo == null ? strings.podTakePhoto : strings.podRetakePhoto,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: '${strings.stopNotes} (${strings.commonOptional})',
              ),
            ),
            const SizedBox(height: 28),
            BigActionButton(
              label: strings.cashDeclareSubmit,
              icon: Icons.send,
              busy: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            Text(
              strings.cashDeclaredPending,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _takePhoto() async {
    final captured = await ref.read(podCaptureServiceProvider).capturePhoto();
    if (!mounted || captured == null) return;
    setState(() => _photo = captured);
  }

  Future<void> _submit() async {
    final strings = context.s;
    final amount = double.tryParse(_amountController.text.trim());

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.cashAmountInvalid)),
      );
      return;
    }

    // Money leaving a courier's hands is irreversible from their side, so it is
    // confirmed — with the amount restated, because a mistyped extra zero is the
    // realistic error here.
    final confirmed = await confirmAction(
      context,
      title: strings.cashDeclareDeposit,
      body: '${formatMoney(strings, amount)} · '
          '${_method == DepositMethod.instapay ? strings.cashMethodInstapay : strings.cashMethodCash}',
      confirmLabel: strings.cashDeclareSubmit,
      icon: Icons.payments,
    );
    if (!confirmed) return;

    setState(() => _busy = true);
    final result = await ref.read(statementProvider.notifier).declareDeposit(
          amount: amount,
          method: _method,
          reference: _referenceController.text.trim(),
          notes: _notesController.text.trim(),
          photo: _photo,
        );

    if (!mounted) return;
    setState(() => _busy = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.sent ? strings.cashDeclaredPending : strings.commonSavedWillSend,
        ),
        backgroundColor: result.sent ? CourierTheme.success : CourierTheme.info,
      ),
    );
    context.pop();
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CourierTheme.radius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected
                ? CourierTheme.brand.withValues(alpha: 0.12)
                : CourierTheme.surface,
            border: Border.all(
              color: selected ? CourierTheme.brand : CourierTheme.border,
              width: selected ? 3 : 2,
            ),
            borderRadius: BorderRadius.circular(CourierTheme.radius),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: 32,
                color: selected ? CourierTheme.brand : CourierTheme.inkSoft,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: selected ? CourierTheme.brand : CourierTheme.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
