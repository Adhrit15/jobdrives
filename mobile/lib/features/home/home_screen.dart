import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';

/// Placeholder landing page for seekers and recruiters. Seeker onboarding (1.3) and recruiter
/// drives (1.5) replace the body.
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
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Signed in', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            if (user?.displayName != null) Text(user!.displayName!, style: Theme.of(context).textTheme.titleMedium),
            if (user?.companyName != null) Text(user!.companyName!, style: Theme.of(context).textTheme.bodyLarge),
            if (user != null) Text(user.displayIdentifier, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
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
