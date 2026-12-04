import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/widgets/async_view.dart';
import '../cv/cv_card.dart';
import '../profile/profile_api.dart';

/// Landing page for seekers and recruiters. Drive browsing (1.6) and recruiter drives (1.5)
/// replace the placeholder parts of the body.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.role});

  final Role role;

  static String titleFor(Role role) => switch (role) {
        Role.seeker => 'Job drives',
        Role.recruiter => 'My drives',
        Role.admin => 'Admin',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is SignedIn ? auth.user : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(titleFor(role)),
        actions: [
          if (role == Role.seeker)
            IconButton(
              tooltip: 'Your profile',
              icon: const Icon(Icons.account_circle),
              onPressed: () => context.push('/seeker/profile'),
            ),
          if (role != Role.seeker)
            IconButton(
              tooltip: 'Change password',
              icon: const Icon(Icons.password),
              onPressed: () => context.push('/change-password'),
            ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: role == Role.seeker
            ? const _SeekerHome()
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text('Signed in', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  if (user?.displayName != null)
                    Text(user!.displayName!, style: Theme.of(context).textTheme.titleMedium),
                  if (user?.companyName != null)
                    Text(user!.companyName!, style: Theme.of(context).textTheme.bodyLarge),
                  if (user != null) Text(user.displayIdentifier, style: Theme.of(context).textTheme.bodyLarge),
                ],
              ),
      ),
    );
  }
}

class _SeekerHome extends ConsumerWidget {
  const _SeekerHome();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is SignedIn ? auth.user : null;
    final name = user?.displayName;
    final profile = ref.watch(myProfileProvider);
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(name == null ? 'Welcome' : 'Hello, ${name.split(' ').first}', style: text.headlineSmall),
        if (user != null) Text('Signed in as ${user.displayIdentifier}', style: text.bodyMedium),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: AsyncView<SeekerProfile?>(
              value: profile,
              loadingLabel: 'Loading your profile',
              onRetry: () => ref.invalidate(myProfileProvider),
              data: (p) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text('Your profile', style: text.titleMedium)),
                  const SizedBox(height: 8),
                  if (p != null) ...[
                    Text('${p.degreeLabel}, ${p.branchLabel}', style: text.bodyLarge),
                    Text('Passing year ${p.batchYear} · ${formatPercent(p.aggregatePct)}%', style: text.bodyLarge),
                    Text(p.cityLabel, style: text.bodyLarge),
                    Text(describeExperience(p.experienceMonths), style: text.bodyLarge),
                  ],
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit),
                      label: const Text('Edit profile'),
                      onPressed: () => context.push('/seeker/profile'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const CvCard(),
        const SizedBox(height: 24),
        Text('Job drives will be listed here soon.', style: text.bodyLarge),
      ],
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Semantics(label: 'Loading', liveRegion: true, child: const CircularProgressIndicator()),
      ),
    );
  }
}
