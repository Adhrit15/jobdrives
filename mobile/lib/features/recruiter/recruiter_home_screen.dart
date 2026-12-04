import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';

class RecruiterHomeScreen extends ConsumerWidget {
  const RecruiterHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is SignedIn ? auth.user : null;
    final drives = ref.watch(recruiterDrivesProvider);
    final unread = ref.watch(inboxProvider).value?.unread ?? 0;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My drives'),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/recruiter/drives/new');
          ref.invalidate(recruiterDrivesProvider);
        },
        icon: const Icon(Icons.add),
        label: const Text('New drive'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(recruiterDrivesProvider.future),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  if (user?.companyName != null) Eyebrow(user!.companyName!),
                  if (user?.displayName != null) ...[
                    const SizedBox(height: 4),
                    Text(user!.displayName!, style: text.headlineSmall),
                  ],
                  const SizedBox(height: 16),
                  AsyncView<List<Drive>>(
                    value: drives,
                    loadingLabel: 'Loading your drives',
                    onRetry: () => ref.invalidate(recruiterDrivesProvider),
                    data: (list) => list.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Text(
                              'No drives yet. Tap "New drive" to post your first one.',
                              textAlign: TextAlign.center,
                              style: text.bodyLarge,
                            ),
                          )
                        : Column(
                            children: [
                              for (final d in list)
                                Card(
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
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
                                              DateTile(date: d.date),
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
                                          IconLine(
                                            icon: Icons.schedule,
                                            text: '${formatDate(d.date)} · report by ${formatTime(d.reportingTime)}',
                                          ),
                                          IconLine(
                                            icon: Icons.place_outlined,
                                            text: '${d.venueName}, ${d.venueCityName}',
                                          ),
                                          IconLine(
                                            icon: Icons.work_outline,
                                            text: d.roles.map((r) => '${r.name} (${r.openings})').join(' · '),
                                          ),
                                          const SizedBox(height: 8),
                                          SlotsBar(drive: d),
                                        ],
                                      ),
                                    ),
                                  ),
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
