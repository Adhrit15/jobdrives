import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_api.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/widgets/form_page.dart';

/// Confirms a new account's email with the 6-digit code we sent (D-71).
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.code});

  final EmailCode code;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  late EmailCode _challenge = widget.code;
  bool _busy = false;
  String? _error;
  String? _info;
  int _cooldown = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).verifyEmail(_challenge.challengeId, _code.text);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      final next = await ref.read(authApiProvider).resendVerification(_challenge.email);
      setState(() {
        _challenge = next;
        _info = 'We sent a new code.';
        _error = null;
      });
      _startCooldown();
    } catch (e) {
      setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FormPage(
      title: 'Confirm your email',
      showBack: true,
      children: [
        Text('Check your inbox', style: text.titleLarge),
        const SizedBox(height: 6),
        Text(
          'We sent a 6-digit code to ${_challenge.email}. It expires in 5 minutes. Check spam if you can\'t see it.',
        ),
        const SizedBox(height: 20),
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _code,
            decoration: const InputDecoration(labelText: '6-digit code'),
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            validator: (v) => (v ?? '').trim().length == 6 ? null : 'The code has 6 digits',
            onFieldSubmitted: (_) => _verify(),
          ),
        ),
        if (_info != null) ...[const SizedBox(height: 12), Text(_info!)],
        if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
        const SizedBox(height: 16),
        BusyButton(label: 'Confirm', busy: _busy, onPressed: _verify),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _cooldown > 0 ? null : _resend,
          child: Text(_cooldown > 0 ? 'Send a new code in ${_cooldown}s' : 'Send a new code'),
        ),
      ],
    );
  }
}
