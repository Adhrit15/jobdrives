import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/motion.dart';
import '../drives/drive_api.dart';
import '../drives/drive_info.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';

/// Everything a seeker needs before turning up: roles, eligibility, match, FAQs, and their place.
class DriveDetailScreen extends ConsumerWidget {
  const DriveDetailScreen({super.key, required this.driveId});

  final String driveId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(seekerDriveProvider(driveId));
    return Scaffold(
      appBar: AppBar(title: Text(value.value?.drive.companyName ?? 'Opening')),
      body: SafeArea(
        child: PageWidth(
          max: 760,
          child: AsyncView<SeekerDrive>(
            value: value,
            loadingLabel: 'Loading',
            onRetry: () => ref.invalidate(seekerDriveProvider(driveId)),
            data: (item) => RefreshIndicator(
              onRefresh: () => ref.refresh(seekerDriveProvider(driveId).future),
              child: _Body(item: item),
            ),
          ),
        ),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.item});

  final SeekerDrive item;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  String? _busyRole;

  SeekerDrive get item => widget.item;
  Drive get d => item.drive;
  bool get hasCv => item.fits.any((f) => f.match != null);

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  void _refreshAll() {
    ref.invalidate(seekerDriveProvider(d.id));
    ref.invalidate(browseProvider);
    ref.invalidate(myEnrollmentsProvider);
    ref.invalidate(inboxProvider);
  }

  Future<void> _enroll(DriveRole role, {required bool waitlist}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          d.isJob
              ? 'Apply for ${d.title}?'
              : waitlist
              ? 'Join the waitlist?'
              : 'Enroll as ${role.name}?',
        ),
        content: Text(
          d.isJob
              ? 'Your profile and CV will be shared with ${d.companyName}, who may keep a copy of your CV for '
                    'future openings. You can chat with the recruiter once you have applied.'
              : waitlist
              ? "All slots are taken. If someone drops out, you'll be moved up automatically and notified."
              : 'Report by ${formatTime(d.reportingTime)} on ${formatDate(d.date)} at ${d.venueName}. '
                    'Your profile and CV will be shared with ${d.companyName}, who may keep a copy of your CV '
                    'for future openings.'
                    '${d.manualApproval ? ' The recruiter will review your enrollment.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              d.isJob
                  ? 'Apply'
                  : waitlist
                  ? 'Join waitlist'
                  : 'Enroll',
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busyRole = role.id);
    try {
      final api = ref.read(seekerDriveApiProvider);
      final result = waitlist ? await api.joinWaitlist(d.id, role.id) : await api.enroll(d.id, role.id);
      _say(switch (result.myEnrollment?.status) {
        'CONFIRMED' => "You're enrolled. See you on ${formatDate(d.date)}!",
        'PENDING' when d.isJob => 'Application sent. You can message the recruiter now.',
        'PENDING' => 'Enrollment sent. The recruiter will review it.',
        'WAITLISTED' => "You're on the waitlist.",
        _ => 'Done',
      });
      _refreshAll();
    } catch (e) {
      final code = apiErrorCode(e);
      _say(code == 'DRIVE_FULL' ? 'All slots were just taken. You can join the waitlist.' : friendlyError(e));
      _refreshAll();
    } finally {
      if (mounted) setState(() => _busyRole = null);
    }
  }

  Future<void> _withdraw(MyEnrollment me) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(d.isJob ? 'Withdraw your application?' : 'Give up your place?'),
        content: Text(
          d.isJob
              ? 'The recruiter will see that you withdrew. You can apply again while the job is open.'
              : 'Your place goes to the next person on the waitlist. You can enroll again only if slots are free.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(d.isJob ? 'Keep it' : 'Keep my place')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(seekerDriveApiProvider).withdraw(me.id);
      _say('You have withdrawn');
      _refreshAll();
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  Future<void> _reconfirm(MyEnrollment me) async {
    try {
      await ref.read(seekerDriveApiProvider).reconfirm(me.id);
      _say("Thanks! Your place is kept.");
      _refreshAll();
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final me = item.myEnrollment;
    // A declined job application is final, so it offers no second Apply.
    final active = me != null && (me.isActive || (d.isJob && me.status == 'REJECTED'));
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text(d.title, style: text.headlineSmall),
        const SizedBox(height: 8),
        if (d.isJob) PostingFacts(drive: d),
        if (!d.isJob) ...[
          IconLine(icon: Icons.event, text: formatDate(d.date)),
          IconLine(
            icon: Icons.schedule,
            text:
                'Report by ${formatTime(d.reportingTime)} · interviews ${formatTime(d.startTime)} – '
                '${formatTime(d.endTime)} (India time)',
          ),
          IconLine(icon: Icons.place_outlined, text: '${d.venueName}\n${d.venueAddress}, ${d.venueCityName}'),
          if (d.manualApproval)
            const IconLine(icon: Icons.how_to_reg_outlined, text: 'The recruiter reviews each enrollment'),
          const SizedBox(height: 12),
          SlotsBar(drive: d),
        ],
        if (me != null) ...[
          const SizedBox(height: 16),
          if (me.result != null) ResultCard(result: me.result!, note: me.resultNote, companyName: d.companyName),
          _MyPlace(
            me: me,
            job: d.isJob,
            onWithdraw: me.isActive ? () => _withdraw(me) : null,
            onReconfirm: me.reconfirmationDue ? () => _reconfirm(me) : null,
            onMessages: () => context.push('/seeker/enrollments/${me.id}/messages'),
          ),
          _Announcements(driveId: d.id),
        ],
        const SizedBox(height: 12),
        DriveInfoSections(drive: d),
        SectionTitle(d.isJob ? 'About the job' : 'About the drive'),
        Text(d.description, style: text.bodyLarge),
        SectionTitle(d.isJob ? 'What they look for' : 'Roles', key: _rolesKey),
        if (!hasCv)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Upload your CV to see your profile match and to ${d.isJob ? 'apply' : 'enroll'}.',
              style: text.bodyMedium,
            ),
          ),
        for (final r in d.roles)
          _RoleCard(job: d.isJob, role: r, fit: item.fit(r.id), busy: _busyRole == r.id, action: _actionFor(r, active)),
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
    final bar = active || !(d.isOpen || d.isFull) ? null : _enrollBar(context);
    if (bar == null) return list;
    return Column(
      children: [
        Expanded(child: list),
        bar,
      ],
    );
  }

  final _rolesKey = GlobalKey();

  /// Kept on screen until the candidate has a place: the next step, without scrolling for it.
  Widget _enrollBar(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final actions = [for (final r in d.roles) ?_actionFor(r, false)];
    final Widget child;
    if (actions.isEmpty) {
      child = Text(
        d.isJob
            ? 'You don\'t meet this job\'s requirements. See above for why.'
            : 'You don\'t meet this drive\'s requirements. See each role below for why.',
        textAlign: TextAlign.center,
        style: text.bodyMedium,
      );
    } else if (actions.length == 1) {
      child = SizedBox(height: 52, width: double.infinity, child: actions.single);
    } else {
      child = SizedBox(
        height: 52,
        child: FilledButton.icon(
          onPressed: () =>
              Scrollable.ensureVisible(_rolesKey.currentContext!, duration: const Duration(milliseconds: 300)),
          icon: const Icon(Icons.how_to_reg),
          label: Text(hasCv ? 'Choose a role to enroll' : 'Upload your CV, then choose a role'),
        ),
      );
    }
    return Material(
      color: scheme.surfaceContainer,
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: child),
    );
  }

  Widget? _actionFor(DriveRole r, bool alreadyActive) {
    final fit = item.fit(r.id);
    if (alreadyActive || fit == null || !fit.eligible) return null;
    if (!hasCv) {
      return OutlinedButton.icon(
        onPressed: () async {
          await context.push('/seeker/cv');
          ref.invalidate(seekerDriveProvider(d.id));
        },
        icon: const Icon(Icons.upload_file),
        label: Text(d.isJob ? 'Upload CV to apply' : 'Upload CV to enroll'),
      );
    }
    if (d.isFull) {
      return OutlinedButton(
        onPressed: _busyRole == null ? () => _enroll(r, waitlist: true) : null,
        child: const Text('Join waitlist'),
      );
    }
    if (!d.isOpen) return null;
    return FilledButton(
      onPressed: _busyRole == null ? () => _enroll(r, waitlist: false) : null,
      child: Text(d.isJob ? 'Apply for this job' : 'Enroll as ${r.name}'),
    );
  }
}

class _MyPlace extends StatelessWidget {
  const _MyPlace({
    required this.job,
    required this.me,
    required this.onWithdraw,
    required this.onReconfirm,
    required this.onMessages,
  });

  final bool job;
  final MyEnrollment me;
  final VoidCallback? onWithdraw;
  final VoidCallback? onReconfirm;
  final VoidCallback onMessages;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final help = switch (me.status) {
      'CONFIRMED' when job => 'The recruiter is taking you forward and will contact you. Keep an eye on your messages.',
      'PENDING' when job => 'Your application is with the recruiter. Message them if you have a question.',
      'REJECTED' when job => "The recruiter isn't taking your application further this time.",
      _ when job => 'You withdrew this application.',
      'CONFIRMED' => 'Your place is confirmed. Bring your CV and a photo ID, and show your token at the desk.',
      'PENDING' => "The recruiter hasn't reviewed your enrollment yet. Your place is held meanwhile.",
      'WAITLISTED' => "You'll be moved up automatically if someone drops out.",
      'REJECTED' => "The recruiter didn't accept this enrollment.",
      _ => 'You withdrew from this drive.',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(job ? 'Your application' : 'Your place · ${me.roleName}', style: text.titleMedium),
                ),
                EnrollmentStatusPill(status: me.status, waitlistPosition: me.waitlistPosition, job: job),
              ],
            ),
            const SizedBox(height: 8),
            Text(help, style: text.bodyMedium),
            if (!job && me.tokenNo != null && (me.status == 'CONFIRMED' || me.status == 'PENDING')) ...[
              const SizedBox(height: 12),
              TokenBadge(tokenNo: me.tokenNo!, checkedIn: me.checkedIn),
            ],
            if (me.slot != null && (me.status == 'CONFIRMED' || me.status == 'PENDING')) ...[
              const SizedBox(height: 12),
              InterviewSlotCard(slot: me.slot!, pending: me.status == 'PENDING'),
            ],
            if (onReconfirm != null) ...[
              const SizedBox(height: 12),
              Text(
                'Are you still coming? Reconfirm, or your place will go to the waitlist.',
                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: onReconfirm,
                icon: const Icon(Icons.check),
                label: const Text("Yes, I'm coming"),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onMessages,
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: Text(job ? 'Message the recruiter' : 'Ask the recruiter'),
                ),
                if (onWithdraw != null) TextButton(onPressed: onWithdraw, child: const Text('Withdraw')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Announcements extends ConsumerWidget {
  const _Announcements({required this.driveId});

  final String driveId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(seekerAnnouncementsProvider(driveId)).value ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Announcements'),
        for (final a in list)
          Card(
            color: Theme.of(context).colorScheme.tertiaryContainer,
            child: ListTile(
              leading: const Icon(Icons.campaign_outlined),
              title: Text(a.body, style: text.bodyLarge),
              subtitle: Text(formatWhen(a.createdAt)),
            ),
          ),
      ],
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.job, required this.role, required this.fit, required this.busy, required this.action});

  final bool job;
  final DriveRole role;
  final RoleFit? fit;
  final bool busy;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final m = fit?.match;
    final rules = <String>[
      if (role.degrees.isNotEmpty) role.degrees.map((x) => x.name).join(', '),
      if (role.branches.isNotEmpty) role.branches.map((x) => x.name).join(', '),
      if (role.batchYears.isNotEmpty) 'Batch ${role.batchYears.join(', ')}',
      if (role.minPct != null) 'Min ${formatPct(role.minPct!)}%',
      if (role.minExperienceMonths > 0) 'Min ${role.minExperienceMonths} months experience',
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!job) Text(role.name, style: text.titleMedium),
                      Text('${role.openings} opening${role.openings == 1 ? '' : 's'}', style: text.bodyMedium),
                    ],
                  ),
                ),
                if (m != null && fit!.eligible) ...[
                  Column(
                    children: [
                      ScoreBadge(score: m.score),
                      Text('profile match', style: text.labelSmall),
                    ],
                  ),
                ],
              ],
            ),
            if (role.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(role.description, style: text.bodyMedium),
            ],
            const SizedBox(height: 8),
            Text(rules.isEmpty ? 'Open to all graduates' : 'Eligibility: ${rules.join(' · ')}', style: text.bodySmall),
            if (fit != null && !fit!.eligible) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job ? "You can't apply for this job" : "You can't enroll in this role",
                        style: text.titleSmall?.copyWith(color: Theme.of(context).colorScheme.onErrorContainer),
                      ),
                      for (final r in fit!.reasons)
                        Text(
                          '• $r',
                          style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onErrorContainer),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            if (m != null) ...[
              const SizedBox(height: 12),
              if (m.matchedSkills.isNotEmpty) ...[
                Text('You have', style: text.labelLarge),
                const SizedBox(height: 4),
                SkillChips(skills: m.matchedSkills, tone: PillTone.good, icon: Icons.check),
                const SizedBox(height: 8),
              ],
              if (m.missingRequired.isNotEmpty || m.missingPreferred.isNotEmpty) ...[
                Text('Missing', style: text.labelLarge),
                const SizedBox(height: 4),
                SkillChips(skills: [...m.missingRequired, ...m.missingPreferred], tone: PillTone.muted),
              ],
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('How is the match worked out?', style: text.labelLarge),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                children: [
                  MatchBreakdown(match: m),
                  const SizedBox(height: 4),
                  Text(
                    'Profile match compares your skills and CV with this role. It is not a prediction of hiring.',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ] else if (role.requiredSkills.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Skills: ${[...role.requiredSkills, ...role.preferredSkills].map((s) => s.name).join(', ')}',
                style: text.bodySmall,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: busy ? const Center(child: CircularProgressIndicator()) : action!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String formatPct(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
