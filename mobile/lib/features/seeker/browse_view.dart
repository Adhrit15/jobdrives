import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/async_view.dart';
import '../../core/widgets/brand.dart';
import '../drives/drive_api.dart';
import '../drives/drive_models.dart';
import '../drives/drive_widgets.dart';
import '../profile/profile_api.dart';

/// Open drives with search and filters. With a CV, sorted by best profile match.
class BrowseView extends ConsumerStatefulWidget {
  const BrowseView({super.key});

  @override
  ConsumerState<BrowseView> createState() => _BrowseViewState();
}

class _BrowseViewState extends ConsumerState<BrowseView> {
  late final _search = TextEditingController(text: ref.read(browseFiltersProvider).query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  PostingFilter _show = PostingFilter.all;

  void _update(BrowseFilters f) => ref.read(browseFiltersProvider.notifier).set(f);

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(browseFiltersProvider);
    final browse = ref.watch(browseProvider);
    final auth = ref.watch(authControllerProvider);
    final name = auth is SignedIn ? auth.user.displayName : null;
    final text = Theme.of(context).textTheme;
    final cities = ref.watch(profileOptionsProvider).value?.cities ?? const [];

    final count = browse.value?.drives.where((x) => _show.accepts(x.drive)).length;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(browseProvider.future),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          HeroBand(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow(name == null ? 'Welcome' : 'Hello, ${name.split(' ').first}', onDark: true),
                const SizedBox(height: 6),
                Text(
                  count == null
                      ? 'Find your next job.'
                      : count == 1
                      ? '1 opening for you.'
                      : '$count openings for you.',
                  style: text.headlineMedium?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search jobs or drives',
                    labelText: 'Search jobs or drives',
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
                    suffixIcon: filters.query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close, color: Brand.ink),
                            onPressed: () {
                              _search.clear();
                              _update(filters.copyWith(query: ''));
                            },
                          ),
                  ),
                  style: const TextStyle(color: Brand.ink),
                  onSubmitted: (v) => _update(filters.copyWith(query: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PostingFilterChips(value: _show, onChanged: (f) => setState(() => _show = f)),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  label: const Text('Eligible only'),
                  selected: filters.eligibleOnly,
                  onSelected: (v) => _update(filters.copyWith(eligibleOnly: v)),
                ),
                FilterChip(
                  label: const Text('Soonest first'),
                  selected: filters.sortByDate,
                  onSelected: (v) => _update(filters.copyWith(sortByDate: v)),
                ),
                InputChip(
                  avatar: const Icon(Icons.place_outlined, size: 18),
                  label: Text(
                    filters.city == null
                        ? 'Any city'
                        : cities.where((c) => c.code == filters.city).map((c) => c.name).firstOrNull ?? filters.city!,
                  ),
                  onPressed: () async {
                    final picked = await showModalBottomSheet<String>(
                      context: context,
                      useSafeArea: true,
                      isScrollControlled: true,
                      builder: (c) => ListView(
                        shrinkWrap: true,
                        children: [
                          ListTile(title: const Text('Any city'), onTap: () => Navigator.pop(c, '')),
                          for (final city in cities.where((c) => !c.isOther))
                            ListTile(
                              title: Text(city.name),
                              subtitle: Text(city.group ?? ''),
                              onTap: () => Navigator.pop(c, city.code),
                            ),
                        ],
                      ),
                    );
                    if (picked == null) return;
                    _update(picked.isEmpty ? filters.copyWith(clearCity: true) : filters.copyWith(city: picked));
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AsyncView<Browse>(
              value: browse,
              loadingLabel: 'Loading drives',
              onRetry: () => ref.invalidate(browseProvider),
              data: (b) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!b.hasCv) const _AddCvBanner(),
                  if (!b.drives.any((x) => _show.accepts(x.drive)))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        filters == const BrowseFilters()
                            ? 'Nothing open here right now. Check back soon.'
                            : 'Nothing matches these filters.',
                        textAlign: TextAlign.center,
                        style: text.bodyLarge,
                      ),
                    ),
                  for (final d in b.drives.where((x) => _show.accepts(x.drive)))
                    DriveCard(item: d, onTap: () => context.push('/seeker/drives/${d.drive.id}')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddCvBanner extends StatelessWidget {
  const _AddCvBanner();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Brand.lime, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('See how well you match', style: text.titleMedium?.copyWith(color: Brand.ink)),
          const SizedBox(height: 4),
          Text(
            'Upload your CV to get a profile match for every role. You need a CV to apply.',
            style: text.bodyMedium?.copyWith(color: Brand.ink),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Brand.ink, foregroundColor: Colors.white),
            onPressed: () => context.push('/seeker/cv'),
            icon: const Icon(Icons.upload_file),
            label: const Text('Add your CV'),
          ),
        ],
      ),
    );
  }
}

/// One drive in the list.
class DriveCard extends StatelessWidget {
  const DriveCard({super.key, required this.item, required this.onTap});

  final SeekerDrive item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = item.drive;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final me = item.myEnrollment;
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
                  const SizedBox(width: 8),
                  if (item.bestScore != null)
                    ScoreBadge(score: item.bestScore!)
                  else if (!item.eligibleForAny)
                    const StatusPill(label: 'Not eligible', tone: PillTone.muted),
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
              if (me != null && (me.isActive || d.isJob)) ...[
                const SizedBox(height: 10),
                EnrollmentStatusPill(status: me.status, waitlistPosition: me.waitlistPosition, job: d.isJob),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
