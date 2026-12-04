import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/form_page.dart';

/// Second sign-in step. On success the router moves the user to their home screen.
class VerifyOtpScreen extends ConsumerStatefulWidget {
  const VerifyOtpScreen({super.key, required this.challenge});

  final OtpChallenge challenge;

  @override
  ConsumerState<VerifyOtpScreen> createState() => _VerifyOtpScreenState();
}

class _VerifyOtpScreenState extends ConsumerState<VerifyOtpScreen> {
  static const resendAfter = Duration(seconds: 30);

  final _code = TextEditingController();
  late OtpChallenge _challenge = widget.challenge;
  bool _busy = false;
  String? _error;
  String? _info;
  Timer? _timer;
  int _secondsLeft = resendAfter.inSeconds;

  @override
  void initState() {
    super.initState();
    _code.text = _challenge.demoCode ?? '';
    _startResendTimer();
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = resendAfter.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) t.cancel();
      setState(() => _secondsLeft--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).verifyOtp(_challenge.challengeId, code);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await ref.read(authControllerProvider.notifier).requestOtp(_challenge.destination);
      setState(() {
        _challenge = next;
        _code.text = next.demoCode ?? '';
        _info = 'We sent a new code.';
      });
      _startResendTimer();
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final where = _challenge.isEmail ? 'email' : 'mobile number';
    return FormPage(
      title: 'Enter code',
      showBack: true,
      children: [
        Text('Check your $where', style: text.headlineSmall),
        const SizedBox(height: 8),
        Text(
          'We sent a 6-digit code to ${_challenge.destination}. '
          'It expires in ${(_challenge.expiresInSeconds / 60).ceil()} minutes.',
          style: text.bodyLarge,
        ),
        if (_challenge.demoCode != null) ...[const SizedBox(height: 16), _DemoCode(code: _challenge.demoCode!)],
        const SizedBox(height: 24),
        TextField(
          controller: _code,
          autofocus: true,
          decoration: const InputDecoration(labelText: '6-digit code', counterText: ''),
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          maxLength: 6,
          textInputAction: TextInputAction.done,
          style: text.headlineSmall?.copyWith(letterSpacing: 8),
          onSubmitted: (_) => _verify(),
        ),
        if (_error != null) ...[const SizedBox(height: 16), ErrorBanner(_error!)],
        if (_info != null) ...[
          const SizedBox(height: 16),
          Semantics(liveRegion: true, child: Text(_info!, style: text.bodyMedium)),
        ],
        const SizedBox(height: 24),
        BusyButton(label: 'Verify and sign in', busy: _busy, onPressed: _verify),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _busy || _secondsLeft > 0 ? null : _resend,
          child: Text(_secondsLeft > 0 ? 'Resend code in ${_secondsLeft}s' : 'Resend code'),
        ),
      ],
    );
  }
}

/// Public demo only (D-68): the server returns the code instead of sending it.
class _DemoCode extends StatelessWidget {
  const _DemoCode({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Brand.ink, borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Eyebrow('Demo code', onDark: true),
                  const SizedBox(height: 4),
                  Text(
                    'This test portal shows the code here instead of sending it. We filled it in for you.',
                    style: text.bodySmall?.copyWith(color: Brand.onDarkMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Brand.lime, borderRadius: BorderRadius.circular(10)),
              child: Text(
                code,
                style: text.titleLarge?.copyWith(color: Brand.ink, letterSpacing: 3, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
