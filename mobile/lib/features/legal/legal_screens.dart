import 'package:material_ui/material_ui.dart';

import '../../core/widgets/brand.dart';

/// Plain-English privacy notice and terms (D-80). Linked from sign-up and the footer.
class LegalScreen extends StatelessWidget {
  const LegalScreen.privacy({super.key}) : privacy = true;

  const LegalScreen.terms({super.key}) : privacy = false;

  final bool privacy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sections = privacy ? _privacy : _terms;
    return Scaffold(
      appBar: AppBar(title: Text(privacy ? 'Privacy notice' : 'Terms of use')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              children: [
                Text(
                  'JobDrives is a product of $companyName ($companyUrl). Last updated December 2026.',
                  style: text.bodyMedium,
                ),
                for (final (title, body) in sections) ...[
                  const SizedBox(height: 20),
                  Text(title, style: text.titleMedium),
                  const SizedBox(height: 6),
                  Text(body, style: text.bodyMedium?.copyWith(height: 1.5)),
                ],
                const SizedBox(height: 28),
                const Center(child: BuiltByCredit()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _privacy = [
  (
    'What we collect',
    'Your name and email (or your Google account\'s name and email), the profile you fill in (education, '
        'city, experience, skills) and the CV you upload. For recruiters: your company and job title.',
  ),
  (
    'Why',
    'To show you jobs and drives you are eligible for and how well you match, to let you apply and enroll, and to send you '
        'notices about your enrollment, interview slot and result.',
  ),
  (
    'Who sees your CV',
    'Only recruiters of a company whose drive or job you apply to. When you apply, that company may keep a copy '
        'of your CV in its own records, including its Google Drive, and may find it later by keywords when '
        'it has a new opening. Companies are responsible for the copies they keep.',
  ),
  (
    'How we protect it',
    'Passwords and one-time codes are stored only as one-way hashes. CVs are private and open only '
        'through links that expire after five minutes; every CV view by a recruiter is recorded. CV files are '
        'kept in our database or in a private Google Drive that only JobDrives uses.',
  ),
  (
    'Your choices',
    'You can edit your profile, replace or delete your CV, withdraw from a drive or job, and delete your account '
        'at any time from your profile. Deleting your account removes your profile and CV from JobDrives.',
  ),
  ('Contact', 'Questions about your data: contact $companyName through $companyUrl.'),
];

const _terms = [
  (
    'Using JobDrives',
    'JobDrives lists jobs and walk-in recruitment drives posted by registered companies. Use it only for genuine job '
        'search and hiring. Don\'t create fake accounts, companies, jobs or drives.',
  ),
  (
    'Companies and recruiters',
    'A company is listed after the JobDrives team approves it. Recruiters join a company only with the '
        'approval of that company\'s admin. Companies are responsible for their drives, for how they treat '
        'candidates, and for the CVs they keep.',
  ),
  (
    'No fees for candidates',
    'Applying and enrolling are free. JobDrives never asks candidates for money; report any job or drive that does.',
  ),
  (
    'Availability',
    'We work to keep JobDrives running but cannot promise it is always available. Drive details come from '
        'the companies; check the drive page for the latest information before you travel.',
  ),
];
