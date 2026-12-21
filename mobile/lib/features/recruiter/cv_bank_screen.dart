import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/brand.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';

class CvBankCandidate {
  const CvBankCandidate({
    required this.enrollmentId,
    required this.name,
    required this.degree,
    required this.branch,
    required this.batchYear,
    required this.city,
    required this.experienceMonths,
    required this.skills,
    this.snippet,
    required this.driveTitle,
    this.lastOutcome,
    required this.drivesApplied,
  });

  final String enrollmentId;
  final String name;
  final String degree;
  final String branch;
  final int batchYear;
  final String city;
  final int experienceMonths;
  final List<String> skills;

  /// Matching words from the CV wrapped in « ».
  final String? snippet;
  final String driveTitle;
  final String? lastOutcome;
  final int drivesApplied;

  factory CvBankCandidate.fromJson(Map<String, dynamic> j) => CvBankCandidate(
    enrollmentId: j['enrollmentId'] as String,
    name: j['name'] as String,
    degree: (j['degree'] as String?) ?? '',
    branch: (j['branch'] as String?) ?? '',
    batchYear: (j['batchYear'] as num?)?.toInt() ?? 0,
    city: (j['city'] as String?) ?? '',
    experienceMonths: (j['experienceMonths'] as num?)?.toInt() ?? 0,
    skills: [for (final s in (j['skills'] as List? ?? const [])) s as String],
    snippet: j['snippet'] as String?,
    driveTitle: (j['driveTitle'] as String?) ?? '',
    lastOutcome: j['lastOutcome'] as String?,
    drivesApplied: (j['drivesApplied'] as num?)?.toInt() ?? 1,
  );
}

/// Search every CV candidates shared with the company, by keywords (D-75).
class CvBankScreen extends ConsumerStatefulWidget {
  const CvBankScreen({super.key});

  @override
  ConsumerState<CvBankScreen> createState() => _CvBankScreenState();
}

class _CvBankScreenState extends ConsumerState<CvBankScreen> {
  final _q = TextEditingController();
  bool _selectedOnly = false;
  bool _busy = false;
  String? _error;
  int? _total;
  List<CvBankCandidate> _results = const [];

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(dioProvider)
          .get<Map<String, dynamic>>(
            '/api/v1/recruiter/cv-bank',
            queryParameters: {'q': _q.text.trim(), 'selectedOnly': _selectedOnly, 'limit': 50},
          );
      final d = res.data!;
      setState(() {
        _total = (d['total'] as num).toInt();
        _results = [for (final c in d['candidates'] as List) CvBankCandidate.fromJson(c as Map<String, dynamic>)];
      });
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCv(CvBankCandidate c) async {
    try {
      await launchUrl(await ref.read(recruiterApiProvider).cvUrl(c.enrollmentId), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('CV bank')),
      bottomNavigationBar: const CreditFooter(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                Text(
                  'Every CV candidates shared with your company when they applied. Search by skill, college, '
                  'tool or anything written in the CV. Use quotes for a phrase, and -word to leave a word out.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _q,
                  decoration: InputDecoration(
                    labelText: 'Keywords',
                    hintText: 'e.g. java spring "machine learning"',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'Search',
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: _search,
                    ),
                  ),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Only people we selected before'),
                  value: _selectedOnly,
                  onChanged: (v) {
                    setState(() => _selectedOnly = v);
                    _search();
                  },
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                if (_total != null && !_busy)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      _total == 0 ? 'No CVs match.' : '$_total candidate${_total == 1 ? '' : 's'}',
                      style: text.titleSmall,
                    ),
                  ),
                for (final c in _results)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(c.name, style: text.titleMedium)),
                              if (c.lastOutcome != null)
                                StatusPill(
                                  label: outcomeLabel(c.lastOutcome),
                                  tone: c.lastOutcome == 'SELECTED' ? PillTone.good : PillTone.muted,
                                ),
                            ],
                          ),
                          Text(
                            [
                              if (c.degree.isNotEmpty) '${c.degree}${c.branch.isEmpty ? '' : ', ${c.branch}'}',
                              if (c.batchYear > 0) '${c.batchYear}',
                              if (c.city.isNotEmpty) c.city,
                              c.experienceMonths == 0 ? 'Fresher' : '${c.experienceMonths} months',
                            ].join(' · '),
                          ),
                          Text(
                            'Applied to ${c.driveTitle}${c.drivesApplied > 1 ? ' and ${c.drivesApplied - 1} more' : ''}',
                            style: text.bodySmall,
                          ),
                          if (c.snippet != null && c.snippet!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            _Snippet(c.snippet!),
                          ],
                          if (c.skills.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(c.skills.take(10).join(' · '), style: text.bodySmall),
                          ],
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _openCv(c),
                              icon: const Icon(Icons.description_outlined),
                              label: const Text('Open CV'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the matched words (marked « ») in bold.
class _Snippet extends StatelessWidget {
  const _Snippet(this.raw);

  final String raw;

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    final re = RegExp('«(.*?)»');
    var at = 0;
    for (final m in re.allMatches(raw)) {
      if (m.start > at) spans.add(TextSpan(text: raw.substring(at, m.start)));
      spans.add(
        TextSpan(
          text: m.group(1),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      );
      at = m.end;
    }
    if (at < raw.length) spans.add(TextSpan(text: raw.substring(at)));
    return Text.rich(
      TextSpan(
        style: Theme.of(context).textTheme.bodySmall,
        children: [
          const TextSpan(text: '…'),
          ...spans,
          const TextSpan(text: '…'),
        ],
      ),
    );
  }
}
