import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/ui/big_action_button.dart';
import '../../../core/ui/brand_widgets.dart';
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
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          children: <Widget>[
            // The brand backdrop: plum-to-berry, rounded into the page.
            Container(
              height: 340,
              decoration: const BoxDecoration(
                gradient: CourierBrand.headerGradient,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(36)),
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Center(child: JarzLogo(size: 104)),
                      const SizedBox(height: 18),
                      Text(
                        strings.appTitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(color: Colors.white, fontSize: 34),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        strings.loginSubtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xE6FFFFFF),
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 28),
                      SectionCard(
                        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            TextFormField(
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              autofillHints: const <String>[
                                AutofillHints.telephoneNumber,
                              ],
                              // Force LTR for the number itself even in an RTL
                              // layout; an Arabic-direction phone field renders
                              // digits in a confusing order.
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 24,
                                letterSpacing: 1.5,
                                fontWeight: FontWeight.w700,
                              ),
                              inputFormatters: <TextInputFormatter>[
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9+\s\-]'),
                                ),
                                LengthLimitingTextInputFormatter(20),
                              ],
                              decoration: InputDecoration(
                                labelText: strings.loginPhoneLabel,
                                prefixIcon:
                                    const Icon(Icons.phone_android, size: 28),
                              ),
                              validator: (value) =>
                                  (value == null || value.trim().isEmpty)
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
                              style: const TextStyle(
                                fontSize: 24,
                                letterSpacing: 6,
                              ),
                              inputFormatters: <TextInputFormatter>[
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(12),
                              ],
                              decoration: InputDecoration(
                                labelText: strings.loginPinLabel,
                                prefixIcon:
                                    const Icon(Icons.lock_outline, size: 28),
                              ),
                              validator: (value) =>
                                  (value == null || value.trim().isEmpty)
                                      ? strings.loginPinRequired
                                      : null,
                              onFieldSubmitted: (_) => _submit(),
                            ),
                            if (auth.failure != null) ...<Widget>[
                              const SizedBox(height: 18),
                              _FailureBanner(failure: auth.failure!),
                            ],
                            const SizedBox(height: 24),
                            BigActionButton(
                              label: strings.loginButton,
                              icon: Icons.login,
                              busy: auth.busy,
                              onPressed: _submit,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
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

    return InfoBanner(
      tone: CourierTheme.danger,
      icon: Icons.error_outline,
      text: message,
    );
  }
}
