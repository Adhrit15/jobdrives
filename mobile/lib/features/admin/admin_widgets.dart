import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'admin_api.dart';

/// "2026-12-04 14:05" in local time. No intl dependency needed yet.
String formatTime(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// RECRUITER_PASSWORD_RESET becomes "Recruiter password reset".
String humanise(String code) {
  final words = code.toLowerCase().replaceAll('_', ' ');
  return words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return ok ?? false;
}

/// Shows a temporary password once, with a copy button and a clear warning.
Future<void> showTemporaryPassword(BuildContext context, IssuedPassword issued) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      return AlertDialog(
        title: const Text('Temporary password'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Give this to ${issued.recruiter.displayName} (${issued.recruiter.email}) privately. '
                'They must choose their own password when they first sign in.',
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  issued.temporaryPassword,
                  style: text.titleLarge?.copyWith(fontFamily: 'monospace', letterSpacing: 1),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'This password will not be shown again.',
                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: issued.temporaryPassword));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
              }
            },
          ),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
        ],
      );
    },
  );
}

/// Small status label that doesn't rely on colour alone.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.warning = false});

  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: warning ? scheme.errorContainer : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label, style: TextStyle(color: warning ? scheme.onErrorContainer : scheme.onSecondaryContainer)),
    );
  }
}
