import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/form_page.dart';
import '../cv/cv_api.dart';
import '../cv/cv_card.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../profile/code_picker.dart';
import '../profile/profile_api.dart';
import 'drive_form_screen.dart';

/// Post or edit a job opening (D-84): no day, venue or seats, just the job and who fits it.
class JobFormScreen extends ConsumerStatefulWidget {
  const JobFormScreen({super.key, this.existing});

  final Drive? existing;

  @override
  ConsumerState<JobFormScreen> createState() => _JobFormScreenState();
}

class _JobFormScreenState extends ConsumerState<JobFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Drive? e = widget.existing;
  late final DriveRole? _role = e?.roles.firstOrNull;
  late final _title = TextEditingController(text: e?.title ?? '');
  late final _description = TextEditingController(text: e?.description ?? '');
  late final _salary = TextEditingController(text: e?.salary ?? '');
  late final _openings = TextEditingController(text: '${_role?.openings ?? 1}');
  late final _experience = TextEditingController(
    text: (_role?.minExperienceMonths ?? 0) == 0 ? '' : '${_role!.minExperienceMonths}',
  );
  late final _minPct = TextEditingController(text: _role?.minPct == null ? '' : _pct(_role!.minPct!));
  late final _years = TextEditingController(text: _role?.batchYears.join(', ') ?? '');
  late String _type = e?.employmentType ?? 'FULL_TIME';
  late String _mode = e?.workMode ?? 'ONSITE';
  late String? _city = (e?.venueCity.isEmpty ?? true) ? null : e!.venueCity;
  late DateTime _closes = e?.date ?? DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 30));
  late final Set<String> _degrees = {...?_role?.degrees.map((d) => d.code)};
  late final Set<String> _branches = {...?_role?.branches.map((d) => d.code)};
  late final Set<String> _required = {...?_role?.requiredSkills.map((d) => d.code)};
  late final Set<String> _preferred = {...?_role?.preferredSkills.map((d) => d.code)};
  Map<String, String> _serverErrors = const {};
  String? _error;
  bool _busy = false;

  /// Candidates were matched against these, so they stay as published.
  bool get _locked => e != null && !e!.isDraft;

  static String _pct(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  @override
  void dispose() {
    for (final c in [_title, _description, _salary, _openings, _experience, _minPct, _years]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _body() => {
    'title': _title.text.trim(),
    'description': _description.text.trim(),
    'employmentType': _type,
    'workMode': _mode,
    'city': _mode == 'REMOTE' ? null : _city,
    'salary': _salary.text.trim(),
    'closesOn': '${_closes.year}-${_closes.month.toString().padLeft(2, '0')}-${_closes.day.toString().padLeft(2, '0')}',
    'openings': int.tryParse(_openings.text.trim()),
    'minExperienceMonths': int.tryParse(_experience.text.trim()) ?? 0,
    'minPct': double.tryParse(_minPct.text.trim()),
    'degrees': _degrees.toList(),
    'branches': _branches.toList(),
    'batchYears': _years.text.split(RegExp('[ ,]+')).map(int.tryParse).whereType<int>().toList(),
    'requiredSkills': _required.toList(),
    'preferredSkills': _preferred.toList(),
  };

  String? _err(String key) => _serverErrors[key];

  Future<void> _save({required bool publish}) async {
    setState(() {
      _serverErrors = const {};
      _error = null;
    });
    final valid = _form.currentState!.validate();
    final missing = [
      if (_mode != 'REMOTE' && _city == null) 'the city',
      if (_required.isEmpty) 'at least one required skill',
    ];
    if (!valid || missing.isNotEmpty) {
      setState(
        () =>
            _error = missing.isEmpty ? 'Please check the highlighted fields.' : 'Please add ${missing.join(' and ')}.',
      );
      return;
    }
    setState(() => _busy = true);
    final api = ref.read(recruiterApiProvider);
    try {
      var job = e == null ? await api.createJob(_body()) : await api.updateJob(e!.id, _body());
      if (publish && job.isDraft) job = await api.publish(job.id);
      ref.invalidate(recruiterDrivesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(publish ? 'Job published. Candidates can apply now.' : 'Saved')));
      if (e == null) {
        context.pushReplacement('/recruiter/drives/${job.id}');
      } else {
        context.pop();
      }
    } catch (err) {
      final fields = apiFieldErrors(err);
      setState(() {
        _serverErrors = fields;
        _error = fields.isEmpty ? friendlyError(err) : 'Please check: ${fields.values.toSet().join('; ')}';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCodes(String title, List<CodeOption> all, Set<String> into) async {
    final picked = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => MultiCodePicker(title: title, options: all, initial: into),
    );
    _keep(picked, into);
  }

  Future<void> _pickSkills(String title, Set<String> into) async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SkillEditor(initial: into, title: title),
    );
    _keep(picked, into);
  }

  void _keep(Iterable<String>? picked, Set<String> into) {
    if (picked == null || !mounted) return;
    setState(
      () => into
        ..clear()
        ..addAll(picked),
    );
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(profileOptionsProvider).value;
    final skills = {for (final s in ref.watch(skillTaxonomyProvider).value ?? const <SkillTag>[]) s.code: s.name};
    final degreeNames = {for (final d in options?.degrees ?? const <CodeOption>[]) d.code: d.name};
    final branchNames = {for (final d in options?.branches ?? const <CodeOption>[]) d.code: d.name};
    String names(Set<String> codes, Map<String, String> n, String empty) =>
        codes.isEmpty ? empty : codes.map((c) => n[c] ?? c).join(', ');
    final text = Theme.of(context).textTheme;
    final today = DateUtils.dateOnly(DateTime.now());
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return Scaffold(
      appBar: AppBar(title: Text(e == null ? 'New job' : 'Edit job')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (_error != null) ErrorBanner(_error!),
                  const FormSection('The job'),
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Job title', hintText: 'Backend Developer'),
                    maxLength: 120,
                    forceErrorText: _err('title'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Enter the job title' : null,
                  ),
                  TextFormField(
                    controller: _description,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'What the person will do, the team, and what you offer',
                      alignLabelWithHint: true,
                    ),
                    minLines: 4,
                    maxLines: 12,
                    maxLength: 4000,
                    forceErrorText: _err('description'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Describe the job' : null,
                  ),
                  Text('Job type', style: text.labelLarge),
                  const SizedBox(height: 4),
                  _choices(employmentTypes, _type, (v) => _type = v),
                  const SizedBox(height: 12),
                  Text('Where', style: text.labelLarge),
                  const SizedBox(height: 4),
                  _choices(workModes, _mode, (v) => _mode = v),
                  const SizedBox(height: 12),
                  if (_mode != 'REMOTE' && options != null) ...[
                    CodePickerField(
                      label: 'City',
                      options: options.cities.where((c) => !c.isOther).toList(),
                      value: _city,
                      errorText: _err('city'),
                      searchHint: 'Search city or state',
                      showGroup: true,
                      onChanged: (c) => setState(() => _city = c),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _salary,
                    decoration: const InputDecoration(labelText: 'Pay (optional)', hintText: '6 to 9 LPA'),
                    maxLength: 100,
                    forceErrorText: _err('salary'),
                  ),
                  TextFormField(
                    controller: _openings,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Openings'),
                    forceErrorText: _err('openings'),
                    validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'At least 1' : null,
                  ),
                  const SizedBox(height: 12),
                  PickerTile(
                    icon: Icons.event,
                    label: 'Last day to apply',
                    value: formatDate(_closes),
                    error: _err('closesOn'),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _closes.isBefore(today) ? today : _closes,
                        firstDate: today,
                        lastDate: today.add(const Duration(days: 365)),
                      );
                      if (d != null) setState(() => _closes = d);
                    },
                  ),
                  const FormSection('Who fits'),
                  if (_locked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('Skills and eligibility are locked once a job is published.', style: text.bodyMedium),
                    ),
                  ChoiceTile(
                    label: 'Required skills',
                    value: names(_required, skills, 'Choose at least one'),
                    error: _err('requiredSkills'),
                    enabled: !_locked,
                    onTap: () => _pickSkills('Required skills', _required),
                  ),
                  ChoiceTile(
                    label: 'Preferred skills',
                    value: names(_preferred, skills, 'None'),
                    error: _err('preferredSkills'),
                    enabled: !_locked,
                    onTap: () => _pickSkills('Preferred skills', _preferred),
                  ),
                  TextFormField(
                    controller: _experience,
                    enabled: !_locked,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Minimum experience (optional)', suffixText: 'months'),
                    forceErrorText: _err('minExperienceMonths'),
                  ),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Eligibility rules (optional)'),
                    subtitle: const Text("People who don't meet these can't apply. Leave them empty for anyone."),
                    childrenPadding: const EdgeInsets.only(top: 8),
                    maintainState: true,
                    children: [
                      ChoiceTile(
                        label: 'Degrees',
                        value: names(_degrees, degreeNames, 'Any degree'),
                        error: _err('degrees'),
                        enabled: !_locked && options != null,
                        onTap: () =>
                            _pickCodes('Degrees', options!.degrees.where((d) => !d.isOther).toList(), _degrees),
                      ),
                      ChoiceTile(
                        label: 'Branches',
                        value: names(_branches, branchNames, 'Any branch'),
                        error: _err('branches'),
                        enabled: !_locked && options != null,
                        onTap: () =>
                            _pickCodes('Branches', options!.branches.where((d) => !d.isOther).toList(), _branches),
                      ),
                      TextFormField(
                        controller: _years,
                        enabled: !_locked,
                        decoration: const InputDecoration(labelText: 'Passing years', hintText: '2025, 2026'),
                        forceErrorText: _err('batchYears'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _minPct,
                        enabled: !_locked,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Minimum percentage', suffixText: '%'),
                        forceErrorText: _err('minPct'),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          final n = double.tryParse(t);
                          return t.isEmpty || (n != null && n >= 0 && n <= 100) ? null : 'Enter a number from 0 to 100';
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (!_locked) ...[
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
      ),
    );
  }

  Widget _choices(Map<String, String> all, String value, ValueChanged<String> set) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final o in all.entries)
        ChoiceChip(label: Text(o.value), selected: value == o.key, onSelected: (_) => setState(() => set(o.key))),
    ],
  );
}
