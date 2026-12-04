import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/form_page.dart';
import 'code_picker.dart';
import 'profile_api.dart';

/// The profile fields, shared by onboarding and "Your profile". Checks what it can on the
/// device; the server's per-field messages (VALIDATION_FAILED) appear under the same fields.
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, required this.options, required this.onSave, required this.submitLabel, this.initial});

  final ProfileOptions options;
  final SeekerProfile? initial;
  final String submitLabel;

  /// Throws the API error on failure; the form shows it.
  final Future<void> Function(SeekerProfile profile) onSave;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  static final _pctPattern = RegExp(r'^\d{1,3}(\.\d{1,2})?$');
  static const _checkFields = 'Please check the highlighted fields.';

  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.fullName);
  late final _degreeOther = TextEditingController(text: widget.initial?.degreeOther);
  late final _branchOther = TextEditingController(text: widget.initial?.branchOther);
  late final _cityOther = TextEditingController(text: widget.initial?.cityOther);
  late final _year = TextEditingController(text: widget.initial?.batchYear.toString());
  late final _pct = TextEditingController(
    text: widget.initial == null ? '' : formatPercent(widget.initial!.aggregatePct),
  );
  late final _expYears = TextEditingController(text: '${(widget.initial?.experienceMonths ?? 0) ~/ 12}');
  late final _expMonths = TextEditingController(text: '${(widget.initial?.experienceMonths ?? 0) % 12}');
  late final _summary = TextEditingController(text: widget.initial?.experienceSummary);

  late String? _degree = widget.initial?.degreeCode;
  late String? _branch = widget.initial?.branchCode;
  late String? _city = widget.initial?.cityCode;

  /// Field name (as the API names it) -> message. Picker checks and server answers.
  Map<String, String> _errors = {};
  String? _error;
  bool _busy = false;

  /// Same clean-up as the server: trim and collapse runs of spaces.
  static String _tidy(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

  @override
  void dispose() {
    for (final c in [_name, _degreeOther, _branchOther, _cityOther, _year, _pct, _expYears, _expMonths, _summary]) {
      c.dispose();
    }
    super.dispose();
  }

  void _clear(String field) {
    if (_errors.containsKey(field)) setState(() => _errors = Map.of(_errors)..remove(field));
  }

  Future<void> _submit() async {
    final pickerErrors = {
      if (_degree == null) 'degreeCode': 'Choose your degree',
      if (_branch == null) 'branchCode': 'Choose your branch',
      if (_city == null) 'cityCode': 'Choose your city',
    };
    // Server messages are stale once the user tries again; the server re-checks everything.
    setState(() => _errors = pickerErrors);
    final valid = _formKey.currentState!.validate();
    if (!valid || pickerErrors.isNotEmpty) {
      setState(() => _error = _checkFields);
      return;
    }

    String? other(String? code, TextEditingController c) => code == CodeOption.otherCode ? _tidy(c.text) : null;
    final summary = _summary.text.trim();
    final profile = SeekerProfile(
      fullName: _tidy(_name.text),
      degreeCode: _degree!,
      degreeOther: other(_degree, _degreeOther),
      branchCode: _branch!,
      branchOther: other(_branch, _branchOther),
      batchYear: int.parse(_year.text.trim()),
      aggregatePct: double.parse(_pct.text.trim()),
      cityCode: _city!,
      cityOther: other(_city, _cityOther),
      experienceMonths: int.parse(_expYears.text.trim()) * 12 + int.parse(_expMonths.text.trim()),
      experienceSummary: summary.isEmpty ? null : summary,
    );

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(profile);
    } catch (e) {
      final fields = apiFieldErrors(e);
      if (mounted) {
        setState(() {
          _errors = fields;
          _error = fields.isEmpty ? friendlyError(e) : _checkFields;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.options;
    final digitsOnly = [FilteringTextInputFormatter.digitsOnly];

    Widget otherField(String field, String label, TextEditingController c) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextFormField(
        controller: c,
        maxLength: 60,
        decoration: InputDecoration(labelText: label),
        forceErrorText: _errors[field],
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => _clear(field),
        validator: (v) => (v ?? '').trim().isEmpty ? 'Fill this in, or choose from the list' : null,
      ),
    );

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Section('About you'),
          TextFormField(
            controller: _name,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Full name', helperText: 'As on your marksheet'),
            forceErrorText: _errors['fullName'],
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.next,
            onChanged: (_) => _clear('fullName'),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return 'Enter your full name';
              if (!RegExp(r'\p{L}', unicode: true).hasMatch(t)) return 'Enter your name using letters';
              return null;
            },
          ),
          const _Section('Education'),
          CodePickerField(
            label: 'Degree',
            options: o.degrees,
            value: _degree,
            errorText: _errors['degreeCode'],
            onChanged: (v) => setState(() {
              _degree = v;
              _errors = Map.of(_errors)..remove('degreeCode');
            }),
          ),
          if (_degree == CodeOption.otherCode) otherField('degreeOther', 'Your degree', _degreeOther),
          const SizedBox(height: 16),
          CodePickerField(
            label: 'Branch or specialisation',
            options: o.branches,
            value: _branch,
            errorText: _errors['branchCode'],
            onChanged: (v) => setState(() {
              _branch = v;
              _errors = Map.of(_errors)..remove('branchCode');
            }),
          ),
          if (_branch == CodeOption.otherCode) otherField('branchOther', 'Your branch', _branchOther),
          const SizedBox(height: 16),
          TextFormField(
            controller: _year,
            decoration: InputDecoration(
              labelText: 'Year of passing',
              helperText: 'Expected year if you are still studying',
              hintText: '${o.maxBatchYear - 4}',
            ),
            forceErrorText: _errors['batchYear'],
            keyboardType: TextInputType.number,
            inputFormatters: [...digitsOnly, LengthLimitingTextInputFormatter(4)],
            textInputAction: TextInputAction.next,
            onChanged: (_) => _clear('batchYear'),
            validator: (v) {
              final y = int.tryParse((v ?? '').trim());
              if (y == null) return 'Enter your year of passing';
              if (y < o.minBatchYear || y > o.maxBatchYear) {
                return 'Enter a year from ${o.minBatchYear} to ${o.maxBatchYear}';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _pct,
            decoration: const InputDecoration(
              labelText: 'Aggregate percentage',
              suffixText: '%',
              helperText: "Have a CGPA? Convert it with your university's formula.",
              helperMaxLines: 3,
            ),
            forceErrorText: _errors['aggregatePct'],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            textInputAction: TextInputAction.next,
            onChanged: (_) => _clear('aggregatePct'),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return 'Enter your aggregate percentage';
              if (!_pctPattern.hasMatch(t)) return 'Enter a number like 72 or 72.5';
              if (double.parse(t) > 100) return 'Enter a percentage from 0 to 100';
              return null;
            },
          ),
          const _Section('Where you live'),
          CodePickerField(
            label: 'City',
            options: o.cities,
            value: _city,
            showGroup: true,
            searchHint: 'Search city or state',
            errorText: _errors['cityCode'],
            onChanged: (v) => setState(() {
              _city = v;
              _errors = Map.of(_errors)..remove('cityCode');
            }),
          ),
          if (_city == CodeOption.otherCode) otherField('cityOther', 'Your city', _cityOther),
          const _Section('Work experience'),
          Text('Freshers can leave this at 0.', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _expYears,
                  decoration: const InputDecoration(labelText: 'Years'),
                  forceErrorText: _errors['experienceMonths'],
                  keyboardType: TextInputType.number,
                  inputFormatters: [...digitsOnly, LengthLimitingTextInputFormatter(2)],
                  onChanged: (_) => _clear('experienceMonths'),
                  validator: (v) => (int.tryParse((v ?? '').trim()) ?? -1) < 0 ? 'Enter 0 or more' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _expMonths,
                  decoration: const InputDecoration(labelText: 'Months'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [...digitsOnly, LengthLimitingTextInputFormatter(2)],
                  onChanged: (_) => _clear('experienceMonths'),
                  validator: (v) {
                    final m = int.tryParse((v ?? '').trim());
                    return m == null || m > 11 ? 'Enter 0 to 11' : null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _summary,
            maxLength: 500,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'What did you work on? (optional)', alignLabelWithHint: true),
            forceErrorText: _errors['experienceSummary'],
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _clear('experienceSummary'),
          ),
          if (_error != null) ...[const SizedBox(height: 16), ErrorBanner(_error!)],
          const SizedBox(height: 24),
          BusyButton(label: widget.submitLabel, busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
    );
  }
}
