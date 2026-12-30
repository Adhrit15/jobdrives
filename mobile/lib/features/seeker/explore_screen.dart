import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/motion.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';
import '../home/landing_screen.dart';

/// Every open job and drive, readable without an account. Opening one shows
/// its details and an Enroll button; only enrolling asks the candidate to sign in.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key, this.show});

  /// 'jobs' or 'drives' when the visitor picked one on the front page.
  final String? show;

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _search = TextEditingController();
  String _query = '';
  late PostingFilter _show = PostingFilter.values.asNameMap()[widget.show] ?? PostingFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final top = MediaQuery.paddingOf(context).top;
    final side = MediaQuery.sizeOf(context).width >= 900 ? 40.0 : 20.0;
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
              padding: EdgeInsets.fromLTRB(side, top + 16, side, 20),
              child: _Centered(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SiteHeader(),
                    const SizedBox(height: 28),
                    Reveal(
                      child: Semantics(
                        header: true,
                        child: GradientText(
                          count == null || count == 0
                              ? 'Find your next job.'
                              : count == 1
                              ? '1 opening.'
                              : '$count openings.',
                          style: text.displaySmall,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Reveal(
                      index: 1,
                      child: Text(
                        'Look around freely. Create a free account when you want to apply for a job or book a seat '
                        'at a walk-in drive.',
                        style: text.bodyLarge?.copyWith(color: Brand.onDarkMuted, height: 1.45),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Reveal(
                      index: 2,
                      child: SearchField(
                        controller: _search,
                        label: 'Search jobs, companies or drives',
                        active: _query.isNotEmpty,
                        onSearch: (v) => setState(() => _query = v.trim()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: _Centered(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PostingFilterChips(value: _show, onChanged: (f) => setState(() => _show = f)),
                    const SizedBox(height: 16),
                    AsyncView<List<Drive>>(
                      value: drives,
                      cards: true,
                      loadingLabel: 'Loading openings',
                      onRetry: () => ref.invalidate(publicDrivesProvider(_query)),
                      data: (all) {
                        final list = all.where(_show.accepts).toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (list.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 40),
                                child: Text(
                                  _query.isEmpty
                                      ? 'Nothing open here right now. Check back soon.'
                                      : 'Nothing open matches "$_query".',
                                  textAlign: TextAlign.center,
                                  style: text.bodyLarge,
                                ),
                              ),
                            CardColumns(
                              children: [
                                for (final (i, d) in list.indexed)
                                  Reveal(
                                    key: ValueKey(d.id),
                                    index: i,
                                    child: PublicDriveCard(drive: d, onTap: () => context.push('/drive/${d.id}')),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const _ForCompanies(),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1080), child: child),
  );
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
    return HoverCard(
      accent: d.isJob ? Brand.lime : Brand.aqua,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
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
                      Eyebrow(d.companyName, color: d.isJob ? Brand.lime : Brand.aqua),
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
            OutlinedButton(
              onPressed: () => context.go('/sign-up?as=recruiter'),
              child: const Text('Hire for my company'),
            ),
          ],
        ),
      ),
    );
  }
}
