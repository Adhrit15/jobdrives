import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_api.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/form_page.dart';
import '../share/share_site.dart';
import 'google_button.dart';

/// Sign in or create an account (D-71): Google, or email and password. One screen for job
/// seekers and recruiters; a new account says which it is.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.startWithSignUp = false});

  final bool startWithSignUp;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

abstract final class SignInScreenValidators {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  static String? email(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'Enter your email';
    return _emailPattern.hasMatch(s) ? null : 'Enter a valid email address';
  }
}

enum AccountType {
  seeker('SEEKER', 'Find a job', Icons.badge_outlined),
  recruiter('RECRUITER', 'Hire for my company', Icons.apartment_rounded);

  const AccountType(this.api, this.label, this.icon);

  final String api;
  final String label;
  final IconData icon;
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _signUp = widget.startWithSignUp;
  AccountType _type = AccountType.seeker;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = ref.read(authControllerProvider.notifier);
    await _run(() async {
      if (_signUp) {
        final code = await auth.signUp(
          accountType: _type.api,
          name: _name.text,
          email: _email.text,
          password: _password.text,
        );
        if (code != null && mounted) context.push('/verify-email', extra: code);
        return;
      }
      try {
        await auth.login(_email.text, _password.text);
      } catch (e) {
        if (apiErrorCode(e) == 'EMAIL_NOT_VERIFIED') {
          final code = await ref.read(authApiProvider).resendVerification(_email.text);
          if (mounted) context.push('/verify-email', extra: code);
          return;
        }
        rethrow;
      }
    });
  }

  Future<void> _google(String idToken) async {
    final auth = ref.read(authControllerProvider.notifier);
    await _run(() async {
      try {
        await auth.google(idToken);
      } catch (e) {
        if (apiErrorCode(e) != 'ACCOUNT_TYPE_REQUIRED' || !mounted) rethrow;
        final type = await showDialog<AccountType>(context: context, builder: (_) => const _AccountTypeDialog());
        if (type == null) return;
        await auth.google(idToken, accountType: type.api);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    final compact = MediaQuery.sizeOf(context).height < 760;
    final config = ref.watch(siteConfigProvider).value ?? const SiteConfig();
    final google = config.googleClientId != null && GoogleSignInButton.supported;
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
                      Row(
                        children: [
                          const Expanded(child: BrandMark()),
                          IconButton(
                            tooltip: 'Share JobDrives',
                            color: Brand.lime,
                            icon: const Icon(Icons.qr_code_2_rounded),
                            onPressed: () => showShareSite(context),
                          ),
                        ],
                      ),
                      SizedBox(height: compact ? 20 : 36),
                      const Eyebrow('Jobs and walk-in drives', onDark: true),
                      const SizedBox(height: 10),
                      Semantics(
                        header: true,
                        child: Text(
                          'Jobs and walk-in drives, one place',
                          style: (compact ? text.headlineMedium : text.headlineLarge)?.copyWith(color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Candidates see how well they match, apply for jobs, book seats at drives and get their result. '
                        'Recruiters run the whole day: enrolment, slots, check-in, grading and results.',
                        style: text.bodyLarge?.copyWith(color: Brand.onDarkMuted, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Brand.lime,
                          side: const BorderSide(color: Brand.lime),
                        ),
                        onPressed: () => context.go('/drives'),
                        icon: const Icon(Icons.travel_explore),
                        label: const Text('Browse openings, no account needed'),
                      ),
                      const SizedBox(height: 10),
                      const BuiltByCredit(onDark: true),
                    ],
                  ),
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  child: Form(
                    key: _formKey,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(value: false, label: Text('Sign in')),
                              ButtonSegment(value: true, label: Text('Create account')),
                            ],
                            selected: {_signUp},
                            onSelectionChanged: (s) => setState(() {
                              _signUp = s.first;
                              _error = null;
                            }),
                          ),
                          const SizedBox(height: 20),
                          if (google) ...[
                            GoogleSignInButton(
                              clientId: config.googleClientId!,
                              onIdToken: _google,
                              onError: (e) => setState(() => _error = "Google sign-in didn't work. Try again."),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                const Expanded(child: Divider()),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  child: Text(
                                    'or with email',
                                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                                  ),
                                ),
                                const Expanded(child: Divider()),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (_signUp) ...[
                            Text("I'm here to", style: text.titleSmall),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                for (final t in AccountType.values) ...[
                                  Expanded(
                                    child: _TypeTile(
                                      type: t,
                                      selected: _type == t,
                                      onTap: () => setState(() => _type = t),
                                    ),
                                  ),
                                  if (t != AccountType.values.last) const SizedBox(width: 10),
                                ],
                              ],
                            ),
                            if (_type == AccountType.recruiter) ...[
                              const SizedBox(height: 8),
                              Text(
                                "Next you'll register your company or ask to join one. Its admin approves you.",
                                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _name,
                              decoration: const InputDecoration(labelText: 'Your name'),
                              textCapitalization: TextCapitalization.words,
                              autofillHints: const [AutofillHints.name],
                              inputFormatters: [LengthLimitingTextInputFormatter(80)],
                              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _email,
                            decoration: const InputDecoration(labelText: 'Email'),
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            inputFormatters: [LengthLimitingTextInputFormatter(254)],
                            validator: SignInScreenValidators.email,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _password,
                            obscureText: !_showPassword,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              helperText: _signUp ? 'At least 10 characters' : null,
                              suffixIcon: IconButton(
                                tooltip: _showPassword ? 'Hide password' : 'Show password',
                                icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                onPressed: () => setState(() => _showPassword = !_showPassword),
                              ),
                            ),
                            autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            validator: (v) {
                              final s = v ?? '';
                              if (s.isEmpty) return _signUp ? 'Choose a password' : 'Enter your password';
                              if (_signUp && s.length < 10) return 'Use at least 10 characters';
                              return null;
                            },
                          ),
                          if (!_signUp)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () => context.push('/forgot-password', extra: _email.text.trim()),
                                child: const Text('Forgot password?'),
                              ),
                            ),
                          if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
                          const SizedBox(height: 16),
                          BusyButton(label: _signUp ? 'Create account' : 'Sign in', busy: _busy, onPressed: _submit),
                          if (_signUp) ...[
                            const SizedBox(height: 12),
                            Text.rich(
                              TextSpan(
                                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                                children: [
                                  const TextSpan(text: 'By creating an account you agree to the '),
                                  WidgetSpan(child: _Link('Terms', '/terms')),
                                  const TextSpan(text: ' and the '),
                                  WidgetSpan(child: _Link('Privacy notice', '/privacy')),
                                  const TextSpan(text: '.'),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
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

class _Link extends StatelessWidget {
  const _Link(this.label, this.path);

  final String label;
  final String path;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push(path),
    child: Text(
      label,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(decoration: TextDecoration.underline, fontWeight: FontWeight.w700),
    ),
  );
}

class _TypeTile extends StatelessWidget {
  const _TypeTile({required this.type, required this.selected, required this.onTap});

  final AccountType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected ? Brand.ink : scheme.surfaceContainerHighest,
            border: Border.all(color: selected ? Brand.lime : scheme.outlineVariant, width: selected ? 2 : 1),
          ),
          child: Column(
            children: [
              Icon(type.icon, color: selected ? Brand.lime : scheme.onSurfaceVariant),
              const SizedBox(height: 6),
              Text(
                type.label,
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : scheme.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// First Google sign-in: is this person looking for work or hiring?
class _AccountTypeDialog extends StatelessWidget {
  const _AccountTypeDialog();

  @override
  Widget build(BuildContext context) => SimpleDialog(
    title: const Text('Welcome to JobDrives'),
    children: [
      const Padding(padding: EdgeInsets.fromLTRB(24, 0, 24, 8), child: Text('What brings you here?')),
      for (final t in AccountType.values)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, t),
          child: ListTile(leading: Icon(t.icon), title: Text(t.label)),
        ),
    ],
  );
}
