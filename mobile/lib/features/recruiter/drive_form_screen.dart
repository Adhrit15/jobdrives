import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/form_page.dart';
import '../../core/widgets/motion.dart';
import '../cv/cv_api.dart';
import '../cv/cv_card.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../profile/code_picker.dart';
import '../profile/profile_api.dart';

class _RoleDraft {
  _RoleDraft({DriveRole? from})
    : name = TextEditingController(text: from?.name ?? ''),
      description = TextEditingController(text: from?.description ?? ''),
      openings = TextEditingController(text: from == null ? '' : '${from.openings}'),
      minExperience = TextEditingController(
        text: from == null || from.minExperienceMonths == 0 ? '' : '${from.minExperienceMonths}',
      ),
      minPct = TextEditingController(text: from?.minPct == null ? '' : _pct(from!.minPct!)),
      batchYears = TextEditingController(text: from?.batchYears.join(', ') ?? ''),
      degrees = {...?from?.degrees.map((d) => d.code)},
      branches = {...?from?.branches.map((d) => d.code)},
      required = {...?from?.requiredSkills.map((d) => d.code)},
      preferred = {...?from?.preferredSkills.map((d) => d.code)};

  final TextEditingController name, description, openings, minExperience, minPct, batchYears;
  Set<String> degrees, branches, required, preferred;

  static String _pct(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  void dispose() {
    for (final c in [name, description, openings, minExperience, minPct, batchYears]) {
      c.dispose();
    }
  }

  Map<String, dynamic> toJson() => {
    'name': name.text.trim(),
    'description': description.text.trim(),
    'openings': int.tryParse(openings.text.trim()),
    'minExperienceMonths': int.tryParse(minExperience.text.trim()) ?? 0,
    'minPct': minPct.text.trim().isEmpty ? null : double.tryParse(minPct.text.trim()),
    'degrees': degrees.toList(),
    'branches': branches.toList(),
    'batchYears': batchYears.text
        .split(RegExp('[ ,]+'))
        .where((s) => s.isNotEmpty)
        .map(int.tryParse)
        .whereType<int>()
        .toList(),
    'requiredSkills': required.toList(),
    'preferredSkills': preferred.toList(),
  };
}

class _FaqDraft {
  _FaqDraft([Faq? f])
    : question = TextEditingController(text: f?.question ?? ''),
      answer = TextEditingController(text: f?.answer ?? '');
  final TextEditingController question, answer;
  void dispose() {
    question.dispose();
    answer.dispose();
  }
}

/// Create or edit a drive. Built for a 360dp phone: one column, big targets, sections.
class DriveFormScreen extends ConsumerStatefulWidget {
  const DriveFormScreen({super.key, this.existing});

  final Drive? existing;

  @override
  ConsumerState<DriveFormScreen> createState() => _DriveFormScreenState();
}

class _DriveFormScreenState extends ConsumerState<DriveFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Drive? e = widget.existing;
  late final _title = TextEditingController(text: e?.title ?? '');
  late final _description = TextEditingController(text: e?.description ?? '');
  late final _venueName = TextEditingController(text: e?.venueName ?? '');
  late final _venueAddress = TextEditingController(text: e?.venueAddress ?? '');
  late final _cap = TextEditingController(text: e == null ? '' : '${e!.enrollmentCap}');
  late final _bring = TextEditingController(
    text: e?.whatToBring ?? 'Two copies of your CV, a photo ID, and your mark sheets.',
  );
  late final _process = TextEditingController(text: e?.selectionProcess ?? '');
  late final _contact = TextEditingController(text: e?.contactNote ?? '');
  late final _mapUrl = TextEditingController(text: e?.mapUrl ?? '');
  late String? _city = e?.venueCity;
  late DateTime? _date = e?.date;
  // A new drive runs 9 to 5 by default, with people asked to report half an hour early.
  late TimeOfDay? _reporting = e == null ? const TimeOfDay(hour: 8, minute: 30) : _parse(e!.reportingTime);
  late TimeOfDay? _start = e == null ? const TimeOfDay(hour: 9, minute: 0) : _parse(e!.startTime);
  late TimeOfDay? _end = e == null ? const TimeOfDay(hour: 17, minute: 0) : _parse(e!.endTime);
  late final _slotSize = TextEditingController(text: '${e?.slotSize ?? 10}');
  late bool _manual = e?.manualApproval ?? false;
  late final List<_RoleDraft> _roles = e == null ? [_RoleDraft()] : [for (final r in e!.roles) _RoleDraft(from: r)];
  late final List<_FaqDraft> _faqs = e == null ? [] : [for (final f in e!.faqs) _FaqDraft(f)];
  Map<String, String> _serverErrors = const {};
  String? _error;
  bool _busy = false;

  bool get _rolesLocked => e != null && !e!.isDraft;

  static TimeOfDay _parse(String hhmmss) {
    final p = hhmmss.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  static String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _venueName,
      _venueAddress,
      _cap,
      _slotSize,
      _bring,
      _process,
      _contact,
      _mapUrl,
    ]) {
      c.dispose();
    }
    for (final r in _roles) {
      r.dispose();
    }
    for (final f in _faqs) {
      f.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _body() => {
    'title': _title.text.trim(),
    'description': _description.text.trim(),
    'venueName': _venueName.text.trim(),
    'venueAddress': _venueAddress.text.trim(),
    'venueCity': _city,
    'date': _date == null
        ? null
        : '${_date!.year}-${_date!.month.toString().padLeft(2, '0')}-${_date!.day.toString().padLeft(2, '0')}',
    'startTime': _start == null ? null : _hhmm(_start!),
    'reportingTime': _reporting == null ? null : _hhmm(_reporting!),
    'endTime': _end == null ? null : _hhmm(_end!),
    'enrollmentCap': int.tryParse(_cap.text.trim()),
    'slotSize': int.tryParse(_slotSize.text.trim()),
    'approvalMode': _manual ? 'MANUAL' : 'AUTO',
    'whatToBring': _bring.text.trim(),
    'selectionProcess': _process.text.trim(),
    'contactNote': _contact.text.trim(),
    'mapUrl': _mapUrl.text.trim().isEmpty ? null : _mapUrl.text.trim(),
    'roles': [for (final r in _roles) r.toJson()],
    'faqs': [
      for (final f in _faqs)
        if (f.question.text.trim().isNotEmpty || f.answer.text.trim().isNotEmpty)
          {'question': f.question.text.trim(), 'answer': f.answer.text.trim()},
    ],
  };

  String? _err(String key) => _serverErrors[key];

  Future<void> _save({required bool publish}) async {
    setState(() {
      _serverErrors = const {};
      _error = null;
    });
    final valid = _form.currentState!.validate();
    final missing = <String>[
      if (_date == null) 'the date',
      if (_city == null) 'the city',
      for (var i = 0; i < _roles.length; i++)
        if (_roles[i].required.isEmpty) 'required skills for role ${i + 1}',
    ];
    if (!valid || missing.isNotEmpty) {
      setState(
        () => _error = missing.isEmpty ? 'Please check the highlighted fields.' : 'Please add ${missing.join(', ')}.',
      );
      return;
    }
    setState(() => _busy = true);
    final api = ref.read(recruiterApiProvider);
    try {
      var drive = e == null ? await api.create(_body()) : await api.update(e!.id, _body());
      if (publish && drive.isDraft) drive = await api.publish(drive.id);
      ref.invalidate(recruiterDrivesProvider);
      ref.invalidate(recruiterDriveProvider(drive.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(publish ? 'Drive published. Candidates can enroll now.' : 'Saved')));
      if (e == null) {
        context.pushReplacement('/recruiter/drives/${drive.id}');
      } else {
        context.pop();
      }
    } catch (err) {
      final fields = apiFieldErrors(err);
      setState(() {
        _serverErrors = fields;
        _error = fields.isEmpty
            ? friendlyError(err)
            : 'Please check: ${fields.entries.map((x) => x.value).toSet().join('; ')}';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(profileOptionsProvider).value;
    final text = Theme.of(context).textTheme;
    final today = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: Text(e == null ? 'New drive' : 'Edit drive')),
      body: SafeArea(
        child: PageWidth(
          max: 640,
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (_error != null) ErrorBanner(_error!),
                FormSection('Basics'),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Drive title', hintText: 'Walk-in drive for freshers'),
                  maxLength: 120,
                  forceErrorText: _err('title'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter a title' : null,
                ),
                TextFormField(
                  controller: _description,
                  decoration: const InputDecoration(labelText: 'Description', alignLabelWithHint: true),
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 4000,
                  forceErrorText: _err('description'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Describe the drive' : null,
                ),
                FormSection('When and where'),
                PickerTile(
                  icon: Icons.event,
                  label: 'Date',
                  value: _date == null ? 'Choose the date' : formatDate(_date!),
                  error: _err('date'),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date ?? today.add(const Duration(days: 7)),
                      firstDate: today,
                      lastDate: today.add(const Duration(days: 365)),
                    );
                    if (d != null) setState(() => _date = d);
                  },
                ),
                Row(
                  children: [
                    Expanded(
                      child: PickerTile(
                        icon: Icons.login,
                        label: 'Reporting time',
                        value: _reporting == null ? '—' : formatTime('${_hhmm(_reporting!)}:00'),
                        error: _err('reportingTime'),
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: _reporting ?? const TimeOfDay(hour: 9, minute: 0),
                          );
                          if (t != null) setState(() => _reporting = t);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PickerTile(
                        icon: Icons.schedule,
                        label: 'Starts at',
                        value: _start == null ? '—' : formatTime('${_hhmm(_start!)}:00'),
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: _start ?? const TimeOfDay(hour: 9, minute: 0),
                          );
                          if (t != null) setState(() => _start = t);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PickerTile(
                        icon: Icons.flag_outlined,
                        label: 'Ends at',
                        value: _end == null ? '—' : formatTime('${_hhmm(_end!)}:00'),
                        error: _err('endTime'),
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: _end ?? const TimeOfDay(hour: 17, minute: 0),
                          );
                          if (t != null) setState(() => _end = t);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _venueName,
                  decoration: const InputDecoration(labelText: 'Venue name', hintText: 'Wipro Electronic City Campus'),
                  forceErrorText: _err('venueName'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the venue name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _venueAddress,
                  decoration: const InputDecoration(labelText: 'Venue address'),
                  minLines: 1,
                  maxLines: 3,
                  forceErrorText: _err('venueAddress'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the venue address' : null,
                ),
                const SizedBox(height: 12),
                if (options != null)
                  CodePickerField(
                    label: 'City',
                    options: options.cities.where((c) => !c.isOther).toList(),
                    value: _city,
                    errorText: _err('venueCity'),
                    searchHint: 'Search city or state',
                    showGroup: true,
                    onChanged: (c) => setState(() => _city = c),
                  ),
                FormSection('Capacity'),
                TextFormField(
                  controller: _cap,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Enrollment cap',
                    helperText: 'The most people who can enroll. For example 100 for 10 openings.',
                    helperMaxLines: 2,
                  ),
                  forceErrorText: _err('enrollmentCap'),
                  onChanged: (_) => setState(() {}),
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Enter the enrollment cap' : null,
                ),
                FormSection('Interview slots'),
                TextFormField(
                  controller: _slotSize,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'People per slot',
                    helperText:
                        'The day from start to end is split into slots this size. Whoever enrolls first gets '
                        'the earliest free slot.',
                    helperMaxLines: 3,
                  ),
                  forceErrorText: _err('slotSize'),
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    final n = int.tryParse(v ?? '') ?? 0;
                    return n < 1 || n > 100 ? 'Enter a number from 1 to 100' : null;
                  },
                ),
                const SizedBox(height: 8),
                _SlotPreview(
                  start: _start,
                  end: _end,
                  cap: int.tryParse(_cap.text.trim()),
                  size: int.tryParse(_slotSize.text.trim()),
                ),
                if (e != null && !e!.isDraft)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Changing the hours, the cap or people per slot plans every slot again. Candidates whose '
                      'time moves get a notification.',
                      style: text.bodySmall,
                    ),
                  ),
                const SizedBox(height: 12),
                Text('Approval', style: text.labelLarge),
                const SizedBox(height: 4),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Automatic'), icon: Icon(Icons.bolt)),
                    ButtonSegment(value: true, label: Text('I approve each'), icon: Icon(Icons.how_to_reg)),
                  ],
                  selected: {_manual},
                  onSelectionChanged: (s) => setState(() => _manual = s.first),
                ),
                FormSection('Roles'),
                if (_rolesLocked)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('Roles and eligibility are locked once a drive is published.', style: text.bodyMedium),
                  ),
                for (var i = 0; i < _roles.length; i++)
                  _RoleEditor(
                    key: ObjectKey(_roles[i]),
                    index: i,
                    draft: _roles[i],
                    locked: _rolesLocked,
                    errors: _serverErrors,
                    options: options,
                    onRemove: _roles.length > 1 && !_rolesLocked
                        ? () => setState(() => _roles.removeAt(i).dispose())
                        : null,
                    onChanged: () => setState(() {}),
                  ),
                if (!_rolesLocked && _roles.length < 10)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _roles.add(_RoleDraft())),
                    icon: const Icon(Icons.add),
                    label: const Text('Add another role'),
                  ),
                FormSection('For candidates'),
                Text('What people ask most before a walk-in. All optional.', style: text.bodyMedium),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _bring,
                  decoration: const InputDecoration(labelText: 'What to bring', alignLabelWithHint: true),
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  forceErrorText: _err('whatToBring'),
                ),
                TextFormField(
                  controller: _process,
                  decoration: const InputDecoration(
                    labelText: 'How selection works',
                    hintText: 'e.g. Aptitude test, then technical interview, then HR. Results the same evening.',
                    alignLabelWithHint: true,
                  ),
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 1000,
                  forceErrorText: _err('selectionProcess'),
                ),
                TextFormField(
                  controller: _contact,
                  decoration: const InputDecoration(
                    labelText: 'Help on the day',
                    hintText: 'e.g. Ask for the HR desk at gate 2',
                  ),
                  maxLength: 300,
                  forceErrorText: _err('contactNote'),
                ),
                TextFormField(
                  controller: _mapUrl,
                  decoration: const InputDecoration(labelText: 'Map link', hintText: 'https://maps.app.goo.gl/...'),
                  keyboardType: TextInputType.url,
                  forceErrorText: _err('mapUrl'),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty) return null;
                    final u = Uri.tryParse(t);
                    return u != null && (u.scheme == 'https' || u.scheme == 'http') && u.host.isNotEmpty
                        ? null
                        : 'Paste a full link starting with https://';
                  },
                ),
                FormSection('Questions and answers'),
                Text('Shown to candidates before they enroll.', style: text.bodyMedium),
                const SizedBox(height: 8),
                for (var i = 0; i < _faqs.length; i++)
                  Card(
                    key: ObjectKey(_faqs[i]),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _faqs[i].question,
                            decoration: InputDecoration(
                              labelText: 'Question ${i + 1}',
                              suffixIcon: IconButton(
                                tooltip: 'Remove question ${i + 1}',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => setState(() => _faqs.removeAt(i).dispose()),
                              ),
                            ),
                            validator: (v) => _faqs[i].answer.text.trim().isNotEmpty && (v ?? '').trim().isEmpty
                                ? 'Enter the question'
                                : null,
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _faqs[i].answer,
                            decoration: const InputDecoration(labelText: 'Answer'),
                            minLines: 1,
                            maxLines: 4,
                            validator: (v) => _faqs[i].question.text.trim().isNotEmpty && (v ?? '').trim().isEmpty
                                ? 'Enter the answer'
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _faqs.add(_FaqDraft())),
                  icon: const Icon(Icons.add_comment_outlined),
                  label: const Text('Add a question'),
                ),
                const SizedBox(height: 24),
                if (e == null || e!.isDraft) ...[
                  BusyButton(label: 'Save and publish', busy: _busy, onPressed: () => _save(publish: true)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _save(publish: false),
                    child: const Text('Save as draft'),
                  ),
                ] else
                  BusyButton(label: 'Save changes', busy: _busy, onPressed: () => _save(publish: false)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FormSection extends StatelessWidget {
  const FormSection(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
  );
}

class PickerTile extends StatelessWidget {
  const PickerTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.error,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final String? error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), errorText: error),
        child: Text(value),
      ),
    ),
  );
}

class _RoleEditor extends ConsumerWidget {
  const _RoleEditor({
    super.key,
    required this.index,
    required this.draft,
    required this.locked,
    required this.errors,
    required this.options,
    required this.onRemove,
    required this.onChanged,
  });

  final int index;
  final _RoleDraft draft;
  final bool locked;
  final Map<String, String> errors;
  final ProfileOptions? options;
  final VoidCallback? onRemove;
  final VoidCallback onChanged;

  String? _e(String f) => errors['roles[$index].$f'];

  Future<void> _pickCodes(BuildContext context, String title, List<CodeOption> all, Set<String> into) async {
    final picked = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => MultiCodePicker(title: title, options: all, initial: into),
    );
    if (picked != null) {
      into
        ..clear()
        ..addAll(picked);
      onChanged();
    }
  }

  Future<void> _pickSkills(BuildContext context, String title, Set<String> into) async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SkillEditor(initial: into, title: title),
    );
    if (picked != null) {
      into
        ..clear()
        ..addAll(picked);
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skills = {for (final s in ref.watch(skillTaxonomyProvider).value ?? const <SkillTag>[]) s.code: s.name};
    final degreeNames = {for (final d in options?.degrees ?? const <CodeOption>[]) d.code: d.name};
    final branchNames = {for (final d in options?.branches ?? const <CodeOption>[]) d.code: d.name};
    String names(Set<String> codes, Map<String, String> n, String empty) =>
        codes.isEmpty ? empty : codes.map((c) => n[c] ?? c).join(', ');
    final text = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Role ${index + 1}', style: text.titleMedium)),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Remove role ${index + 1}',
                    onPressed: onRemove,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: draft.name,
              enabled: !locked,
              decoration: const InputDecoration(labelText: 'Role name', hintText: 'Java Developer'),
              forceErrorText: _e('name'),
              validator: (v) => v == null || v.trim().isEmpty ? 'Enter the role name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: draft.description,
              enabled: !locked,
              decoration: const InputDecoration(labelText: 'What the role involves (optional)'),
              minLines: 1,
              maxLines: 4,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: draft.openings,
                    enabled: !locked,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Openings'),
                    forceErrorText: _e('openings'),
                    validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'At least 1' : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: draft.minExperience,
                    enabled: !locked,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Min experience', suffixText: 'months'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Eligibility (leave empty for anyone)', style: text.labelLarge),
            const SizedBox(height: 8),
            TextFormField(
              controller: draft.minPct,
              enabled: !locked,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Minimum aggregate', suffixText: '%'),
              forceErrorText: _e('minPct'),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final p = double.tryParse(v.trim());
                return p == null || p < 0 || p > 100 ? 'Enter a percentage from 0 to 100' : null;
              },
            ),
            const SizedBox(height: 8),
            ChoiceTile(
              label: 'Degrees',
              value: names(draft.degrees, degreeNames, 'Any degree'),
              error: _e('degrees'),
              enabled: !locked && options != null,
              onTap: () =>
                  _pickCodes(context, 'Degrees', options!.degrees.where((d) => !d.isOther).toList(), draft.degrees),
            ),
            ChoiceTile(
              label: 'Branches',
              value: names(draft.branches, branchNames, 'Any branch'),
              error: _e('branches'),
              enabled: !locked && options != null,
              onTap: () =>
                  _pickCodes(context, 'Branches', options!.branches.where((d) => !d.isOther).toList(), draft.branches),
            ),
            TextFormField(
              controller: draft.batchYears,
              enabled: !locked,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Passing years', hintText: '2025, 2026'),
              forceErrorText: _e('batchYears'),
            ),
            const SizedBox(height: 16),
            Text('Skills', style: text.labelLarge),
            const SizedBox(height: 8),
            ChoiceTile(
              label: 'Required skills',
              value: names(draft.required, skills, 'Choose at least one'),
              error: _e('requiredSkills'),
              enabled: !locked,
              onTap: () => _pickSkills(context, 'Required skills', draft.required),
            ),
            ChoiceTile(
              label: 'Preferred skills',
              value: names(draft.preferred, skills, 'None'),
              error: _e('preferredSkills'),
              enabled: !locked,
              onTap: () => _pickSkills(context, 'Preferred skills', draft.preferred),
            ),
          ],
        ),
      ),
    );
  }
}

class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    required this.enabled,
    this.error,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool enabled;
  final String? error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          enabled: enabled,
          suffixIcon: const Icon(Icons.chevron_right),
        ),
        child: Text(value, maxLines: 3, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}

/// Searchable multi-select of code-list entries.
class MultiCodePicker extends StatefulWidget {
  const MultiCodePicker({super.key, required this.title, required this.options, required this.initial});

  final String title;
  final List<CodeOption> options;
  final Set<String> initial;

  @override
  State<MultiCodePicker> createState() => _MultiCodePickerState();
}

class _MultiCodePickerState extends State<MultiCodePicker> {
  late final Set<String> _chosen = {...widget.initial};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final shown = widget.options.where((o) => _q.isEmpty || o.name.toLowerCase().contains(_q)).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          title: Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          trailing: FilledButton(
            onPressed: () => Navigator.pop(context, _chosen),
            child: Text(_chosen.isEmpty ? 'Any' : 'Done (${_chosen.length})'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            decoration: const InputDecoration(labelText: 'Search', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: shown.length,
            itemBuilder: (_, i) => CheckboxListTile(
              value: _chosen.contains(shown[i].code),
              title: Text(shown[i].name),
              onChanged: (v) => setState(() => v == true ? _chosen.add(shown[i].code) : _chosen.remove(shown[i].code)),
            ),
          ),
        ),
      ],
    );
  }
}

/// "10 slots of about 48 minutes", worked out the same way as the server (D-70).
class _SlotPreview extends StatelessWidget {
  const _SlotPreview({required this.start, required this.end, required this.cap, required this.size});

  final TimeOfDay? start;
  final TimeOfDay? end;
  final int? cap;
  final int? size;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = start, e = end, c = cap, n = size;
    String message;
    var warn = false;
    if (s == null || e == null || c == null || c < 1 || n == null || n < 1) {
      message = 'Enter the cap and people per slot to see the slots.';
    } else {
      final minutes = (e.hour * 60 + e.minute) - (s.hour * 60 + s.minute);
      final slots = (c + n - 1) ~/ n;
      if (minutes <= 0) {
        message = 'The end time must be after the start time.';
        warn = true;
      } else {
        final each = minutes ~/ slots;
        warn = each < 5;
        message = warn
            ? '$slots slots would be under 5 minutes each. Put more people in each slot or end later.'
            : '$slots ${slots == 1 ? 'slot' : 'slots'} of about ${_duration(each)}, up to $n ${n == 1 ? 'person' : 'people'} each.';
      }
    }
    return Row(
      children: [
        Icon(warn ? Icons.warning_amber_rounded : Icons.view_timeline_outlined, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(message, style: text.bodyMedium)),
      ],
    );
  }

  static String _duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60, m = minutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }
}
