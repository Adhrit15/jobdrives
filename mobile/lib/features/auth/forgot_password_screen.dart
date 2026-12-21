import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_api.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/widgets/form_page.dart';
import 'sign_in_screen.dart';

/// Reset a forgotten password with an emailed code (D-71). Signs in when done.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  EmailCode? _sent;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_sent == null) {
        final sent = await ref.read(authApiProvider).forgotPassword(_email.text);
        setState(() => _sent = sent);
      } else {
        await ref.read(authControllerProvider.notifier).resetPassword(_sent!.challengeId, _code.text, _password.text);
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    return FormPage(
      title: 'Reset your password',
      showBack: true,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sent == null) ...[
                const Text("Enter your account's email. We'll send you a 6-digit code."),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  validator: SignInScreenValidators.email,
                ),
              ] else ...[
                Text('If ${sent.email} has an account, a code is on its way. Enter it with your new password.'),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _code,
                  decoration: const InputDecoration(labelText: '6-digit code'),
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  validator: (v) => (v ?? '').trim().length == 6 ? null : 'The code has 6 digits',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 10 characters'),
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => (v ?? '').length < 10 ? 'Use at least 10 characters' : null,
                ),
              ],
            ],
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
        const SizedBox(height: 16),
        BusyButton(label: sent == null ? 'Send code' : 'Set password and sign in', busy: _busy, onPressed: _go),
      ],
    );
  }
}
