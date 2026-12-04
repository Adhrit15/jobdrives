import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/widgets/form_page.dart';

/// Candidate sign-in: mobile number or email, then a one-time code. No passwords.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _destination = TextEditingController();
  bool _busy = false;
  String? _error;

  static final _mobile = RegExp(r'^(\+91|91|0)?[6-9]\d{9}$');
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  /// Mirrors the server's rules closely enough to catch typos before a round trip.
  static String? validateDestination(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Enter your mobile number or email';
    if (v.contains('@')) return _email.hasMatch(v) ? null : 'Enter a valid email address';
    final digits = v.replaceAll(RegExp(r'[\s\-()]'), '');
    if (digits.startsWith('+') && !digits.startsWith('+91')) {
      return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(digits) ? null : 'Enter a valid mobile number';
    }
    return _mobile.hasMatch(digits) ? null : 'Enter a valid 10-digit mobile number';
  }

  @override
  void dispose() {
    _destination.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await ref.read(authControllerProvider.notifier).requestOtp(_destination.text);
      if (mounted) context.push('/sign-in/verify', extra: challenge);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FormPage(
      title: 'Sign in',
      children: [
        Text('Find and join job drives', style: text.headlineSmall),
        const SizedBox(height: 8),
        Text('We will send a 6-digit code to your mobile number or email.', style: text.bodyLarge),
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: TextFormField(
              controller: _destination,
              decoration: const InputDecoration(
                labelText: 'Mobile number or email',
                hintText: '98765 43210',
              ),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.telephoneNumber, AutofillHints.email],
              textInputAction: TextInputAction.send,
              inputFormatters: [LengthLimitingTextInputFormatter(254)],
              validator: validateDestination,
              onFieldSubmitted: (_) => _submit(),
            ),
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 16), ErrorBanner(_error!)],
        const SizedBox(height: 24),
        BusyButton(label: 'Send code', busy: _busy, onPressed: _submit),
        const SizedBox(height: 32),
        TextButton(
          onPressed: () => context.push('/staff-sign-in'),
          child: const Text('Recruiter or admin? Sign in with password'),
        ),
      ],
    );
  }
}
