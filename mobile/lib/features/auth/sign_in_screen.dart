import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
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

  void _useDemo(DemoAccount a) {
    if (a.password != null) {
      context.push('/staff-sign-in', extra: a);
    } else {
      _destination.text = a.email;
      _submit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = MediaQuery.paddingOf(context).top;
    // Short phones: a tighter hero, so the sign-in field is visible without scrolling.
    final compact = MediaQuery.sizeOf(context).height < 760;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            HeroBand(
              padding: EdgeInsets.fromLTRB(24, top + 20, 24, compact ? 24 : 36),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const BrandMark(),
                      SizedBox(height: compact ? 20 : 40),
                      const Eyebrow('Walk-in drives', onDark: true),
                      const SizedBox(height: 10),
                      Semantics(
                        header: true,
                        child: Text(
                          'Find and join job drives',
                          style: (compact ? text.headlineMedium : text.headlineLarge)?.copyWith(color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        compact ? 'Open drives near you, your profile match, and a seat in a minute.' : 'See every open drive near you, how well you match each role, and save your seat in a minute.',
                        style: text.bodyLarge?.copyWith(color: Brand.onDarkMuted, height: 1.4),
                      ),
                      if (!compact) const SizedBox(height: 20),
                      if (!compact)
                        const Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _HeroFact(icon: Icons.bolt_rounded, label: 'No passwords'),
                            _HeroFact(icon: Icons.insights_rounded, label: 'Profile match'),
                            _HeroFact(icon: Icons.event_seat_rounded, label: 'Live seats'),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Sign in', style: text.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        'We will send a 6-digit code to your mobile number or email.',
                        style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 20),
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
                      const SizedBox(height: 16),
                      BusyButton(label: 'Send code', busy: _busy, onPressed: _submit),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => context.push('/staff-sign-in'),
                        child: const Text('Recruiter or admin? Sign in with password'),
                      ),
                      if (AppConfig.demo) ...[
                        const SizedBox(height: 16),
                        DemoAccountsCard(
                          accounts: const [demoSeeker, demoRecruiter, demoAdmin],
                          note: 'Public test portal. Or type any email: your code appears on the next screen.',
                          onUse: _useDemo,
                        ),
                      ],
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
}

class _HeroFact extends StatelessWidget {
  const _HeroFact({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Brand.inkSoft,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Brand.inkLine),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Brand.lime),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ],
    ),
  );
}
