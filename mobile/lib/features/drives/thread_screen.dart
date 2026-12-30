import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import 'drive_api.dart';
import 'drive_models.dart';

/// The query thread of one enrollment, for either side. Refreshes every 15 seconds while open.
class ThreadScreen extends ConsumerStatefulWidget {
  const ThreadScreen({super.key, required this.enrollmentId, required this.asRecruiter});

  final String enrollmentId;
  final bool asRecruiter;

  @override
  ConsumerState<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends ConsumerState<ThreadScreen> {
  final _input = TextEditingController();
  AsyncValue<MessageThread> _thread = const AsyncLoading();
  bool _sending = false;
  Timer? _poll;

  Future<MessageThread> _load() => widget.asRecruiter
      ? ref.read(recruiterApiProvider).thread(widget.enrollmentId)
      : ref.read(seekerDriveApiProvider).thread(widget.enrollmentId);

  Future<void> _refresh() async {
    final next = await AsyncValue.guard(_load);
    if (mounted) setState(() => _thread = next);
  }

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final t = widget.asRecruiter
          ? await ref.read(recruiterApiProvider).post(widget.enrollmentId, body)
          : await ref.read(seekerDriveApiProvider).post(widget.enrollmentId, body);
      _input.clear();
      setState(() => _thread = AsyncData(t));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _thread.value;
    final title = t == null ? 'Messages' : (widget.asRecruiter ? (t.seekerName ?? 'Candidate') : 'Recruiter');
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            if (t != null)
              Text(
                t.job ? t.driveTitle : '${t.driveTitle} · ${t.roleName}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: AsyncView<MessageThread>(
                value: _thread,
                loadingLabel: 'Loading messages',
                onRetry: _refresh,
                data: (t) => t.messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            widget.asRecruiter
                                ? 'No messages yet. Write to this candidate.'
                                : t.job
                                ? 'Ask about the job or tell the recruiter why you fit. They will reply here.'
                                : 'Ask about the venue, timing or what to bring. The recruiter will reply here.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(12),
                        itemCount: t.messages.length,
                        itemBuilder: (_, i) {
                          final m = t.messages[t.messages.length - 1 - i];
                          return Align(
                            alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: m.mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.body, style: Theme.of(context).textTheme.bodyLarge),
                                  const SizedBox(height: 2),
                                  Text(formatWhen(m.createdAt), style: Theme.of(context).textTheme.labelSmall),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(labelText: 'Write a message', counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(tooltip: 'Send', onPressed: _sending ? null : _send, icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
