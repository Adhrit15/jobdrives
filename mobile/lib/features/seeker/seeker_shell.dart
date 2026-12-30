import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/motion.dart';
import '../cv/cv_card.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../profile/profile_api.dart';
import '../share/share_site.dart';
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

  /// How often alerts are checked while the app is open, so a changed interview time shows up
  /// without a push notification (D-70).
  static const alertCheck = Duration(seconds: 45);

  Timer? _poll;

  /// Alerts already seen in this session; null until the first load, which only records them.
  Set<String>? _seen;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(alertCheck, (_) => ref.invalidate(inboxProvider));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// A new slot alert: refresh what shows the slot and put the news on screen at once.
  void _onInbox(Inbox inbox) {
    final seen = _seen;
    _seen = {...?seen, for (final n in inbox.items) n.id};
    if (seen == null) return;
    final fresh = [
      for (final n in inbox.items)
        if (!seen.contains(n.id) && !n.read && (n.kind == 'SLOT_CHANGED' || n.kind == 'SLOT_ASSIGNED')) n,
    ];
    if (fresh.isEmpty) return;
    ref.invalidate(myEnrollmentsProvider);
    for (final n in fresh) {
      if (n.driveId != null) ref.invalidate(seekerDriveProvider(n.driveId!));
    }
    final n = fresh.first;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${n.title}: ${n.body}'),
          duration: const Duration(seconds: 8),
          action: n.driveId == null
              ? null
              : SnackBarAction(label: 'View', onPressed: () => context.push('/seeker/drives/${n.driveId}')),
        ),
      );
  }

  static const _titles = ['Jobs and drives', 'Your applications', 'Alerts', 'Your profile'];

  @override
  Widget build(BuildContext context) {
    ref.listen(inboxProvider, (_, next) {
      if (next.hasValue) _onInbox(next.requireValue);
    });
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
        child: FadeAboveDock(
          child: PageWidth(
            max: _tab == 0 ? 1080 : 760,
            child: switch (_tab) {
              0 => const BrowseView(),
              1 => const MyEnrollmentsView(),
              2 => const NotificationsView(),
              _ => const ProfileTab(),
            },
          ),
        ),
      ),
      // The bar has a fixed height; very large text would overflow it, so its labels stop growing at 1.4x.
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: GlassDock(
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.work_outline),
                selectedIcon: Icon(Icons.work),
                label: 'Openings',
              ),
              const NavigationDestination(
                icon: Icon(Icons.event_available_outlined),
                selectedIcon: Icon(Icons.event_available),
                label: 'Applied',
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
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.password),
                title: Text(user?.hasPassword ?? true ? 'Change password' : 'Set a password'),
                onTap: () => context.push('/change-password'),
              ),
              ListTile(
                leading: const Icon(Icons.qr_code_2_rounded),
                title: const Text('Share JobDrives with friends'),
                onTap: () => showShareSite(context),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy notice'),
                onTap: () => context.push('/privacy'),
              ),
              ListTile(
                leading: const Icon(Icons.gavel_outlined),
                title: const Text('Terms of use'),
                onTap: () => context.push('/terms'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Center(child: BuiltByCredit()),
      ],
    );
  }
}
