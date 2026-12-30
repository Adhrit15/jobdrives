import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/motion.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';
import '../share/share_site.dart';

class RecruiterHomeScreen extends ConsumerStatefulWidget {
  const RecruiterHomeScreen({super.key});

  @override
  ConsumerState<RecruiterHomeScreen> createState() => _RecruiterHomeScreenState();
}

class _RecruiterHomeScreenState extends ConsumerState<RecruiterHomeScreen> {
  PostingFilter _show = PostingFilter.all;

  Future<void> _post() async {
    final path = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.work_outline),
            title: const Text('Job opening'),
            subtitle: const Text('People apply with their CV. You read, chat and take it from there.'),
            onTap: () => Navigator.pop(c, '/recruiter/jobs/new'),
          ),
          ListTile(
            leading: const Icon(Icons.event),
            title: const Text('Walk-in drive'),
            subtitle: const Text('A day and a venue, with seats, interview times, check-in and results.'),
            onTap: () => Navigator.pop(c, '/recruiter/drives/new'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
    if (path == null || !mounted) return;
    await context.push(path);
    ref.invalidate(recruiterDrivesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is SignedIn ? auth.user : null;
    final drives = ref.watch(recruiterDrivesProvider);
    final unread = ref.watch(inboxProvider).value?.unread ?? 0;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jobs and drives'),
        actions: [
          IconButton(
            tooltip: unread > 0 ? '$unread unread alerts' : 'Alerts',
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_none),
            ),
            onPressed: () async {
              await context.push('/recruiter/alerts');
              ref.invalidate(inboxProvider);
            },
          ),
          IconButton(
            tooltip: 'Company and team',
            icon: const Icon(Icons.apartment_rounded),
            onPressed: () => context.push('/recruiter/company'),
          ),
          IconButton(
            tooltip: 'CV bank',
            icon: const Icon(Icons.manage_search),
            onPressed: () => context.push('/recruiter/cv-bank'),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) => switch (v) {
              'share' => showShareSite(context),
              'password' => context.push('/change-password'),
              'admin' => context.go('/admin'),
              _ => ref.read(authControllerProvider.notifier).signOut(),
            },
            itemBuilder: (_) => [
              if (user?.role == Role.admin) const PopupMenuItem(value: 'admin', child: Text('Admin console')),
              const PopupMenuItem(value: 'share', child: Text('Share JobDrives')),
              PopupMenuItem(
                value: 'password',
                child: Text(user?.hasPassword ?? true ? 'Change password' : 'Set a password'),
              ),
              const PopupMenuItem(value: 'signout', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _post,
        icon: const Icon(Icons.add),
        label: const Text('Post'),
      ),
      bottomNavigationBar: const CreditFooter(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(recruiterDrivesProvider.future),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  if (user?.companyName != null) Eyebrow(user!.companyName!),
                  if (user?.displayName != null) ...[
                    const SizedBox(height: 4),
                    GradientText(user!.displayName!, style: text.displaySmall),
                  ],
                  const SizedBox(height: 16),
                  AsyncView<List<Drive>>(
                    value: drives,
                    cards: true,
                    loadingLabel: 'Loading your jobs and drives',
                    onRetry: () => ref.invalidate(recruiterDrivesProvider),
                    data: (list) => list.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Text(
                              'Nothing posted yet. Tap "Post" to add a job opening or a walk-in drive.',
                              textAlign: TextAlign.center,
                              style: text.bodyLarge,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              PostingFilterChips(value: _show, onChanged: (f) => setState(() => _show = f)),
                              const SizedBox(height: 8),
                              CardColumns(
                                children: [
                                  for (final (i, d) in list.where(_show.accepts).indexed)
                                    Reveal(
                                      key: ValueKey(d.id),
                                      index: i,
                                      child: HoverCard(
                                        accent: d.isJob ? Brand.lime : Brand.aqua,
                                        onTap: () async {
                                          await context.push('/recruiter/drives/${d.id}');
                                          ref.invalidate(recruiterDrivesProvider);
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  PostingTile(drive: d),
                                                  const SizedBox(width: 14),
                                                  Expanded(child: Text(d.title, style: text.titleMedium)),
                                                  const SizedBox(width: 8),
                                                  StatusPill(
                                                    label: d.status == 'CLOSED' && d.closeReason == 'CAP_REACHED'
                                                        ? 'Full'
                                                        : statusLabel(d.status),
                                                    tone: d.isOpen
                                                        ? PillTone.good
                                                        : d.isDraft
                                                        ? PillTone.muted
                                                        : PillTone.warn,
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 12),
                                              PostingFacts(drive: d, showSeats: false),
                                              if (d.isJob)
                                                IconLine(
                                                  icon: Icons.people_outline,
                                                  text:
                                                      '${d.activeCount} active applicant${d.activeCount == 1 ? '' : 's'}',
                                                )
                                              else ...[
                                                IconLine(
                                                  icon: Icons.work_outline,
                                                  text: d.roles.map((r) => '${r.name} (${r.openings})').join(' · '),
                                                ),
                                                const SizedBox(height: 8),
                                                SlotsBar(drive: d),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
