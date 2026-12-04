import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import 'admin_api.dart';
import 'admin_widgets.dart';

class CompaniesTab extends ConsumerWidget {
  const CompaniesTab({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(context: context, builder: (_) => const _CompanyNameDialog());
    if (name == null || !context.mounted) return;
    try {
      final c = await ref.read(adminApiProvider).createCompany(name);
      ref.invalidate(companiesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${c.name} added')));
      }
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, Company c) async {
    if (c.active) {
      final ok = await confirm(
        context,
        title: 'Deactivate ${c.name}?',
        body: 'Its ${c.recruiterCount} recruiter(s) will be signed out and cannot sign in until you reactivate it.',
        action: 'Deactivate',
      );
      if (!ok) return;
    }
    try {
      await ref.read(adminApiProvider).setCompanyActive(c.id, !c.active);
      ref.invalidate(companiesProvider);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final companies = ref.watch(companiesProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-company', // tabs live side by side in an IndexedStack
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add company'),
      ),
      body: AsyncView<List<Company>>(
        value: companies,
        loadingLabel: 'Loading companies',
        onRetry: () => ref.invalidate(companiesProvider),
        data: (list) => list.isEmpty
            ? const _Empty('No companies yet. Add the first one.')
            : RefreshIndicator(
                onRefresh: () => ref.refresh(companiesProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final c = list[i];
                    return Card(
                      child: SwitchListTile(
                        title: Text(c.name),
                        subtitle: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${c.recruiterCount} recruiter${c.recruiterCount == 1 ? '' : 's'}'),
                            if (!c.active) const StatusChip('Inactive', warning: true),
                          ],
                        ),
                        value: c.active,
                        onChanged: (_) => _toggle(context, ref, c),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class _CompanyNameDialog extends StatefulWidget {
  const _CompanyNameDialog();

  @override
  State<_CompanyNameDialog> createState() => _CompanyNameDialogState();
}

class _CompanyNameDialogState extends State<_CompanyNameDialog> {
  final _name = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add company'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _name,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Company name'),
          textCapitalization: TextCapitalization.words,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Enter the company name' : null,
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
        ),
      );
}
