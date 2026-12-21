import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/widgets/form_page.dart';

/// Staff set their own password. Forced after an admin-issued temporary password.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  static const minLength = 10;

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).changePassword(_current.text, _next.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed')));
      final auth = ref.read(authControllerProvider);
      // Forced changes arrive by redirect with nothing to go back to: continue to the home screen.
      if (context.canPop()) {
        context.pop();
      } else if (auth is SignedIn) {
        context.go(auth.user.role.homePath);
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final forced = auth is SignedIn && auth.user.mustChangePassword;
    // Accounts made with Google have no password until they set one (D-71).
    final first = auth is SignedIn && !auth.user.hasPassword;
    final text = Theme.of(context).textTheme;

    InputDecoration deco(String label, {String? helper}) => InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 3,
      suffixIcon: IconButton(
        tooltip: _obscure ? 'Show passwords' : 'Hide passwords',
        icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
        onPressed: () => setState(() => _obscure = !_obscure),
      ),
    );

    return FormPage(
      title: forced || first ? 'Set your password' : 'Change password',
      showBack: !forced,
      children: [
        Text(
          forced
              ? 'You signed in with a temporary password. Choose your own password to continue.'
              : first
              ? 'Add a password to also sign in with your email, not only with Google.'
              : 'Other devices will be signed out.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!first) ...[
                  TextFormField(
                    controller: _current,
                    obscureText: _obscure,
                    decoration: deco(forced ? 'Temporary password' : 'Current password'),
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.next,
                    validator: (v) => (v ?? '').isEmpty ? 'Enter your current password' : null,
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _next,
                  obscureText: _obscure,
                  decoration: deco(
                    'New password',
                    helper: 'At least ${ChangePasswordScreen.minLength} characters. A short phrase works well.',
                  ),
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  validator: (v) {
                    if ((v ?? '').length < ChangePasswordScreen.minLength) {
                      return 'Use at least ${ChangePasswordScreen.minLength} characters';
                    }
                    if (v == _current.text) return 'Choose a password different from the current one';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirm,
                  obscureText: _obscure,
                  decoration: deco('Confirm new password'),
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  validator: (v) => v == _next.text ? null : "The passwords don't match",
                  onFieldSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 16), ErrorBanner(_error!)],
        const SizedBox(height: 24),
        BusyButton(label: 'Save password', busy: _busy, onPressed: _submit),
        if (forced) ...[
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Sign out'),
          ),
        ],
      ],
    );
  }
}
