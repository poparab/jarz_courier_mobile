import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/courier_theme.dart';
import '../../push/data/push_service.dart';
import '../data/models/courier_profile.dart';
import '../state/auth_notifier.dart';

/// Phone + PIN sign-in.
///
/// Two fields, one button, nothing else. No "remember me" (the session is always
/// remembered), no "forgot PIN" (only a manager can reset it), no social login.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _prefilled = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final auth = ref.watch(authNotifierProvider);

    // Prefill the phone number once: the courier types it every shift otherwise,
    // and a mistyped number is indistinguishable from a wrong PIN.
    final lastPhone = ref.watch(lastPhoneProvider).valueOrNull;
    if (!_prefilled && lastPhone != null && lastPhone.isNotEmpty) {
      _phoneController.text = lastPhone;
      _prefilled = true;
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 32),
                Icon(
                  Icons.delivery_dining,
                  size: 88,
                  color: CourierTheme.brand,
                ),
                const SizedBox(height: 16),
                Text(
                  strings.appTitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.displaySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  strings.loginSubtitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 32),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const <String>[AutofillHints.telephoneNumber],
                  // Force LTR for the number itself even in an RTL layout;
                  // an Arabic-direction phone field renders digits in a
                  // confusing order.
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 24, letterSpacing: 1.5),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-]')),
                    LengthLimitingTextInputFormatter(20),
                  ],
                  decoration: InputDecoration(
                    labelText: strings.loginPhoneLabel,
                    prefixIcon: const Icon(Icons.phone_android, size: 28),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? strings.loginPhoneRequired
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 24, letterSpacing: 6),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(12),
                  ],
                  decoration: InputDecoration(
                    labelText: strings.loginPinLabel,
                    prefixIcon: const Icon(Icons.lock_outline, size: 28),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? strings.loginPinRequired
                      : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                if (auth.failure != null) ...<Widget>[
                  const SizedBox(height: 20),
                  _FailureBanner(failure: auth.failure!),
                ],
                const SizedBox(height: 28),
                BigActionButton(
                  label: strings.loginButton,
                  icon: Icons.login,
                  busy: auth.busy,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    // Best effort: a missing FCM token must not block sign-in. The token is
    // refreshed on every launch anyway.
    final token = await ref.read(pushServiceProvider).currentToken();

    await ref.read(authNotifierProvider.notifier).signIn(
          phone: _phoneController.text,
          pin: _pinController.text,
          fcmToken: token,
        );
  }
}

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.failure});

  final AuthFailure failure;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;

    // Each kind gets its own sentence. The server's English `reason` is never
    // rendered — it goes to the log via ErrorReporter at the repository.
    final message = switch (failure.kind) {
      AuthFailureKind.badCredentials => strings.loginFailed,
      AuthFailureKind.notACourier => strings.loginNotACourier,
      AuthFailureKind.deviceBoundElsewhere => strings.loginDeviceBoundElsewhere,
      AuthFailureKind.offline => strings.commonErrorNoConnection,
      AuthFailureKind.unknown => strings.commonErrorGeneric,
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CourierTheme.danger.withValues(alpha: 0.10),
        border: Border.all(color: CourierTheme.danger, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.error_outline, color: CourierTheme.danger, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: CourierTheme.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
