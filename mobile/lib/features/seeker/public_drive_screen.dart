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
    final signedIn = ref.watch(authControllerProvider) is SignedIn;
    return Scaffold(
      appBar: AppBar(
        title: const BrandMark(size: 18),
        actions: [
          if (!signedIn) TextButton(onPressed: () => _go(context, '/sign-in', driveId), child: const Text('Sign in')),
        ],
      ),
      bottomNavigationBar: const CreditFooter(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: AsyncView<Drive>(
              value: value,
              loadingLabel: 'Loading the drive',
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
        IconLine(icon: Icons.event, text: formatDate(d.date)),
        IconLine(
          icon: Icons.schedule,
          text:
              'Report by ${formatTime(d.reportingTime)} · interviews ${formatTime(d.startTime)} – ${formatTime(d.endTime)} (India time)',
        ),
        IconLine(icon: Icons.place_outlined, text: '${d.venueName}\n${d.venueAddress}, ${d.venueCityName}'),
        const SizedBox(height: 12),
        SlotsBar(drive: d),
        const SizedBox(height: 16),
        if (!signedIn)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Want a place?', style: text.titleMedium),
                  const SizedBox(height: 4),
                  const Text(
                    'Create a free account, add your profile and CV, and see how well you match each role before you enroll.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => _go(context, '/sign-up', d.id),
                    child: const Text('Create account to enroll'),
                  ),
                  TextButton(
                    onPressed: () => _go(context, '/sign-in', d.id),
                    child: const Text('I already have an account'),
                  ),
                ],
              ),
            ),
          ),
        DriveInfoSections(drive: d),
        const SectionTitle('About the drive'),
        Text(d.description, style: text.bodyLarge),
        const SectionTitle('Roles'),
        for (final r in d.roles)
          Card(
            child: ListTile(
              title: Text(r.name),
              subtitle: Text(
                [
                  '${r.openings} opening${r.openings == 1 ? '' : 's'}',
                  if (r.requiredSkills.isNotEmpty) r.requiredSkills.map((s) => s.name).join(', '),
                ].join(' · '),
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
