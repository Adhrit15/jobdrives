import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import 'admin_api.dart';
import 'admin_widgets.dart';

class AuditState {
  const AuditState(this.entries, this.nextBefore, {this.loadingMore = false, this.loadMoreError});

  final List<AuditEntry> entries;
  final int? nextBefore;
  final bool loadingMore;
  final String? loadMoreError;

  bool get hasMore => nextBefore != null;
}

class AuditLogController extends AsyncNotifier<AuditState> {
  @override
  Future<AuditState> build() async {
    final page = await ref.read(adminApiProvider).audit();
    return AuditState(page.items, page.nextBefore);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(AuditState(current.entries, current.nextBefore, loadingMore: true));
    try {
      final page = await ref.read(adminApiProvider).audit(before: current.nextBefore);
      state = AsyncData(AuditState([...current.entries, ...page.items], page.nextBefore));
    } catch (e) {
      state = AsyncData(AuditState(current.entries, current.nextBefore, loadMoreError: friendlyError(e)));
    }
  }
}

final auditLogProvider = AsyncNotifierProvider.autoDispose<AuditLogController, AuditState>(AuditLogController.new);

class AuditTab extends ConsumerWidget {
  const AuditTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView<AuditState>(
      value: ref.watch(auditLogProvider),
      loadingLabel: 'Loading audit log',
      onRetry: () => ref.invalidate(auditLogProvider),
      data: (s) => RefreshIndicator(
        onRefresh: () => ref.refresh(auditLogProvider.future),
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: s.entries.length + 1,
          itemBuilder: (context, i) {
            if (i == s.entries.length) {
              return _Footer(state: s, onLoadMore: ref.read(auditLogProvider.notifier).loadMore);
            }
            return _EntryTile(s.entries[i]);
          },
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile(this.e);

  final AuditEntry e;

  @override
  Widget build(BuildContext context) {
    final details = e.after?.entries
        .where((kv) => kv.value is String || kv.value is bool || kv.value is num)
        .map((kv) => '${kv.key}: ${kv.value}')
        .join(' · ');
    return Card(
      child: ListTile(
        title: Text(humanise(e.action)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${formatTime(e.at)} · by ${e.actorRole?.toLowerCase() ?? 'system'}'),
            if (details != null && details.isNotEmpty) Text(details),
          ],
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.onLoadMore});

  final AuditState state;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (state.entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: Text('Nothing recorded yet.')),
      );
    }
    if (!state.hasMore) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: Text('End of the log')),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          if (state.loadMoreError != null) Text(state.loadMoreError!, textAlign: TextAlign.center),
          OutlinedButton(
            onPressed: state.loadingMore ? null : onLoadMore,
            child: Text(state.loadingMore ? 'Loading…' : 'Load older entries'),
          ),
        ],
      ),
    );
  }
}
