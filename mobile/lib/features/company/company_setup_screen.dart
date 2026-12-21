import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/form_page.dart';
import 'company_api.dart';

/// Before a recruiter can run drives (D-72): join a company already on JobDrives (its admin
/// approves) or register a new one (the JobDrives team approves). Also shows a request waiting.
class CompanySetupScreen extends ConsumerStatefulWidget {
  const CompanySetupScreen({super.key});

  @override
  ConsumerState<CompanySetupScreen> createState() => _CompanySetupScreenState();
}

class _CompanySetupScreenState extends ConsumerState<CompanySetupScreen> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // While waiting, check now and then so approval shows up without a reload.
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => ref.read(authControllerProvider.notifier).reload());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final user = auth is SignedIn ? auth.user : null;
    final m = user?.membership ?? Membership.none;
    final waiting = m.status == 'PENDING' || (m.status == 'ACTIVE' && m.companyApproval == 'PENDING');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your company'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
          ),
        ],
      ),
      bottomNavigationBar: const CreditFooter(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              children: [
                if (user?.displayName != null)
                  Text('Hi ${user!.displayName}', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                if (waiting) _Waiting(membership: m) else _Choose(membership: m),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Waiting extends ConsumerStatefulWidget {
  const _Waiting({required this.membership});

  final Membership membership;

  @override
  ConsumerState<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends ConsumerState<_Waiting> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.membership;
    final text = Theme.of(context).textTheme;
    final newCompany = m.status == 'ACTIVE';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.hourglass_top_rounded, size: 36, color: Brand.limeDeep),
            const SizedBox(height: 12),
            Text(
              newCompany ? '${m.companyName} is being reviewed' : 'Waiting for ${m.companyName}',
              style: text.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              newCompany
                  ? "The JobDrives team checks every new company before it can post drives. We'll notify you here "
                        "as soon as it's approved; then you can create drives and approve colleagues."
                  : "Your request to recruit for ${m.companyName} went to its admins. You'll be able to create and "
                        'run drives as soon as one of them approves it.',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('Check again'),
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          await ref.read(authControllerProvider.notifier).reload();
                          if (mounted) setState(() => _busy = false);
                        },
                ),
                if (!newCompany)
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              await ref.read(companyApiProvider).cancelRequest();
                              await ref.read(authControllerProvider.notifier).reload();
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    child: const Text('Cancel request'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Choose extends ConsumerStatefulWidget {
  const _Choose({required this.membership});

  final Membership membership;

  @override
  ConsumerState<_Choose> createState() => _ChooseState();
}

class _ChooseState extends ConsumerState<_Choose> {
  bool _register = false;
  final _formKey = GlobalKey<FormState>();
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _website = TextEditingController();
  final _title = TextEditingController();
  List<DirectoryEntry> _results = const [];
  DirectoryEntry? _picked;
  Timer? _debounce;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _find('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _name.dispose();
    _website.dispose();
    _title.dispose();
    super.dispose();
  }

  void _find(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final r = await ref.read(companyApiProvider).directory(q.trim());
        if (mounted) setState(() => _results = r);
      } catch (_) {
        // The list just stays as it was.
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_register && _picked == null) {
      setState(() => _error = 'Choose your company from the list, or register it.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = ref.read(companyApiProvider);
    final title = _title.text.trim().isEmpty ? null : _title.text.trim();
    try {
      if (_register) {
        await api.register(name: _name.text.trim(), website: _website.text.trim(), jobTitle: title);
      } else {
        await api.join(_picked!.id, jobTitle: title);
      }
      await ref.read(authControllerProvider.notifier).reload();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.membership;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (m.status == 'REJECTED')
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ErrorBanner(
                '${m.companyName} declined your request. You can ask another company or register yours.',
              ),
            ),
          if (m.status == 'REMOVED')
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ErrorBanner("You're no longer a recruiter of ${m.companyName}."),
            ),
          Text('Which company do you recruit for?', style: text.titleMedium),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Join a company'), icon: Icon(Icons.group_add_outlined)),
              ButtonSegment(value: true, label: Text('Register a company'), icon: Icon(Icons.add_business_outlined)),
            ],
            selected: {_register},
            onSelectionChanged: (s) => setState(() {
              _register = s.first;
              _error = null;
            }),
          ),
          const SizedBox(height: 16),
          if (!_register) ...[
            TextField(
              controller: _search,
              decoration: const InputDecoration(labelText: 'Search companies', prefixIcon: Icon(Icons.search)),
              onChanged: _find,
            ),
            const SizedBox(height: 8),
            if (_results.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  "No match. If your company isn't on JobDrives yet, register it.",
                  style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              )
            else
              RadioGroup<String>(
                groupValue: _picked?.id,
                onChanged: (id) => setState(() => _picked = _results.firstWhere((r) => r.id == id)),
                child: Column(
                  children: [
                    for (final r in _results)
                      RadioListTile<String>(
                        value: r.id,
                        title: Text(r.name),
                        subtitle: r.website == null ? null : Text(r.website!),
                      ),
                  ],
                ),
              ),
          ] else ...[
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Company name'),
              textCapitalization: TextCapitalization.words,
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter the company name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _website,
              decoration: const InputDecoration(labelText: 'Company website', hintText: 'example.com'),
              keyboardType: TextInputType.url,
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter the website, so the team can check the company' : null,
            ),
            const SizedBox(height: 8),
            Text(
              "You'll be the company's admin: you approve colleagues who ask to join. "
              'The JobDrives team reviews new companies first.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Your job title (optional)',
              hintText: 'e.g. Talent acquisition lead',
            ),
            inputFormatters: [LengthLimitingTextInputFormatter(80)],
          ),
          if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
          const SizedBox(height: 16),
          BusyButton(label: _register ? 'Register company' : 'Ask to join', busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}
