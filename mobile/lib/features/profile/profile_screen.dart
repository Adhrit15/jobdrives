import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/form_page.dart';
import 'profile_api.dart';
import 'profile_form.dart';

/// The seeker's own profile: edit it, or delete the whole account.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _save(BuildContext context, WidgetRef ref, SeekerProfile profile) async {
    final saved = await ref.read(profileApiProvider).save(profile);
    final auth = ref.read(authControllerProvider);
    if (auth is SignedIn) {
      ref.read(authControllerProvider.notifier).updateUser(auth.user.withProfile(saved.fullName));
    }
    ref.invalidate(myProfileProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
    context.pop();
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(context: context, builder: (_) => const DeleteAccountDialog());
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(profileApiProvider).deleteAccount();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      return;
    }
    // The server has signed out every device; the router returns to the sign-in screen.
    await ref.read(authControllerProvider.notifier).forgetSession();
    messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(profileOptionsProvider);
    final profile = ref.watch(myProfileProvider);
    final both = switch ((options, profile)) {
      (AsyncData(value: final o), AsyncData(value: final p)) => AsyncValue.data((o, p)),
      (AsyncError(:final error, :final stackTrace), _) || (_, AsyncError(:final error, :final stackTrace)) =>
        AsyncValue<(ProfileOptions, SeekerProfile?)>.error(error, stackTrace),
      _ => const AsyncValue<(ProfileOptions, SeekerProfile?)>.loading(),
    };
    final scheme = Theme.of(context).colorScheme;

    return FormPage(
      title: 'Your profile',
      showBack: true,
      children: [
        SizedBox(
          height: both.hasValue ? null : 320,
          child: AsyncView<(ProfileOptions, SeekerProfile?)>(
            value: both,
            loadingLabel: 'Loading your profile',
            onRetry: () {
              ref.invalidate(profileOptionsProvider);
              ref.invalidate(myProfileProvider);
            },
            data: (d) => ProfileForm(
              options: d.$1,
              initial: d.$2,
              submitLabel: 'Save changes',
              onSave: (p) => _save(context, ref, p),
            ),
          ),
        ),
        const SizedBox(height: 40),
        const Divider(),
        const SizedBox(height: 16),
        Semantics(header: true, child: Text('Delete account', style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: 8),
        Text(
          'Removes your profile and signs you out everywhere. This cannot be undone.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: scheme.error,
            side: BorderSide(color: scheme.error),
          ),
          icon: const Icon(Icons.delete_forever),
          label: const Text('Delete my account'),
          onPressed: () => _delete(context, ref),
        ),
      ],
    );
  }
}

/// Asks the seeker to type DELETE, so a stray tap can't erase an account.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  static const confirmWord = 'DELETE';

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _ready => _typed.text.trim().toUpperCase() == DeleteAccountDialog.confirmWord;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Delete your account?'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your profile is erased now and you are signed out on every device. '
            'If you sign in again with the same number or email, you start a new, empty account.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _typed,
            decoration: const InputDecoration(labelText: 'Type ${DeleteAccountDialog.confirmWord} to confirm'),
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
            backgroundBuilder: (_, _, child) => child ?? const SizedBox.shrink(),
          ),
          onPressed: _ready ? () => Navigator.pop(context, true) : null,
          child: const Text('Delete'),
        ),
      ],
    );
  }
}
