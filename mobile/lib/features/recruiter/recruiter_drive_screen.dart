import 'dart:async';

import 'package:flutter/semantics.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';
import '../drives/live_roster.dart';
import 'drive_form_screen.dart';

/// One drive for its recruiter: details, actions, announcements and the live enrollee list.
class RecruiterDriveScreen extends ConsumerStatefulWidget {
  const RecruiterDriveScreen({super.key, required this.driveId});

  final String driveId;

  @override
  ConsumerState<RecruiterDriveScreen> createState() => _RecruiterDriveScreenState();
}

enum _Filter { all, confirmed, pending, waitlisted, shortlisted, other }

class _RecruiterDriveScreenState extends ConsumerState<RecruiterDriveScreen> {
  AsyncValue<Roster> _roster = const AsyncLoading();
  LiveConnection? _live;
  StreamSubscription<LiveUpdate>? _sub;
  final Set<String> _fresh = {};
  _Filter _filter = _Filter.all;
  bool _byScore = true;
  bool _wasConnected = false;

  RecruiterApi get _api => ref.read(recruiterApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final next = await AsyncValue.guard(() => _api.roster(widget.driveId));
    if (!mounted) return;
    setState(() => _roster = next);
    if (next.hasValue && _live == null && !next.requireValue.drive.isDraft) _connect();
  }

  void _connect() {
    final live = ref.read(liveConnectorProvider)(widget.driveId);
    _live = live;
    _sub = live.updates.listen((u) {
      final current = _roster.value;
      if (current == null || !mounted) return;
      final isNew = u.enrollee != null && !current.enrollees.any((e) => e.id == u.enrollee!.id);
      setState(() {
        _roster = AsyncData(current.apply(u));
        if (isNew) _fresh.add(u.enrollee!.id);
      });
      if (isNew) {
        SemanticsService.sendAnnouncement(
          View.of(context),
          'New enrollment: ${u.enrollee!.seeker?.name ?? 'a candidate'}',
          TextDirection.ltr,
        );
      }
    });
    live.connected.addListener(_onConnection);
  }

  /// After a reconnect, reload once: updates sent while offline were missed.
  void _onConnection() {
    final now = _live?.connected.value ?? false;
    if (now && _wasConnected == false && _roster.hasValue) {
      _api
          .roster(widget.driveId)
          .then((r) {
            if (mounted) setState(() => _roster = AsyncData(r));
          })
          .catchError((_) {});
    }
    _wasConnected = now;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _live?.connected.removeListener(_onConnection);
    _live?.close();
    super.dispose();
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _driveAction(Future<Drive> Function() action, String done) async {
    try {
      final d = await action();
      _say(done);
      ref.invalidate(recruiterDrivesProvider);
      final r = _roster.value;
      if (r != null) {
        setState(() => _roster = AsyncData(Roster(d, r.enrollees)));
      }
      if (_live == null && !d.isDraft) _connect();
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  Future<void> _replace(Future<Enrollee> Function() action, String done) async {
    try {
      final e = await action();
      final r = _roster.value!;
      setState(() => _roster = AsyncData(Roster(r.drive, [for (final x in r.enrollees) x.id == e.id ? e : x])));
      _say(done);
    } catch (err) {
      _say(friendlyError(err));
    }
  }

  Future<void> _announce(Drive d) async {
    final body = await showDialog<String>(context: context, builder: (_) => const _AnnounceDialog());
    if (body == null || body.isEmpty) return;
    try {
      await _api.announce(d.id, body);
      ref.invalidate(recruiterAnnouncementsProvider(d.id));
      _say('Sent to everyone enrolled');
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  Future<void> _adjustScore(Enrollee e) async {
    final result = await showDialog<(int?, String)?>(
      context: context,
      builder: (_) => _ScoreDialog(enrollee: e),
    );
    if (result == null) return;
    final (score, why) = result;
    if (score != null && why.isEmpty) {
      _say('Add a reason for the adjustment');
      return;
    }
    await _replace(
      () => score == null ? _api.adjust(e.id, clear: true) : _api.adjust(e.id, score: score, reason: why),
      'Score updated',
    );
  }

  Future<void> _openCv(Enrollee e) async {
    try {
      await launchUrl(await _api.cvUrl(e.id), mode: LaunchMode.externalApplication);
    } catch (err) {
      _say(friendlyError(err));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _roster.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(r?.drive.title ?? 'Drive'),
        actions: [
          if (r != null && !r.drive.isDraft)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _LiveDot(connected: _live?.connected.value ?? false),
            ),
          if (r != null) _menu(r.drive),
        ],
      ),
      floatingActionButton: r != null && !r.drive.isDraft
          ? FloatingActionButton.extended(
              onPressed: () => _announce(r.drive),
              icon: const Icon(Icons.campaign_outlined),
              label: const Text('Announce'),
            )
          : null,
      body: SafeArea(
        child: AsyncView<Roster>(
          value: _roster,
          loadingLabel: 'Loading enrollees',
          onRetry: _load,
          data: (roster) => RefreshIndicator(onRefresh: _load, child: _body(roster)),
        ),
      ),
    );
  }

  Widget _menu(Drive d) => PopupMenuButton<String>(
    tooltip: 'Drive actions',
    onSelected: (v) async {
      switch (v) {
        case 'edit':
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DriveFormScreen(existing: d)));
          _load();
        case 'publish':
          await _driveAction(() => _api.publish(d.id), 'Published. Candidates can enroll now.');
        case 'close':
          await _driveAction(() => _api.close(d.id), 'Enrollment closed');
        case 'reopen':
          await _driveAction(() => _api.reopen(d.id), 'Enrollment reopened');
        case 'delete':
          try {
            await _api.deleteDraft(d.id);
            ref.invalidate(recruiterDrivesProvider);
            if (mounted) context.pop();
          } catch (e) {
            _say(friendlyError(e));
          }
      }
    },
    itemBuilder: (_) => [
      if (d.closeReason != 'CUTOFF') const PopupMenuItem(value: 'edit', child: Text('Edit drive')),
      if (d.isDraft) const PopupMenuItem(value: 'publish', child: Text('Publish')),
      if (d.isOpen) const PopupMenuItem(value: 'close', child: Text('Close enrollment')),
      if (d.status == 'CLOSED' && d.closeReason != 'CUTOFF')
        const PopupMenuItem(value: 'reopen', child: Text('Reopen enrollment')),
      if (d.isDraft) const PopupMenuItem(value: 'delete', child: Text('Delete draft')),
    ],
  );

  Widget _body(Roster roster) {
    final d = roster.drive;
    final text = Theme.of(context).textTheme;
    var list = roster.enrollees
        .where(
          (e) => switch (_filter) {
            _Filter.all => true,
            _Filter.confirmed => e.status == 'CONFIRMED',
            _Filter.pending => e.status == 'PENDING',
            _Filter.waitlisted => e.status == 'WAITLISTED',
            _Filter.shortlisted => e.shortlisted,
            _Filter.other => e.status == 'REJECTED' || e.status == 'WITHDRAWN',
          },
        )
        .toList();
    list.sort(
      (a, b) =>
          _byScore ? (b.effectiveScore ?? -1).compareTo(a.effectiveScore ?? -1) : b.enrolledAt.compareTo(a.enrolledAt),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Row(
          children: [
            StatusPill(
              label: d.status == 'CLOSED' && d.closeReason == 'CAP_REACHED' ? 'Full' : statusLabel(d.status),
              tone: d.isOpen
                  ? PillTone.good
                  : d.isDraft
                  ? PillTone.muted
                  : PillTone.warn,
            ),
            const SizedBox(width: 8),
            if (d.manualApproval) const StatusPill(label: 'Manual approval', tone: PillTone.info),
          ],
        ),
        const SizedBox(height: 8),
        IconLine(icon: Icons.event, text: '${formatDate(d.date)} · report by ${formatTime(d.reportingTime)}'),
        IconLine(icon: Icons.place_outlined, text: '${d.venueName}, ${d.venueCityName}'),
        const SizedBox(height: 8),
        SlotsBar(drive: d),
        if (d.isDraft) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('This drive is a draft', style: text.titleMedium),
                  const Text('Candidates see it once you publish.'),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => _driveAction(() => _api.publish(d.id), 'Published. Candidates can enroll now.'),
                    child: const Text('Publish now'),
                  ),
                ],
              ),
            ),
          ),
        ],
        _AnnouncementList(driveId: d.id),
        const SectionTitle('Enrollees'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (f, label) in [
                (_Filter.all, 'All ${roster.enrollees.length}'),
                (_Filter.confirmed, 'Confirmed ${roster.count('CONFIRMED')}'),
                if (d.manualApproval || roster.count('PENDING') > 0)
                  (_Filter.pending, 'Pending ${roster.count('PENDING')}'),
                (_Filter.waitlisted, 'Waitlist ${roster.count('WAITLISTED')}'),
                (_Filter.shortlisted, 'Shortlisted ${roster.enrollees.where((e) => e.shortlisted).length}'),
                (_Filter.other, 'Withdrawn / rejected'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _byScore = !_byScore),
            icon: const Icon(Icons.sort),
            label: Text(_byScore ? 'Sorted by match score' : 'Sorted by newest'),
          ),
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              roster.enrollees.isEmpty
                  ? 'No one has enrolled yet. New enrollments appear here instantly.'
                  : 'No one in this list.',
              textAlign: TextAlign.center,
              style: text.bodyLarge,
            ),
          ),
        for (final e in list)
          _EnrolleeCard(
            key: ValueKey(e.id),
            e: e,
            isNew: _fresh.contains(e.id),
            onApprove: () => _replace(() => _api.approve(e.id), 'Approved'),
            onReject: () => _replace(() => _api.reject(e.id), 'Rejected. The slot is free again.'),
            onShortlist: () => _replace(
              () => _api.adjust(e.id, shortlisted: !e.shortlisted),
              e.shortlisted ? 'Removed from shortlist' : 'Shortlisted',
            ),
            onScore: () => _adjustScore(e),
            onCv: () => _openCv(e),
            onMessage: () => context.push('/recruiter/enrollments/${e.id}/messages'),
          ),
      ],
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot({required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) => Semantics(
    label: connected ? 'Live updates on' : 'Reconnecting',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 10, color: connected ? const Color(0xFF1B7F4A) : Colors.grey),
        const SizedBox(width: 4),
        Text(connected ? 'Live' : 'Offline', style: Theme.of(context).textTheme.labelMedium),
      ],
    ),
  );
}

class _AnnouncementList extends ConsumerWidget {
  const _AnnouncementList({required this.driveId});

  final String driveId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(recruiterAnnouncementsProvider(driveId)).value ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.campaign_outlined),
      title: Text('Announcements (${list.length})'),
      children: [
        for (final a in list)
          ListTile(contentPadding: EdgeInsets.zero, title: Text(a.body), subtitle: Text(formatWhen(a.createdAt))),
      ],
    );
  }
}

class _EnrolleeCard extends StatelessWidget {
  const _EnrolleeCard({
    super.key,
    required this.e,
    required this.isNew,
    required this.onApprove,
    required this.onReject,
    required this.onShortlist,
    required this.onScore,
    required this.onCv,
    required this.onMessage,
  });

  final Enrollee e;
  final bool isNew;
  final VoidCallback onApprove, onReject, onShortlist, onScore, onCv, onMessage;

  @override
  Widget build(BuildContext context) {
    final s = e.seeker;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: isNew
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: scheme.primary, width: 2),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                      Row(
                        children: [
                          Flexible(child: Text(s?.name ?? 'Deleted account', style: text.titleMedium)),
                          if (e.shortlisted) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.star, size: 18, color: Colors.amber.shade700),
                          ],
                          if (isNew) ...[const SizedBox(width: 6), const StatusPill(label: 'New', tone: PillTone.info)],
                        ],
                      ),
                      Text(e.roleName, style: text.bodyMedium),
                    ],
                  ),
                ),
                if (e.effectiveScore != null)
                  ScoreBadge(score: e.effectiveScore!, size: 48, overridden: e.scoreOverride != null),
              ],
            ),
            const SizedBox(height: 6),
            if (s != null) ...[
              Text('${s.degree}, ${s.branch} · ${s.batchYear} · ${_pct(s.aggregatePct)}%', style: text.bodyMedium),
              Text(
                '${s.city} · ${s.experienceMonths == 0 ? 'Fresher' : '${s.experienceMonths} months experience'}',
                style: text.bodyMedium,
              ),
              if (s.experienceSummary != null && s.experienceSummary!.isNotEmpty)
                Text(s.experienceSummary!, style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (s.skills.isNotEmpty) ...[
                const SizedBox(height: 6),
                SkillChips(skills: s.skills.take(8).toList()),
                if (s.skills.length > 8) Text('+${s.skills.length - 8} more', style: text.bodySmall),
              ],
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                EnrollmentStatusPill(status: e.status, waitlistPosition: e.waitlistPosition),
                if (e.reconfirmed)
                  const StatusPill(label: 'Reconfirmed', tone: PillTone.good, icon: Icons.check)
                else if (e.reconfirmationRequested && e.status == 'CONFIRMED')
                  const StatusPill(label: 'Not reconfirmed yet', tone: PillTone.warn),
                Text('Enrolled ${formatWhen(e.enrolledAt)}', style: text.bodySmall),
              ],
            ),
            if (e.scoreOverride != null && e.overrideReason != null) ...[
              const SizedBox(height: 4),
              Text('Score adjusted from ${e.matchScore}%: ${e.overrideReason}', style: text.bodySmall),
            ],
            const Divider(height: 20),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                if (e.status == 'PENDING') ...[
                  FilledButton(onPressed: onApprove, child: const Text('Approve')),
                  OutlinedButton(onPressed: onReject, child: const Text('Reject')),
                ],
                if (s?.hasCv ?? false)
                  TextButton.icon(
                    onPressed: onCv,
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('CV'),
                  ),
                TextButton.icon(
                  onPressed: onMessage,
                  icon: Badge(
                    isLabelVisible: e.unreadMessages > 0,
                    label: Text('${e.unreadMessages}'),
                    child: const Icon(Icons.chat_bubble_outline),
                  ),
                  label: const Text('Message'),
                ),
                TextButton.icon(
                  onPressed: onShortlist,
                  icon: Icon(e.shortlisted ? Icons.star : Icons.star_border),
                  label: Text(e.shortlisted ? 'Shortlisted' : 'Shortlist'),
                ),
                TextButton.icon(onPressed: onScore, icon: const Icon(Icons.tune), label: const Text('Score')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _pct(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
}

/// Dialogs own their text controllers, so nothing is disposed while the closing animation still uses it.
class _AnnounceDialog extends StatefulWidget {
  const _AnnounceDialog();

  @override
  State<_AnnounceDialog> createState() => _AnnounceDialogState();
}

class _AnnounceDialogState extends State<_AnnounceDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Announcement'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      minLines: 2,
      maxLines: 5,
      maxLength: 1000,
      decoration: const InputDecoration(hintText: 'Report at 9:00 at Gate 2. Bring a printed CV.'),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(context, _controller.text.trim()), child: const Text('Send to all')),
    ],
  );
}

class _ScoreDialog extends StatefulWidget {
  const _ScoreDialog({required this.enrollee});

  final Enrollee enrollee;

  @override
  State<_ScoreDialog> createState() => _ScoreDialogState();
}

class _ScoreDialogState extends State<_ScoreDialog> {
  late final Enrollee e = widget.enrollee;
  late double _value = (e.effectiveScore ?? 50).toDouble();
  late final _reason = TextEditingController(text: e.overrideReason ?? '');

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Adjust match score'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Calculated: ${e.matchScore ?? '—'}%. Your score: ${_value.round()}%'),
        Slider(
          value: _value,
          min: 0,
          max: 100,
          divisions: 100,
          label: '${_value.round()}',
          onChanged: (v) => setState(() => _value = v),
        ),
        TextField(
          controller: _reason,
          decoration: const InputDecoration(labelText: 'Reason (recorded in the audit log)'),
        ),
      ],
    ),
    actions: [
      if (e.scoreOverride != null)
        TextButton(onPressed: () => Navigator.pop(context, (null, '')), child: const Text('Remove adjustment')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        onPressed: () => Navigator.pop(context, (_value.round(), _reason.text.trim())),
        child: const Text('Save'),
      ),
    ],
  );
}
