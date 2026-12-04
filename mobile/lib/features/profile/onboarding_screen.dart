import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/form_page.dart';
import 'profile_api.dart';
import 'profile_form.dart';

/// First thing a new seeker sees. Saving it unlocks the rest of the app (see authRedirect).
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(profileOptionsProvider);
    return FormPage(
      title: 'Set up your profile',
      children: [
        Text(
          'Recruiters use this to check that you meet each drive\'s criteria. '
          'You can add your CV later, before you enroll.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        SizedBox(
          // Loading and error states need a height inside the scrolling form page.
          height: options.hasValue ? null : 320,
          child: AsyncView<ProfileOptions>(
            value: options,
            loadingLabel: 'Loading the form',
            onRetry: () => ref.invalidate(profileOptionsProvider),
            data: (o) => ProfileForm(
              options: o,
              submitLabel: 'Save and continue',
              onSave: (profile) async {
                final saved = await ref.read(profileApiProvider).save(profile);
                final auth = ref.read(authControllerProvider);
                // The router moves on to the seeker home once the profile is complete.
                if (auth is SignedIn) {
                  ref.read(authControllerProvider.notifier).updateUser(auth.user.withProfile(saved.fullName));
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => ref.read(authControllerProvider.notifier).signOut(), child: const Text('Sign out')),
      ],
    );
  }
}
