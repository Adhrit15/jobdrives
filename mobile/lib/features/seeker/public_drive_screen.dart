import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/router/app_router.dart' show returnToDrive;
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../drives/drive_api.dart';
import '../drives/drive_info.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';

/// A drive opened from a shared link or QR code (D-78), readable before signing in. Signing in
/// (or creating an account) brings the candidate back to the same drive to enroll.
void _go(BuildContext context, String path, String driveId) {
  returnToDrive = driveId;
  context.go(path);
}

class PublicDriveScreen extends ConsumerWidget {
  const PublicDriveScreen({super.key, required this.driveId});

  final String driveId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(publicDriveProvider(driveId));
    final auth = ref.watch(authControllerProvider);
    final signedIn = auth is SignedIn;
    final drive = value.value;
    return Scaffold(
      appBar: AppBar(
        title: const BrandMark(size: 18),
        leading: IconButton(
          tooltip: 'All openings',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/drives'),
        ),
        actions: [
          if (!signedIn) TextButton(onPressed: () => _go(context, '/sign-in', driveId), child: const Text('Sign in')),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (drive != null) _EnrollBar(drive: drive, staff: auth is SignedIn && auth.user.isStaff),
          const CreditFooter(),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: AsyncView<Drive>(
              value: value,
              loadingLabel: 'Loading',
              onRetry: () => ref.invalidate(publicDriveProvider(driveId)),
              data: (d) => _Body(drive: d, signedIn: signedIn),
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.drive, required this.signedIn});

  final Drive drive;
  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final d = drive;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Eyebrow(d.companyName),
        const SizedBox(height: 4),
        Text(d.title, style: text.headlineSmall),
        const SizedBox(height: 8),
        if (d.isJob) PostingFacts(drive: d),
        if (!d.isJob) ...[
          IconLine(icon: Icons.event, text: formatDate(d.date)),
          IconLine(
            icon: Icons.schedule,
            text:
                'Report by ${formatTime(d.reportingTime)} · interviews ${formatTime(d.startTime)} – ${formatTime(d.endTime)} (India time)',
          ),
          IconLine(icon: Icons.place_outlined, text: '${d.venueName}\n${d.venueAddress}, ${d.venueCityName}'),
          const SizedBox(height: 12),
          SlotsBar(drive: d),
        ],
        const SizedBox(height: 16),
        DriveInfoSections(drive: d),
        SectionTitle(d.isJob ? 'About the job' : 'About the drive'),
        Text(d.description, style: text.bodyLarge),
        SectionTitle(d.isJob ? 'What they look for' : 'Roles'),
        for (final r in d.roles)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!d.isJob) ...[Text(r.name, style: text.titleMedium), const SizedBox(height: 2)],
                  Text(
                    [
                      '${r.openings} opening${r.openings == 1 ? '' : 's'}',
                      if (r.requiredSkills.isNotEmpty) r.requiredSkills.map((s) => s.name).join(', '),
                      if (d.isJob && r.minExperienceMonths > 0) '${r.minExperienceMonths} months experience',
                    ].join(' · '),
                    style: text.bodyMedium,
                  ),
                  if (!d.isJob && !signedIn && (d.isOpen || d.isFull)) ...[
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => _go(context, '/sign-up', d.id),
                      child: Text(d.isFull ? 'Join waitlist as ${r.name}' : 'Enroll as ${r.name}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (d.faqs.isNotEmpty) ...[
          const SectionTitle('Questions and answers'),
          for (final f in d.faqs)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(f.question, style: text.titleSmall),
              childrenPadding: const EdgeInsets.only(bottom: 12),
              expandedAlignment: Alignment.centerLeft,
              children: [Text(f.answer, style: text.bodyLarge)],
            ),
        ],
      ],
    );
  }
}

/// Always on screen: what a visitor does next. Enrolling needs an account, so a signed-out visitor
/// creates one (or signs in) and comes straight back to this drive to finish.
class _EnrollBar extends ConsumerWidget {
  const _EnrollBar({required this.drive, required this.staff});

  final Drive drive;
  final bool staff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final open = drive.isOpen || drive.isFull;
    final Widget child;
    if (staff) {
      child = Row(
        children: [
          const Icon(Icons.info_outline),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You\'re signed in as staff. Candidates see ${drive.isJob ? 'an Apply' : 'an Enroll'} button here.',
            ),
          ),
          TextButton(
            onPressed: () async {
              returnToDrive = drive.id;
              await ref.read(authControllerProvider.notifier).signOut();
            },
            child: const Text('Sign out'),
          ),
        ],
      );
    } else if (!open) {
      child = Text(
        drive.isJob ? 'This job is no longer taking applications.' : 'Enrolment for this drive is closed.',
        textAlign: TextAlign.center,
        style: text.titleSmall,
      );
    } else {
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => _go(context, '/sign-up', drive.id),
            icon: const Icon(Icons.how_to_reg),
            label: Text(
              drive.isJob
                  ? 'Apply for this job'
                  : drive.isFull
                  ? 'Join the waitlist'
                  : 'Enroll in this drive',
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Free. Takes a minute: create an account, add your details and CV, '
            '${drive.isJob ? 'and apply' : 'pick your role'}.',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
          TextButton(
            onPressed: () => _go(context, '/sign-in', drive.id),
            child: const Text('I already have an account'),
          ),
        ],
      );
    }
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: child),
          ),
        ),
      ),
    );
  }
}
