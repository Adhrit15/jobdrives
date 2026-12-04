import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/widgets/async_view.dart';
import '../cv/cv_card.dart';
import '../drives/drive_api.dart';
import '../profile/profile_api.dart';
import 'browse_view.dart';
import 'my_enrollments_view.dart';
import 'notifications_view.dart';

/// The seeker's home: drives, their enrollments, alerts and profile, one tap apart.
class SeekerShell extends ConsumerStatefulWidget {
  const SeekerShell({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<SeekerShell> createState() => _SeekerShellState();
}

class _SeekerShellState extends ConsumerState<SeekerShell> {
  late int _tab = widget.initialTab;

  static const _titles = ['Job drives', 'Enrolled', 'Alerts', 'Your profile'];

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(inboxProvider).value?.unread ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          if (_tab != 3)
            IconButton(
              tooltip: 'Your profile',
              icon: const Icon(Icons.account_circle),
              onPressed: () => context.push('/seeker/profile'),
            ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: switch (_tab) {
          0 => const BrowseView(),
          1 => const MyEnrollmentsView(),
          2 => const NotificationsView(),
          _ => const ProfileTab(),
        },
      ),
      // The bar has a fixed height; very large text would overflow it, so its labels stop growing at 1.4x.
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.work_outline),
              selectedIcon: Icon(Icons.work),
              label: 'Drives',
            ),
            const NavigationDestination(
              icon: Icon(Icons.event_available_outlined),
              selectedIcon: Icon(Icons.event_available),
              label: 'Enrolled',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text('$unread'),
                child: const Icon(Icons.notifications_none),
              ),
              selectedIcon: const Icon(Icons.notifications),
              label: 'Alerts',
              tooltip: unread > 0 ? '$unread unread alerts' : 'Alerts',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

/// Greeting, profile summary and CV.
class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is SignedIn ? auth.user : null;
    final name = user?.displayName;
    final profile = ref.watch(myProfileProvider);
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit profile'),
                        onPressed: () => context.push('/seeker/profile'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const CvCard(),
      ],
    );
  }
}
