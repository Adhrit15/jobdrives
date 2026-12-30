import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'motion.dart';

/// Standard loading, error-with-retry and data states for every screen.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    required this.onRetry,
    this.loadingLabel = 'Loading',
    this.cards = false,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback onRetry;
  final String loadingLabel;

  /// The data is a list of cards, so show card shapes while it loads.
  final bool cards;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: data,
      loading: () => cards
          ? Semantics(label: loadingLabel, liveRegion: true, child: const SkeletonCards())
          : Center(
              child: Semantics(label: loadingLabel, liveRegion: true, child: const CircularProgressIndicator()),
            ),
      error: (error, _) => ErrorRetry(message: friendlyError(error), onRetry: onRetry),
    );
  }
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 48, color: theme.colorScheme.error, semanticLabel: 'Error'),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
