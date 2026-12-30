import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/widgets/brand.dart';
import 'share_widgets.dart';

/// The QR code and links for the JobDrives home page (D-79).
Future<void> showShareSite(BuildContext context) {
  final link = '${AppConfig.publicUrl}/';
  const message = 'Find jobs and walk-in drives near you, see how well you match, and apply. Free on JobDrives.';
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Share JobDrives'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandQr(data: link, size: 200, semanticLabel: 'QR code that opens the JobDrives home page'),
              const SizedBox(height: 8),
              SelectableText(link, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ShareTargetsRow(
                targets: ShareTarget.all(link: link, message: message, subject: 'JobDrives: jobs and walk-in drives'),
              ),
              const SizedBox(height: 12),
              const BuiltByCredit(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => copyText(context, link, 'Link'), child: const Text('Copy link')),
        TextButton(
          onPressed: () async {
            final png = await qrPng(link);
            if (context.mounted) saveOrExplain(context, 'jobdrives-qr.png', png, 'image/png');
          },
          child: const Text('Download QR'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ],
    ),
  );
}
