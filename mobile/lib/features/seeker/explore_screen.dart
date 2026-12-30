import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';
import '../share/share_site.dart';

/// The front page for visitors: every open drive, readable without an account. Opening one shows
/// its details and an Enroll button; only enrolling asks the candidate to sign in.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _search = TextEditingController();
  String _query = '';
  PostingFilter _show = PostingFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = MediaQuery.paddingOf(context).top;
    final drives = ref.watch(publicDrivesProvider(_query));
    final count = drives.value?.where(_show.accepts).length;
    return Scaffold(
      bottomNavigationBar: const CreditFooter(),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(publicDrivesProvider(_query).future),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            HeroBand(
              padding: EdgeInsets.fromLTRB(20, top + 12, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(child: BrandMark()),
                          IconButton(
                            tooltip: 'Share JobDrives',
                            color: Brand.lime,
                            icon: const Icon(Icons.qr_code_2_rounded),
                            onPressed: () => showShareSite(context),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: Brand.lime),
                            onPressed: () => context.go('/sign-in'),
                            child: const Text('Sign in'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      const Eyebrow('Jobs and walk-in drives', onDark: true),
                      const SizedBox(height: 8),
                      Semantics(
                        header: true,
                        child: Text(
                          count == null || count == 0
                              ? 'Find your next job.'
                              : count == 1
                              ? '1 opening.'
                              : '$count openings.',
                          style: text.headlineMedium?.copyWith(color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Look around freely. Create a free account when you want to apply for a job or book a seat '
                        'at a walk-in drive.',
                        style: text.bodyLarge?.copyWith(color: Brand.onDarkMuted, height: 1.4),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Search jobs, companies or drives',
                          labelText: 'Search jobs, companies or drives',
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                          fillColor: Colors.white,
                          prefixIcon: const Icon(Icons.search, color: Brand.ink),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: Brand.lime, width: 2),
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(Icons.close, color: Brand.ink),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                        style: const TextStyle(color: Brand.ink),
                        onSubmitted: (v) => setState(() => _query = v.trim()),
                      ),
                      const SizedBox(height: 10),
                      const BuiltByCredit(onDark: true),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: AsyncView<List<Drive>>(
                    value: drives,
                    loadingLabel: 'Loading drives',
                    onRetry: () => ref.invalidate(publicDrivesProvider(_query)),
                    data: (list) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PostingFilterChips(value: _show, onChanged: (f) => setState(() => _show = f)),
                        const SizedBox(height: 8),
                        if (!list.any(_show.accepts))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Text(
                              _query.isEmpty
                                  ? 'Nothing open here right now. Check back soon.'
                                  : 'Nothing open matches "$_query".',
                              textAlign: TextAlign.center,
                              style: text.bodyLarge,
                            ),
                          ),
                        for (final d in list.where(_show.accepts))
                          PublicDriveCard(drive: d, onTap: () => context.push('/drive/${d.id}')),
                        const SizedBox(height: 8),
                        const _ForCompanies(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One open drive, as anyone sees it.
class PublicDriveCard extends StatelessWidget {
  const PublicDriveCard({super.key, required this.drive, required this.onTap});

  final Drive drive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = drive;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PostingTile(drive: d),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow(d.companyName),
                        const SizedBox(height: 2),
                        Text(d.title, style: text.titleMedium),
                      ],
                    ),
                  ),
                  if (d.isFull) const StatusPill(label: 'Full · waitlist', tone: PillTone.muted),
                ],
              ),
              const SizedBox(height: 12),
              PostingFacts(drive: d),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in d.roles)
                    Chip(
                      label: Text(
                        d.isJob ? '${r.openings} opening${r.openings == 1 ? '' : 's'}' : '${r.name} · ${r.openings}',
                      ),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: scheme.surfaceContainerLow,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: onTap,
                  child: Text(
                    d.isJob
                        ? 'View and apply'
                        : d.isFull
                        ? 'View and join waitlist'
                        : 'View and enroll',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForCompanies extends StatelessWidget {
  const _ForCompanies();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hiring?', style: text.titleMedium),
            const SizedBox(height: 4),
            const Text(
              'Post a job and chat with the people who apply, or run a walk-in drive with seats, interview times, '
              'check-in and results. Free to start.',
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => context.go('/sign-up'), child: const Text('Hire for my company')),
          ],
        ),
      ),
    );
  }
}
