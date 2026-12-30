import 'dart:async';

import 'package:flutter/semantics.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/motion.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';
import '../drives/live_roster.dart';
import '../share/share_kit.dart';
import 'drive_day.dart';
import 'drive_form_screen.dart';
import 'job_form_screen.dart';

/// One drive for its recruiter: details, actions, announcements and the live enrollee list.
class RecruiterDriveScreen extends ConsumerStatefulWidget {
  const RecruiterDriveScreen({super.key, required this.driveId});

  final String driveId;

  @override
  ConsumerState<RecruiterDriveScreen> createState() => _RecruiterDriveScreenState();
}

enum _Filter { all, confirmed, pending, waitlisted, shortlisted, checkedIn, selected, other }

enum _Sort { score, slot, token, newest }

class _RecruiterDriveScreenState extends ConsumerState<RecruiterDriveScreen> {
  AsyncValue<Roster> _roster = const AsyncLoading();
  LiveConnection? _live;
  StreamSubscription<LiveUpdate>? _sub;
  final Set<String> _fresh = {};
  _Filter _filter = _Filter.all;
  _Sort _sort = _Sort.score;
  List<SlotInfo> _slots = const [];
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
    if (next.value?.drive.isJob == false) _loadSlots();
    if (next.hasValue && _live == null && !next.requireValue.drive.isDraft) _connect();
  }

  /// Interview slots and how full they are; refreshed whenever the roster changes.
  Future<void> _loadSlots() async {
    try {
      final s = await _api.slots(widget.driveId);
      if (mounted) setState(() => _slots = s);
    } catch (_) {
      // The slot list is a convenience: the roster still shows each candidate's slot.
    }
  }

  Future<void> _retime(SlotInfo slot) async {
    final times = await showDialog<(TimeOfDay, TimeOfDay)>(
      context: context,
      builder: (_) => _RetimeDialog(slot: slot),
    );
    if (times == null) return;
    String hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    try {
      final s = await _api.retimeSlot(widget.driveId, slot.id, hhmm(times.$1), hhmm(times.$2));
      setState(() => _slots = s);
      _say(slot.filled == 0 ? 'Slot ${slot.number} moved' : 'Slot ${slot.number} moved. ${slot.filled} notified.');
      final r = await _api.roster(widget.driveId);
      if (mounted) setState(() => _roster = AsyncData(r));
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  Future<void> _move(Enrollee e) async {
    if (_slots.isEmpty) await _loadSlots();
    if (!mounted) return;
    final target = await showDialog<SlotInfo>(
      context: context,
      builder: (_) => _MoveDialog(slots: _slots, current: e.slot?.id, name: e.seeker?.name ?? 'this candidate'),
    );
    if (target == null || target.id == e.slot?.id) return;
    try {
      final s = await _api.moveToSlot(e.id, target.id);
      setState(() => _slots = s);
      final r = await _api.roster(widget.driveId);
      if (mounted) setState(() => _roster = AsyncData(r));
      _say('Moved to slot ${target.number}. ${e.seeker?.name ?? 'The candidate'} has been notified.');
    } catch (err) {
      _say(friendlyError(err));
    }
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
      if (!current.drive.isJob) _loadSlots();
      if (isNew) {
        SemanticsService.sendAnnouncement(
          View.of(context),
          'New ${current.drive.isJob ? 'application' : 'enrollment'}: ${u.enrollee!.seeker?.name ?? 'a candidate'}',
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
    final body = await showDialog<String>(
      context: context,
      builder: (_) => _AnnounceDialog(job: d.isJob),
    );
    if (body == null || body.isEmpty) return;
    try {
      await _api.announce(d.id, body);
      ref.invalidate(recruiterAnnouncementsProvider(d.id));
      _say(d.isJob ? 'Sent to every active applicant' : 'Sent to everyone enrolled');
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

  void _updated(Enrollee e) {
    final r = _roster.value;
    if (r == null || !mounted) return;
    setState(() => _roster = AsyncData(Roster(r.drive, [for (final x in r.enrollees) x.id == e.id ? e : x])));
  }

  Future<void> _assess(Enrollee e) async {
    final a = await showDialog<Assessment>(
      context: context,
      builder: (_) => AssessDialog(enrollee: e),
    );
    if (a == null) return;
    await _replace(
      () => _api.assess(
        e.id,
        rating: a.rating,
        panelNote: a.panelNote,
        outcome: a.outcome,
        outcomeNote: a.outcomeNote,
        clearRating: a.clearRating,
        clearOutcome: a.clearOutcome,
      ),
      _roster.value?.drive.resultsPublished == true && a.outcome != e.day.outcome
          ? 'Saved. Results are published, so the candidate has been told.'
          : 'Saved',
    );
  }

  Future<void> _reject(Enrollee e, bool job) async {
    if (job) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Decline ${e.seeker?.name ?? 'this candidate'}?'),
          content: const Text(
            "They get a polite note that you aren't taking this application further, and can't apply to this job again.",
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Decline')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _replace(() => _api.reject(e.id), job ? 'Declined' : 'Rejected. The slot is free again.');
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
        title: Text(r?.drive.title ?? ''),
        actions: [
          if (r != null && !r.drive.isDraft)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _LiveDot(connected: _live?.connected.value ?? false),
            ),
          if (r != null && !r.drive.isDraft)
            IconButton(
              tooltip: r.drive.isJob ? 'Share job' : 'Share drive',
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => showShareKit(context, r.drive),
            ),
          if (r != null) _menu(r.drive),
        ],
      ),
      floatingActionButton: r != null && !r.drive.isDraft
          ? FloatingActionButton.extended(
              onPressed: () => _announce(r.drive),
              icon: const Icon(Icons.campaign_outlined),
              label: Text(r.drive.isJob ? 'Message all' : 'Announce'),
            )
          : null,
      body: SafeArea(
        child: PageWidth(
          child: AsyncView<Roster>(
            value: _roster,
            loadingLabel: 'Loading candidates',
            onRetry: _load,
            data: (roster) => RefreshIndicator(onRefresh: _load, child: _body(roster)),
          ),
        ),
      ),
    );
  }

  Widget _menu(Drive d) => PopupMenuButton<String>(
    tooltip: d.isJob ? 'Job actions' : 'Drive actions',
    onSelected: (v) async {
      switch (v) {
        case 'edit':
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => d.isJob ? JobFormScreen(existing: d) : DriveFormScreen(existing: d),
            ),
          );
          _load();
        case 'publish':
          await _driveAction(
            () => _api.publish(d.id),
            d.isJob ? 'Published. Candidates can apply now.' : 'Published. Candidates can enroll now.',
          );
        case 'close':
          await _driveAction(() => _api.close(d.id), d.isJob ? 'Applications closed' : 'Enrollment closed');
        case 'reopen':
          await _driveAction(() => _api.reopen(d.id), d.isJob ? 'Applications reopened' : 'Enrollment reopened');
        case 'share':
          await showShareKit(context, d);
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
      if (d.isJob || d.closeReason != 'CUTOFF')
        PopupMenuItem(value: 'edit', child: Text(d.isJob ? 'Edit job' : 'Edit drive')),
      if (d.isDraft) const PopupMenuItem(value: 'publish', child: Text('Publish')),
      if (d.isOpen)
        PopupMenuItem(value: 'close', child: Text(d.isJob ? 'Stop taking applications' : 'Close enrollment')),
      if (d.status == 'CLOSED' && d.closeReason != 'CUTOFF')
        PopupMenuItem(value: 'reopen', child: Text(d.isJob ? 'Take applications again' : 'Reopen enrollment')),
      if (d.isDraft) const PopupMenuItem(value: 'delete', child: Text('Delete draft')),
      const PopupMenuItem(value: 'share', child: Text('Share: flyer, QR, link')),
    ],
  );

  Widget _body(Roster roster) {
    final d = roster.drive;
    final job = d.isJob;
    final text = Theme.of(context).textTheme;
    var list = roster.enrollees
        .where(
          (e) => switch (_filter) {
            _Filter.all => true,
            _Filter.confirmed => e.status == 'CONFIRMED',
            _Filter.pending => e.status == 'PENDING',
            _Filter.waitlisted => e.status == 'WAITLISTED',
            _Filter.shortlisted => e.shortlisted,
            _Filter.checkedIn => e.day.checkedIn,
            _Filter.selected => e.day.outcome == 'SELECTED',
            _Filter.other => e.status == 'REJECTED' || e.status == 'WITHDRAWN',
          },
        )
        .toList();
    list.sort(
      (a, b) => switch (_sort) {
        _Sort.score => (b.effectiveScore ?? -1).compareTo(a.effectiveScore ?? -1),
        _Sort.newest => b.enrolledAt.compareTo(a.enrolledAt),
        _Sort.token => (a.day.tokenNo ?? 1 << 20).compareTo(b.day.tokenNo ?? 1 << 20),
        _Sort.slot =>
          (a.slot?.number ?? 1 << 20).compareTo(b.slot?.number ?? 1 << 20) != 0
              ? (a.slot?.number ?? 1 << 20).compareTo(b.slot?.number ?? 1 << 20)
              : a.enrolledAt.compareTo(b.enrolledAt),
      },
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
            if (d.manualApproval && !job) const StatusPill(label: 'Manual approval', tone: PillTone.info),
          ],
        ),
        const SizedBox(height: 8),
        if (job) PostingFacts(drive: d),
        if (job && d.closeReason == 'CUTOFF')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('It closed on ${formatDate(d.date)}. Edit the job and choose a later date to open it again.'),
          ),
        if (!job) ...[
          IconLine(icon: Icons.event, text: '${formatDate(d.date)} · report by ${formatTime(d.reportingTime)}'),
          IconLine(
            icon: Icons.schedule,
            text: 'Interviews ${formatTime(d.startTime)} – ${formatTime(d.endTime)} · ${d.slotSize} per slot',
          ),
          IconLine(icon: Icons.place_outlined, text: '${d.venueName}, ${d.venueCityName}'),
          const SizedBox(height: 8),
          SlotsBar(drive: d),
          if (_slots.isNotEmpty) _SlotList(slots: _slots, editable: d.closeReason != 'CUTOFF', onEdit: _retime),
        ],
        if (d.isDraft) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(job ? 'This job is a draft' : 'This drive is a draft', style: text.titleMedium),
                  const Text('Candidates see it once you publish.'),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => _driveAction(
                      () => _api.publish(d.id),
                      d.isJob ? 'Published. Candidates can apply now.' : 'Published. Candidates can enroll now.',
                    ),
                    child: const Text('Publish now'),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (!d.isDraft && !job) ...[
          const SizedBox(height: 16),
          _DayTools(
            roster: roster,
            onDesk: () => showDialog<void>(
              context: context,
              builder: (_) => CheckInDesk(driveId: d.id, onChanged: _updated),
            ),
            onResults: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ResultsScreen(drive: d)));
              _load();
            },
            onShare: () => showShareKit(context, d),
          ),
        ],
        _AnnouncementList(driveId: d.id),
        SectionTitle(job ? 'Applicants' : 'Enrollees'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (f, label) in [
                (_Filter.all, 'All ${roster.enrollees.length}'),
                if (job) (_Filter.pending, 'To review ${roster.count('PENDING')}'),
                (_Filter.confirmed, '${job ? 'Moving forward' : 'Confirmed'} ${roster.count('CONFIRMED')}'),
                if (!job && (d.manualApproval || roster.count('PENDING') > 0))
                  (_Filter.pending, 'Pending ${roster.count('PENDING')}'),
                if (!job) (_Filter.waitlisted, 'Waitlist ${roster.count('WAITLISTED')}'),
                (_Filter.shortlisted, 'Shortlisted ${roster.enrollees.where((e) => e.shortlisted).length}'),
                if (!job) (_Filter.checkedIn, 'Checked in ${roster.enrollees.where((e) => e.day.checkedIn).length}'),
                if (!job)
                  (_Filter.selected, 'Selected ${roster.enrollees.where((e) => e.day.outcome == 'SELECTED').length}'),
                (_Filter.other, job ? 'Withdrawn / declined' : 'Withdrawn / rejected'),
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
            onPressed: () => setState(() {
              final all = job ? const [_Sort.score, _Sort.newest] : _Sort.values;
              _sort = all[(all.indexOf(_sort) + 1) % all.length];
            }),
            icon: const Icon(Icons.sort),
            label: Text(switch (_sort) {
              _Sort.score => 'Sorted by match score',
              _Sort.slot => 'Sorted by interview slot',
              _Sort.token => 'Sorted by token',
              _Sort.newest => 'Sorted by newest',
            }),
          ),
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              roster.enrollees.isEmpty
                  ? job
                        ? 'No one has applied yet. New applications appear here instantly.'
                        : 'No one has enrolled yet. New enrollments appear here instantly.'
                  : 'No one in this list.',
              textAlign: TextAlign.center,
              style: text.bodyLarge,
            ),
          ),
        for (final e in list)
          _EnrolleeCard(
            key: ValueKey(e.id),
            job: job,
            e: e,
            isNew: _fresh.contains(e.id),
            onApprove: () => _replace(
              () => _api.approve(e.id),
              job ? 'Moved forward. They have been told, so message them next.' : 'Approved',
            ),
            onReject: () => _reject(e, job),
            onShortlist: () => _replace(
              () => _api.adjust(e.id, shortlisted: !e.shortlisted),
              e.shortlisted ? 'Removed from shortlist' : 'Shortlisted',
            ),
            onScore: () => _adjustScore(e),
            onAssess: () => _assess(e),
            onCheckIn: !job && e.status == 'CONFIRMED'
                ? () => _replace(
                    () => _api.checkIn(e.id, arrived: !e.day.checkedIn),
                    e.day.checkedIn ? 'Check-in undone' : 'Checked in',
                  )
                : null,
            onCv: () => _openCv(e),
            onMessage: () => context.push('/recruiter/enrollments/${e.id}/messages'),
            onSlot: e.slot != null && d.closeReason != 'CUTOFF' ? () => _move(e) : null,
          ),
      ],
    );
  }
}

/// The drive-day toolbar: arrivals so far, the check-in desk, results and sharing.
class _DayTools extends StatelessWidget {
  const _DayTools({required this.roster, required this.onDesk, required this.onResults, required this.onShare});

  final Roster roster;
  final VoidCallback onDesk, onResults, onShare;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final confirmed = roster.count('CONFIRMED');
    final came = roster.enrollees.where((e) => e.day.checkedIn).length;
    final decided = roster.enrollees.where((e) => e.day.outcome != null).length;
    final d = roster.drive;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Drive day', style: text.titleMedium),
            const SizedBox(height: 4),
            Text(
              '$came of $confirmed confirmed checked in · $decided decided'
              '${d.resultsPublished ? ' · results published' : ''}',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: onDesk,
                  icon: const Icon(Icons.how_to_reg),
                  label: const Text('Check-in desk'),
                ),
                OutlinedButton.icon(
                  onPressed: onResults,
                  icon: const Icon(Icons.emoji_events_outlined),
                  label: const Text('Results'),
                ),
                OutlinedButton.icon(onPressed: onShare, icon: const Icon(Icons.qr_code_2), label: const Text('Share')),
              ],
            ),
          ],
        ),
      ),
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
        Icon(Icons.circle, size: 10, color: connected ? Brand.mint : Colors.grey),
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
    required this.job,
    required this.e,
    required this.isNew,
    required this.onApprove,
    required this.onReject,
    required this.onShortlist,
    required this.onScore,
    required this.onAssess,
    required this.onCheckIn,
    required this.onCv,
    required this.onMessage,
    required this.onSlot,
  });

  final bool job;
  final Enrollee e;
  final bool isNew;
  final VoidCallback onApprove, onReject, onShortlist, onScore, onAssess, onCv, onMessage;
  final VoidCallback? onSlot, onCheckIn;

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
                          if (!job && e.day.tokenNo != null) ...[
                            Text('#${e.day.tokenNo}', style: text.titleMedium?.copyWith(color: scheme.primary)),
                            const SizedBox(width: 6),
                          ],
                          Flexible(child: Text(s?.name ?? 'Deleted account', style: text.titleMedium)),
                          if (e.shortlisted) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.star, size: 18, color: Brand.amber),
                          ],
                          if (isNew) ...[const SizedBox(width: 6), const StatusPill(label: 'New', tone: PillTone.info)],
                        ],
                      ),
                      if (!job) Text(e.roleName, style: text.bodyMedium),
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
                EnrollmentStatusPill(status: e.status, waitlistPosition: e.waitlistPosition, job: job),
                if (e.day.checkedIn) const StatusPill(label: 'Checked in', tone: PillTone.good, icon: Icons.how_to_reg),
                if (e.day.outcome != null)
                  StatusPill(
                    label: outcomeLabel(e.day.outcome),
                    tone: switch (e.day.outcome) {
                      'SELECTED' => PillTone.good,
                      'ON_HOLD' => PillTone.warn,
                      _ => PillTone.muted,
                    },
                    icon: Icons.flag_outlined,
                  ),
                if (e.day.rating != null)
                  Semantics(
                    label: 'Rated ${e.day.rating} out of 5',
                    child: ExcludeSemantics(
                      child: Text(
                        '${'★' * e.day.rating!}${'☆' * (5 - e.day.rating!)}',
                        style: TextStyle(color: Brand.amber),
                      ),
                    ),
                  ),
                if (e.slot != null)
                  StatusPill(
                    label: 'Slot ${e.slot!.number} · ${e.slot!.label}',
                    tone: PillTone.info,
                    icon: Icons.schedule,
                  ),
                if (e.reconfirmed)
                  const StatusPill(label: 'Reconfirmed', tone: PillTone.good, icon: Icons.check)
                else if (e.reconfirmationRequested && e.status == 'CONFIRMED')
                  const StatusPill(label: 'Not reconfirmed yet', tone: PillTone.warn),
                Text('${job ? 'Applied' : 'Enrolled'} ${formatWhen(e.enrolledAt)}', style: text.bodySmall),
              ],
            ),
            if (e.scoreOverride != null && e.overrideReason != null) ...[
              const SizedBox(height: 4),
              Text('Score adjusted from ${e.matchScore}%: ${e.overrideReason}', style: text.bodySmall),
            ],
            if (e.day.panelNote != null && e.day.panelNote!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Panel: ${e.day.panelNote}', style: text.bodySmall, maxLines: 3, overflow: TextOverflow.ellipsis),
            ],
            const Divider(height: 20),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                if (e.status == 'PENDING') ...[
                  FilledButton(onPressed: onApprove, child: Text(job ? 'Move forward' : 'Approve')),
                  OutlinedButton(onPressed: onReject, child: Text(job ? 'Decline' : 'Reject')),
                ] else if (job && e.status == 'CONFIRMED')
                  OutlinedButton(onPressed: onReject, child: const Text('Decline')),
                if (onCheckIn != null)
                  TextButton.icon(
                    onPressed: onCheckIn,
                    icon: Icon(e.day.checkedIn ? Icons.undo : Icons.how_to_reg_outlined),
                    label: Text(e.day.checkedIn ? 'Undo check-in' : 'Check in'),
                  ),
                if (!job && e.status == 'CONFIRMED')
                  TextButton.icon(
                    onPressed: onAssess,
                    icon: const Icon(Icons.grading_rounded),
                    label: const Text('Assess'),
                  ),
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
                if (onSlot != null)
                  TextButton.icon(
                    onPressed: onSlot,
                    icon: const Icon(Icons.swap_vert),
                    label: const Text('Change slot'),
                  ),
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
  const _AnnounceDialog({required this.job});

  final bool job;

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
    title: Text(widget.job ? 'Message every active applicant' : 'Announcement'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      minLines: 2,
      maxLines: 5,
      maxLength: 1000,
      decoration: InputDecoration(
        hintText: widget.job
            ? 'We are reading applications this week and will write to you by Friday.'
            : 'Report at 9:00 at Gate 2. Bring a printed CV.',
      ),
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

/// The drive's interview slots with how full each is; each can be moved to new times.
class _SlotList extends StatelessWidget {
  const _SlotList({required this.slots, required this.editable, required this.onEdit});

  final List<SlotInfo> slots;
  final bool editable;
  final ValueChanged<SlotInfo> onEdit;

  @override
  Widget build(BuildContext context) {
    final seated = slots.fold<int>(0, (n, s) => n + s.filled);
    final text = Theme.of(context).textTheme;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.view_timeline_outlined),
      title: Text('Interview slots (${slots.length})'),
      subtitle: Text('$seated ${seated == 1 ? 'candidate' : 'candidates'} placed, earliest enrolled first'),
      children: [
        for (final s in slots)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Slot ${s.number} · ${s.label}'),
            subtitle: Text(
              '${s.filled} of ${s.capacity}${s.overfull ? ' (over capacity)' : ''}',
              style: s.overfull ? text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error) : null,
            ),
            trailing: editable
                ? IconButton(
                    tooltip: 'Change the time of slot ${s.number}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => onEdit(s),
                  )
                : null,
          ),
      ],
    );
  }
}

class _RetimeDialog extends StatefulWidget {
  const _RetimeDialog({required this.slot});

  final SlotInfo slot;

  @override
  State<_RetimeDialog> createState() => _RetimeDialogState();
}

class _RetimeDialogState extends State<_RetimeDialog> {
  late TimeOfDay _start = _parse(widget.slot.startTime);
  late TimeOfDay _end = _parse(widget.slot.endTime);

  static TimeOfDay _parse(String hhmmss) {
    final p = hhmmss.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  String _label(TimeOfDay t) =>
      formatTime('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00');

  bool get _valid => _end.hour * 60 + _end.minute > _start.hour * 60 + _start.minute;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Change slot ${widget.slot.number}'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: const Text('Starts'),
          trailing: Text(_label(_start)),
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: _start);
            if (t != null) setState(() => _start = t);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.flag_outlined),
          title: const Text('Ends'),
          trailing: Text(_label(_end)),
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: _end);
            if (t != null) setState(() => _end = t);
          },
        ),
        const SizedBox(height: 8),
        Text(
          !_valid
              ? 'The end time must be after the start time.'
              : widget.slot.filled == 0
              ? 'No one is in this slot yet.'
              : 'The ${widget.slot.filled} ${widget.slot.filled == 1 ? 'candidate' : 'candidates'} in this slot '
                    'will get a notification with the new time.',
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _valid ? () => Navigator.pop(context, (_start, _end)) : null, child: const Text('Save')),
    ],
  );
}

class _MoveDialog extends StatelessWidget {
  const _MoveDialog({required this.slots, required this.current, required this.name});

  final List<SlotInfo> slots;
  final String? current;
  final String name;

  @override
  Widget build(BuildContext context) => SimpleDialog(
    title: Text('Move $name to'),
    children: [
      for (final s in slots)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, s),
          child: Row(
            children: [
              Icon(s.id == current ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text('Slot ${s.number} · ${s.label}')),
              Text('${s.filled}/${s.capacity}'),
            ],
          ),
        ),
    ],
  );
}
