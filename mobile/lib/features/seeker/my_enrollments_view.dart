import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_view.dart';
import '../drives/drive_api.dart';
import '../drives/drive_info.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';

class MyEnrollmentsView extends ConsumerWidget {
  const MyEnrollmentsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(myEnrollmentsProvider);
    final text = Theme.of(context).textTheme;
    return AsyncView<List<MineEnrollment>>(
      value: value,
      loadingLabel: 'Loading your applications',
      onRetry: () => ref.invalidate(myEnrollmentsProvider),
      data: (list) => RefreshIndicator(
        onRefresh: () => ref.refresh(myEnrollmentsProvider.future),
        child: list.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 48),
                  Icon(Icons.event_available_outlined, size: 56, color: Theme.of(context).colorScheme.outline),
                  const SizedBox(height: 12),
                  Text(
                    "You haven't applied for a job or enrolled in a drive yet.",
                    textAlign: TextAlign.center,
                    style: text.bodyLarge,
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final e in list)
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () => context.push('/seeker/drives/${e.drive.id}'),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: Text(e.drive.title, style: text.titleMedium)),
                                  EnrollmentStatusPill(
                                    status: e.status,
                                    waitlistPosition: e.waitlistPosition,
                                    job: e.drive.isJob,
                                  ),
                                ],
                              ),
                              Text(
                                e.drive.isJob ? e.drive.companyName : '${e.drive.companyName} · ${e.roleName}',
                                style: text.bodyMedium,
                              ),
                              const SizedBox(height: 8),
                              PostingFacts(drive: e.drive, showSeats: false),
                              if (e.drive.isJob)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () => context.push('/seeker/enrollments/${e.id}/messages'),
                                    icon: const Icon(Icons.chat_bubble_outline),
                                    label: const Text('Messages'),
                                  ),
                                ),
                              if (e.result != null) ...[
                                const SizedBox(height: 10),
                                ResultCard(result: e.result!, note: e.resultNote, companyName: e.drive.companyName),
                              ] else if (!e.drive.isJob &&
                                  e.tokenNo != null &&
                                  (e.status == 'CONFIRMED' || e.status == 'PENDING')) ...[
                                const SizedBox(height: 10),
                                TokenBadge(tokenNo: e.tokenNo!, checkedIn: e.checkedIn),
                              ],
                              if (e.slot != null && (e.status == 'CONFIRMED' || e.status == 'PENDING')) ...[
                                const SizedBox(height: 10),
                                InterviewSlotCard(slot: e.slot!, pending: e.status == 'PENDING'),
                              ],
                              if (e.reconfirmationDue) ...[
                                const SizedBox(height: 8),
                                const StatusPill(
                                  label: 'Please reconfirm your place',
                                  tone: PillTone.warn,
                                  icon: Icons.priority_high,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
