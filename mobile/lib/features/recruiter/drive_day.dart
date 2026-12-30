import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';
import '../share/share_widgets.dart';

/// What the panel decided about one candidate (D-73). Null fields are left unchanged.
class Assessment {
  const Assessment({
    this.rating,
    this.panelNote,
    this.outcome,
    this.outcomeNote,
    this.clearRating = false,
    this.clearOutcome = false,
  });

  final int? rating;
  final String? panelNote;
  final String? outcome;
  final String? outcomeNote;
  final bool clearRating;
  final bool clearOutcome;
}

const outcomes = ['SELECTED', 'ON_HOLD', 'NOT_SELECTED'];

/// Rate a candidate 1–5, keep a private panel note, and record the outcome.
class AssessDialog extends StatefulWidget {
  const AssessDialog({super.key, required this.enrollee});

  final Enrollee enrollee;

  @override
  State<AssessDialog> createState() => _AssessDialogState();
}

class _AssessDialogState extends State<AssessDialog> {
  late int? _rating = widget.enrollee.day.rating;
  late String? _outcome = widget.enrollee.day.outcome;
  late final _note = TextEditingController(text: widget.enrollee.day.panelNote ?? '');
  late final _outcomeNote = TextEditingController(text: widget.enrollee.day.outcomeNote ?? '');

  @override
  void dispose() {
    _note.dispose();
    _outcomeNote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = widget.enrollee.seeker?.name ?? 'Candidate';
    return AlertDialog(
      title: Text('Assess $name'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rating', style: text.titleSmall),
              Row(
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      tooltip: '$i out of 5',
                      isSelected: (_rating ?? 0) >= i,
                      icon: Icon((_rating ?? 0) >= i ? Icons.star_rounded : Icons.star_outline_rounded),
                      color: Brand.amber,
                      onPressed: () => setState(() => _rating = _rating == i ? null : i),
                    ),
                ],
              ),
              TextField(
                controller: _note,
                decoration: const InputDecoration(
                  labelText: 'Panel note (only your team sees this)',
                  alignLabelWithHint: true,
                ),
                minLines: 2,
                maxLines: 5,
                maxLength: 2000,
              ),
              const SizedBox(height: 8),
              Text('Outcome', style: text.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in outcomes)
                    ChoiceChip(
                      label: Text(outcomeLabel(o)),
                      selected: _outcome == o,
                      onSelected: (on) => setState(() => _outcome = on ? o : null),
                    ),
                ],
              ),
              if (_outcome != null) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _outcomeNote,
                  decoration: const InputDecoration(
                    labelText: 'Message to the candidate (optional)',
                    helperText: 'Shown with their result once you publish results',
                  ),
                  maxLength: 500,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            Assessment(
              rating: _rating,
              panelNote: _note.text.trim(),
              outcome: _outcome,
              outcomeNote: _outcome == null ? null : _outcomeNote.text.trim(),
              clearRating: _rating == null,
              clearOutcome: _outcome == null,
            ),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// The front desk: type a token, see who it is, check them in.
class CheckInDesk extends ConsumerStatefulWidget {
  const CheckInDesk({super.key, required this.driveId, required this.onChanged});

  final String driveId;
  final ValueChanged<Enrollee> onChanged;

  @override
  ConsumerState<CheckInDesk> createState() => _CheckInDeskState();
}

class _CheckInDeskState extends ConsumerState<CheckInDesk> {
  final _token = TextEditingController();
  Enrollee? _found;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final t = int.tryParse(_token.text.trim());
    if (t == null) return setState(() => _error = 'Enter the number on their token');
    setState(() {
      _busy = true;
      _error = null;
      _found = null;
    });
    try {
      final e = await ref.read(recruiterApiProvider).byToken(widget.driveId, t);
      setState(() => _found = e);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkIn(bool arrived) async {
    setState(() => _busy = true);
    try {
      final e = await ref.read(recruiterApiProvider).checkIn(_found!.id, arrived: arrived);
      widget.onChanged(e);
      setState(() {
        _found = e;
        if (arrived) _token.clear();
      });
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final e = _found;
    return AlertDialog(
      title: const Text('Check-in desk'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _token,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Token number', prefixText: '#'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                    onSubmitted: (_) => _find(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _busy ? null : _find, child: const Text('Find')),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (e != null) ...[
              const SizedBox(height: 16),
              Text('#${e.day.tokenNo} · ${e.seeker?.name ?? 'Deleted account'}', style: text.titleMedium),
              Text('${e.roleName}${e.slot == null ? '' : ' · slot ${e.slot!.number}, ${e.slot!.label}'}'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  EnrollmentStatusPill(status: e.status, waitlistPosition: e.waitlistPosition),
                  if (e.day.checkedIn)
                    const StatusPill(label: 'Checked in', tone: PillTone.good, icon: Icons.how_to_reg),
                ],
              ),
              const SizedBox(height: 12),
              if (e.status != 'CONFIRMED')
                const Text("Only confirmed candidates can be checked in. Approve them first if they're pending.")
              else if (e.day.checkedIn)
                OutlinedButton(onPressed: _busy ? null : () => _checkIn(false), child: const Text('Undo check-in'))
              else
                FilledButton.icon(
                  icon: const Icon(Icons.how_to_reg),
                  onPressed: _busy ? null : () => _checkIn(true),
                  label: const Text('Check in'),
                ),
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }
}

/// The drive's outcome at a glance, publishing to candidates, and the full export.
class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, required this.drive});

  final Drive drive;

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  bool _busy = false;

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _publish(DriveResults r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(r.publishedAt == null ? 'Publish results?' : 'Notify again?'),
        content: Text(
          [
            'Every candidate with an outcome is notified and sees it in the app.',
            if (r.pendingDecisions > 0)
              '${r.pendingDecisions} candidates who came have no outcome yet; they will not be notified.',
            'Later changes reach the candidate straight away.',
          ].join(' '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Publish')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(recruiterApiProvider).publishResults(widget.drive.id);
      ref.invalidate(driveResultsProvider(widget.drive.id));
      _say('Results published. Candidates have been notified.');
    } catch (e) {
      _say(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(recruiterApiProvider).exportCsv(widget.drive.id);
      if (!mounted) return;
      final name = 'drive-${formatDate(widget.drive.date).replaceAll(' ', '-').toLowerCase()}.csv';
      saveOrExplain(context, name, Uint8List.fromList(bytes), 'text/csv');
    } catch (e) {
      _say(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copySelected(DriveResults r) => copyText(
    context,
    [
      '${widget.drive.companyName} · ${widget.drive.title} · ${formatDate(widget.drive.date)}',
      'Selected candidates:',
      for (final s in r.selected) '#${s.tokenNo} ${s.name} (${s.roleName})',
    ].join('\n'),
    'List',
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final value = ref.watch(driveResultsProvider(widget.drive.id));
    return Scaffold(
      appBar: AppBar(title: const Text('Results')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: value.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(friendlyError(e))),
              data: (r) => RefreshIndicator(
                onRefresh: () => ref.refresh(driveResultsProvider(widget.drive.id).future),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                  children: [
                    Text(widget.drive.title, style: text.titleLarge),
                    Text(formatDate(widget.drive.date)),
                    const SizedBox(height: 12),
                    Card(
                      color: r.publishedAt == null ? null : Brand.lime.withValues(alpha: 0.18),
                      child: ListTile(
                        leading: Icon(r.publishedAt == null ? Icons.lock_outline : Icons.campaign_outlined),
                        title: Text(
                          r.publishedAt == null ? 'Not published yet' : 'Published ${formatWhen(r.publishedAt!)}',
                        ),
                        subtitle: Text(
                          r.publishedAt == null
                              ? 'Candidates see their result once you publish.'
                              : 'Candidates can see their results. Changes reach them straight away.',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          icon: const Icon(Icons.send_outlined),
                          label: Text(r.publishedAt == null ? 'Publish results' : 'Notify again'),
                          onPressed: _busy ? null : () => _publish(r),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Export all (CSV)'),
                          onPressed: _busy ? null : _export,
                        ),
                        if (r.selected.isNotEmpty)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.copy_rounded),
                            label: const Text('Copy selected list'),
                            onPressed: () => _copySelected(r),
                          ),
                      ],
                    ),
                    if (r.pendingDecisions > 0) ...[
                      const SizedBox(height: 12),
                      StatusPill(
                        label: '${r.pendingDecisions} checked in with no outcome yet',
                        tone: PillTone.warn,
                        icon: Icons.priority_high,
                      ),
                    ],
                    const SectionTitle('By role'),
                    for (final role in r.roles)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(role.roleName, style: text.titleMedium),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  StatusPill(label: '${role.openings} openings', tone: PillTone.muted),
                                  StatusPill(label: '${role.confirmed} confirmed', tone: PillTone.info),
                                  StatusPill(label: '${role.checkedIn} came', tone: PillTone.info),
                                  StatusPill(label: '${role.selected} selected', tone: PillTone.good),
                                  StatusPill(label: '${role.onHold} on hold', tone: PillTone.warn),
                                  StatusPill(label: '${role.notSelected} not selected', tone: PillTone.muted),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    SectionTitle('Selected (${r.selected.length})'),
                    if (r.selected.isEmpty)
                      const Text('No one marked as selected yet. Use "Assess" on each candidate.')
                    else
                      Card(
                        child: Column(
                          children: [
                            for (final s in r.selected)
                              ListTile(
                                leading: CircleAvatar(child: Text('${s.tokenNo}')),
                                title: Text(s.name),
                                subtitle: Text(
                                  [s.roleName, if (s.note != null && s.note!.isNotEmpty) s.note!].join(' · '),
                                ),
                                trailing: s.rating == null ? null : Text('${'★' * s.rating!}${'☆' * (5 - s.rating!)}'),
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
      ),
    );
  }
}
