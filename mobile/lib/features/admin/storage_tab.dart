import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';
import 'admin_api.dart';

/// Where the site keeps CV files (D-82): the database, or the owner's Google Drive once connected.
class StorageTab extends ConsumerStatefulWidget {
  const StorageTab({super.key, this.result});

  /// How Google's consent page ended: connected, wrong-account, cancelled, denied, expired or failed.
  final String? result;

  @override
  ConsumerState<StorageTab> createState() => _StorageTabState();
}

class _StorageTabState extends ConsumerState<StorageTab> {
  bool _busy = false;

  Future<void> _connect() async {
    setState(() => _busy = true);
    try {
      final url = await ref.read(adminApiProvider).cvStorageConnectUrl();
      await launchUrl(Uri.parse(url), webOnlyWindowName: '_self');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _message(String result) => switch (result) {
    'connected' => 'Google Drive is connected. CVs start moving within a minute.',
    'wrong-account' =>
      'That was a different Google account. CVs are already stored in the account shown below, so connect that one.',
    'cancelled' => 'Google Drive was not connected because the request was cancelled.',
    'expired' => 'That took too long. Connect again.',
    _ => "Google Drive couldn't be connected. Try again.",
  };

  static String _size(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(cvStorageProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.result != null)
            Card(
              child: ListTile(
                leading: Icon(widget.result == 'connected' ? Icons.check_circle_outline : Icons.info_outline),
                title: Text(_message(widget.result!)),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AsyncView<CvStorageStatus>(
                value: ref.watch(cvStorageProvider),
                loadingLabel: 'Checking CV storage',
                onRetry: () => ref.invalidate(cvStorageProvider),
                data: (s) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CV files', style: text.titleMedium),
                    const SizedBox(height: 8),
                    if (s.connected) ...[
                      Text('Stored in Google Drive (${s.account}).'),
                      const SizedBox(height: 4),
                      Text('${s.inDrive} in Drive · ${s.waiting} waiting to move'),
                    ] else
                      Text(
                        'Stored in the database: ${s.waiting} CV${s.waiting == 1 ? '' : 's'}. '
                        'Connect a Google account to keep them in its Drive instead.',
                      ),
                    const SizedBox(height: 4),
                    Text('Database size: ${_size(s.databaseBytes)}'),
                    if (s.lastError != null) ...[
                      const SizedBox(height: 8),
                      Text('Last problem: ${s.lastError}', style: TextStyle(color: scheme.error)),
                    ],
                    const SizedBox(height: 12),
                    if (!s.available)
                      const Text(
                        'Google Drive storage is not set up on this site yet. See docs/deploy-render.md, step 4.',
                      )
                    else ...[
                      if (!s.connected) ...[
                        const Text(
                          'Use a Google account kept only for this. CVs can only be opened through that account, '
                          "so you can't switch to another one later.",
                        ),
                        const SizedBox(height: 12),
                      ],
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _busy ? null : _connect,
                            icon: const Icon(Icons.add_to_drive_rounded),
                            label: Text(s.connected ? 'Reconnect' : 'Connect Google Drive'),
                          ),
                          if (s.folderUrl != null)
                            OutlinedButton.icon(
                              onPressed: () => launchUrl(Uri.parse(s.folderUrl!), webOnlyWindowName: '_blank'),
                              icon: const Icon(Icons.open_in_new),
                              label: const Text('Open folder'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
