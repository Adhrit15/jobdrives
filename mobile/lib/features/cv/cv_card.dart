import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import 'cv_api.dart';

/// The seeker's CV and skill tags, on the home screen. Recruiters see the CV only for drives
/// the seeker enrolls in, which the consent line says.
class CvCard extends ConsumerStatefulWidget {
  const CvCard({super.key});

  @override
  ConsumerState<CvCard> createState() => _CvCardState();
}

class _CvCardState extends ConsumerState<CvCard> {
  bool _busy = false;

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _upload() async {
    final file = await ref.read(cvPickerProvider)();
    if (file == null || !mounted) return;
    final lower = file.name.toLowerCase();
    if (!lower.endsWith('.pdf') && !lower.endsWith('.docx')) {
      _say('Upload your CV as a PDF or a Word (.docx) file.');
      return;
    }
    if (file.bytes.length > maxCvBytes) {
      _say('Your CV must be smaller than 5 MB.');
      return;
    }
    final agreed = await showDialog<bool>(context: context, builder: (_) => const _ConsentDialog());
    if (agreed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final cv = await ref.read(cvApiProvider).upload(file, consent: true);
      ref.invalidate(myCvProvider);
      ref.invalidate(mySkillsProvider);
      _say(
        cv.textExtracted
            ? 'CV uploaded. We found ${cv.tags.length} skills.'
            : 'CV uploaded. We could not read text from it, so please add your skills.',
      );
    } catch (e) {
      _say(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _view() async {
    try {
      final url = await ref.read(cvApiProvider).viewUrl();
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove your CV?'),
        content: const Text('Recruiters will no longer see it. Your skill tags stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(cvApiProvider).delete();
      ref.invalidate(myCvProvider);
      _say('CV removed');
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  Future<void> _editSkills(List<SkillTag> current) async {
    final codes = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SkillEditor(initial: current.map((t) => t.code).toSet()),
    );
    if (codes == null) return;
    try {
      await ref.read(cvApiProvider).setSkills(codes);
      ref.invalidate(mySkillsProvider);
      _say('Skills saved');
    } catch (e) {
      _say(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cv = ref.watch(myCvProvider);
    final skills = ref.watch(mySkillsProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text('Your CV', style: text.titleMedium)),
            const SizedBox(height: 8),
            AsyncView<CvInfo?>(
              value: cv,
              loadingLabel: 'Loading your CV',
              onRetry: () => ref.invalidate(myCvProvider),
              data: (c) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (c == null)
                    Text('Add your CV so recruiters can see it and we can match your skills.', style: text.bodyLarge)
                  else ...[
                    Text(c.fileName, style: text.bodyLarge),
                    Text('${formatBytes(c.sizeBytes)} · uploaded ${_date(c.uploadedAt)}', style: text.bodyMedium),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : _upload,
                        icon: _busy
                            ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.upload_file),
                        label: Text(c == null ? 'Upload CV' : 'Replace CV'),
                      ),
                      if (c != null) OutlinedButton(onPressed: _view, child: const Text('View')),
                      if (c != null) TextButton(onPressed: _remove, child: const Text('Remove')),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 32),
            Semantics(header: true, child: Text('Your skills', style: text.titleMedium)),
            const SizedBox(height: 8),
            AsyncView<List<SkillTag>>(
              value: skills,
              loadingLabel: 'Loading your skills',
              onRetry: () => ref.invalidate(mySkillsProvider),
              data: (tags) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tags.isEmpty)
                    Text('No skills yet. Upload your CV or add them yourself.', style: text.bodyLarge)
                  else
                    Wrap(spacing: 6, runSpacing: 6, children: [for (final t in tags) Chip(label: Text(t.name))]),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => _editSkills(tags),
                    icon: const Icon(Icons.edit),
                    label: const Text('Edit skills'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _date(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final l = d.toLocal();
    return '${l.day} ${months[l.month - 1]} ${l.year}';
  }
}

class _ConsentDialog extends StatefulWidget {
  const _ConsentDialog();

  @override
  State<_ConsentDialog> createState() => _ConsentDialogState();
}

class _ConsentDialogState extends State<_ConsentDialog> {
  bool _agreed = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Share your CV'),
      content: CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: _agreed,
        onChanged: (v) => setState(() => _agreed = v ?? false),
        title: const Text(
          'I agree to share my CV with recruiters of the drives I enroll in. It is kept for one year after my last activity.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _agreed ? () => Navigator.pop(context, true) : null, child: const Text('Upload')),
      ],
    );
  }
}

/// Search the taxonomy and tick skills. Returns the chosen codes.
class SkillEditor extends ConsumerStatefulWidget {
  const SkillEditor({super.key, required this.initial, this.title = 'Your skills'});

  final Set<String> initial;
  final String title;

  @override
  ConsumerState<SkillEditor> createState() => _SkillEditorState();
}

class _SkillEditorState extends ConsumerState<SkillEditor> {
  late final Set<String> _chosen = {...widget.initial};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(skillTaxonomyProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            trailing: FilledButton(
              onPressed: () => Navigator.pop(context, _chosen.toList()),
              child: Text('Save (${_chosen.length})'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(labelText: 'Search skills', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Flexible(
            child: AsyncView<List<SkillTag>>(
              value: all,
              loadingLabel: 'Loading skills',
              onRetry: () => ref.invalidate(skillTaxonomyProvider),
              data: (skills) {
                final shown = skills
                    .where(
                      (s) =>
                          _query.isEmpty ||
                          s.name.toLowerCase().contains(_query) ||
                          s.category.toLowerCase().contains(_query),
                    )
                    .toList();
                return ListView.builder(
                  shrinkWrap: true,
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final s = shown[i];
                    return CheckboxListTile(
                      value: _chosen.contains(s.code),
                      title: Text(s.name),
                      subtitle: Text(s.category),
                      onChanged: (v) => setState(() => v == true ? _chosen.add(s.code) : _chosen.remove(s.code)),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The CV card on its own page, reached from "Add your CV" prompts.
class CvScreen extends StatelessWidget {
  const CvScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your CV')),
    body: const SafeArea(
      child: SingleChildScrollView(padding: EdgeInsets.all(16), child: CvCard()),
    ),
  );
}
