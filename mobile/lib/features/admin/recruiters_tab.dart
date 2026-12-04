import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/form_page.dart';
import 'admin_api.dart';
import 'admin_widgets.dart';

class RecruitersTab extends ConsumerStatefulWidget {
  const RecruitersTab({super.key});

  @override
  ConsumerState<RecruitersTab> createState() => _RecruitersTabState();
}

class _RecruitersTabState extends ConsumerState<RecruitersTab> {
  String? _companyId; // null = all

  void _snack(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _reload() {
    ref.invalidate(recruitersProvider);
    ref.invalidate(companiesProvider);
  }

  Future<void> _add() async {
    final issued = await Navigator.of(context).push<IssuedPassword>(
      MaterialPageRoute(builder: (_) => AddRecruiterScreen(initialCompanyId: _companyId), fullscreenDialog: true),
    );
    if (issued == null || !mounted) return;
    _reload();
    await showTemporaryPassword(context, issued);
  }

  Future<void> _setActive(Recruiter r, bool active) async {
    if (!active) {
      final ok = await confirm(
        context,
        title: 'Disable ${r.displayName}?',
        body: 'They will be signed out everywhere and cannot sign in until you enable them again.',
        action: 'Disable',
      );
      if (!ok) return;
    }
    try {
      await ref.read(adminApiProvider).setRecruiterActive(r.id, active);
      _reload();
      _snack(active ? '${r.displayName} enabled' : '${r.displayName} disabled');
    } catch (e) {
      _snack(friendlyError(e));
    }
  }

  Future<void> _resetPassword(Recruiter r) async {
    final ok = await confirm(
      context,
      title: 'Reset password for ${r.displayName}?',
      body: 'Their current password stops working and they are signed out. You will get a new temporary password.',
      action: 'Reset',
    );
    if (!ok) return;
    try {
      final issued = await ref.read(adminApiProvider).resetPassword(r.id);
      _reload();
      if (mounted) await showTemporaryPassword(context, issued);
    } catch (e) {
      _snack(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final companies = ref.watch(companiesProvider);
    final recruiters = ref.watch(recruitersProvider(_companyId));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-recruiter', // tabs live side by side in an IndexedStack
        onPressed: _add,
        icon: const Icon(Icons.person_add),
        label: const Text('Add recruiter'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: DropdownButtonFormField<String?>(
              initialValue: _companyId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Company'),
              items: [
                const DropdownMenuItem(value: null, child: Text('All companies')),
                for (final c in companies.value ?? const <Company>[])
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(c.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _companyId = v),
            ),
          ),
          Expanded(
            child: AsyncView<List<Recruiter>>(
              value: recruiters,
              loadingLabel: 'Loading recruiters',
              onRetry: () => ref.invalidate(recruitersProvider(_companyId)),
              data: (list) => list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('No recruiters yet.', style: Theme.of(context).textTheme.bodyLarge),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => _RecruiterCard(
                        recruiter: list[i],
                        onSetActive: (active) => _setActive(list[i], active),
                        onResetPassword: () => _resetPassword(list[i]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecruiterCard extends StatelessWidget {
  const _RecruiterCard({required this.recruiter, required this.onSetActive, required this.onResetPassword});

  final Recruiter recruiter;
  final ValueChanged<bool> onSetActive;
  final VoidCallback onResetPassword;

  @override
  Widget build(BuildContext context) {
    final r = recruiter;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        title: Text(r.displayName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.email),
            Text(r.companyName),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (!r.active) const StatusChip('Disabled', warning: true),
                if (r.mustChangePassword) const StatusChip('Temporary password'),
                if (r.lastLoginAt == null) const StatusChip('Never signed in'),
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Actions for ${r.displayName}',
          onSelected: (v) => switch (v) {
            'disable' => onSetActive(false),
            'enable' => onSetActive(true),
            _ => onResetPassword(),
          },
          itemBuilder: (_) => [
            r.active
                ? const PopupMenuItem(value: 'disable', child: Text('Disable'))
                : const PopupMenuItem(value: 'enable', child: Text('Enable')),
            const PopupMenuItem(value: 'reset', child: Text('Reset password')),
          ],
        ),
      ),
    );
  }
}

/// Returns the new account with its temporary password via Navigator.pop.
class AddRecruiterScreen extends ConsumerStatefulWidget {
  const AddRecruiterScreen({super.key, this.initialCompanyId});

  final String? initialCompanyId;

  @override
  ConsumerState<AddRecruiterScreen> createState() => _AddRecruiterScreenState();
}

class _AddRecruiterScreenState extends ConsumerState<AddRecruiterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  late String? _companyId = widget.initialCompanyId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final issued = await ref
          .read(adminApiProvider)
          .createRecruiter(companyId: _companyId!, displayName: _name.text.trim(), email: _email.text.trim());
      if (mounted) Navigator.pop(context, issued);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final companies = ref.watch(companiesProvider);
    final active = (companies.value ?? const <Company>[]).where((c) => c.active).toList();
    return FormPage(
      title: 'Add recruiter',
      showBack: true,
      children: [
        Text(
          'They will get a temporary password to sign in with, and must choose their own at first sign-in.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: active.any((c) => c.id == _companyId) ? _companyId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Company'),
                items: [
                  for (final c in active)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _companyId = v),
                validator: (v) => v == null ? 'Choose a company' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Full name'),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: (v) => (v ?? '').trim().isEmpty ? "Enter the recruiter's name" : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _email,
                decoration: const InputDecoration(labelText: 'Work email'),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch((v ?? '').trim())
                    ? null
                    : 'Enter a valid email address',
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 16), ErrorBanner(_error!)],
        const SizedBox(height: 24),
        BusyButton(label: 'Create account', busy: _busy, onPressed: _submit),
      ],
    );
  }
}
