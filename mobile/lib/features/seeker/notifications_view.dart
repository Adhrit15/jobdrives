import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/motion.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';

/// In-app notifications (the same events are pushed to the phone when push is set up, D-63).
class NotificationsView extends ConsumerStatefulWidget {
  const NotificationsView({super.key});

  @override
  ConsumerState<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends ConsumerState<NotificationsView> {
  @override
  void initState() {
    super.initState();
    // Opening the list marks everything read; the badge clears on the next refresh.
    Future.microtask(() async {
      try {
        await ref.read(notificationApiProvider).markAllRead();
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(inboxProvider);
    final auth = ref.watch(authControllerProvider);
    final seeker = auth is SignedIn && !auth.user.isStaff;
    return AsyncView<Inbox>(
      value: value,
      loadingLabel: 'Loading alerts',
      onRetry: () => ref.invalidate(inboxProvider),
      data: (inbox) => RefreshIndicator(
        onRefresh: () => ref.refresh(inboxProvider.future),
        child: inbox.items.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 48),
                  Icon(Icons.notifications_none, size: 56, color: Theme.of(context).colorScheme.outline),
                  const SizedBox(height: 12),
                  const Text('No alerts yet. Updates about your drives appear here.', textAlign: TextAlign.center),
                ],
              )
            : ListView.separated(
                itemCount: inbox.items.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final n = inbox.items[i];
                  return ListTile(
                    leading: Icon(_icon(n.kind), color: n.read ? null : Theme.of(context).colorScheme.primary),
                    title: Text(n.title, style: n.read ? null : const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${n.body}\n${formatWhen(n.createdAt)}'),
                    isThreeLine: true,
                    onTap: n.kind == 'JOIN_REQUEST' && !seeker
                        ? () => context.push('/recruiter/company')
                        : n.driveId == null
                        ? null
                        : () {
                            if (seeker) {
                              context.push(
                                n.kind == 'THREAD_MESSAGE' && n.enrollmentId != null
                                    ? '/seeker/enrollments/${n.enrollmentId}/messages'
                                    : '/seeker/drives/${n.driveId}',
                              );
                            } else {
                              context.push(
                                n.kind == 'THREAD_MESSAGE' && n.enrollmentId != null
                                    ? '/recruiter/enrollments/${n.enrollmentId}/messages'
                                    : '/recruiter/drives/${n.driveId}',
                              );
                            }
                          },
                  );
                },
              ),
      ),
    );
  }

  static IconData _icon(String kind) => switch (kind) {
    'APPLICATION_FORWARD' ||
    'ENROLLMENT_CONFIRMED' ||
    'ENROLLMENT_APPROVED' ||
    'WAITLIST_PROMOTED' => Icons.check_circle_outline,
    'APPLICATION_DECLINED' || 'ENROLLMENT_REJECTED' || 'PLACE_RELEASED' => Icons.cancel_outlined,
    'APPLICATION_SENT' => Icons.send_outlined,
    'NEW_APPLICATION' => Icons.person_add_alt_1_outlined,
    'ANNOUNCEMENT' => Icons.campaign_outlined,
    'THREAD_MESSAGE' => Icons.chat_bubble_outline,
    'RECONFIRM_REQUEST' => Icons.priority_high,
    'SLOT_ASSIGNED' || 'SLOT_CHANGED' => Icons.schedule,
    'RESULT_SELECTED' => Icons.celebration_outlined,
    'RESULT_ON_HOLD' => Icons.hourglass_bottom_rounded,
    'RESULT_NOT_SELECTED' => Icons.info_outline,
    'JOIN_REQUEST' || 'COMPANY_REQUEST' => Icons.person_add_alt_1_outlined,
    'MEMBERSHIP_APPROVED' || 'COMPANY_APPROVED' => Icons.verified_outlined,
    'MEMBERSHIP_REJECTED' || 'COMPANY_REJECTED' => Icons.block_outlined,
    _ => Icons.notifications_none,
  };
}

/// Full-screen alerts for recruiters (seekers have them as a tab).
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Alerts')),
    body: const SafeArea(child: PageWidth(max: 760, child: NotificationsView())),
  );
}
