import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/async_view.dart';

/// Step 1.0 end-to-end check: the app can reach the backend health endpoint.
/// Replaced by the login flow in step 1.1.
final serverStatusProvider = FutureProvider.autoDispose<String>((ref) async {
  final res = await ref.watch(dioProvider).get<Map<String, dynamic>>('/actuator/health');
  return (res.data?['status'] as String?) ?? 'UNKNOWN';
});

class ServerStatusScreen extends ConsumerWidget {
  const ServerStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(serverStatusProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Job Drives')),
      body: AsyncView<String>(
        value: status,
        loadingLabel: 'Checking the server',
        onRetry: () => ref.invalidate(serverStatusProvider),
        data: (s) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  s == 'UP' ? Icons.check_circle : Icons.error,
                  size: 48,
                  color: s == 'UP' ? Colors.green.shade700 : Theme.of(context).colorScheme.error,
                  semanticLabel: s == 'UP' ? 'Connected' : 'Not connected',
                ),
                const SizedBox(height: 16),
                Text('Server status: $s', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
