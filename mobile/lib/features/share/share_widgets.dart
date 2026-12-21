import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/platform/download.dart';
import '../../core/theme/app_theme.dart';

/// A QR code in the brand's charcoal, with an optional label under it.
class BrandQr extends StatelessWidget {
  const BrandQr({super.key, required this.data, this.size = 200, this.semanticLabel});

  final String data;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: semanticLabel ?? 'QR code for $data',
    child: Container(
      color: Colors.white,
      padding: EdgeInsets.all(size * 0.06),
      child: QrImageView(
        data: data,
        size: size,
        padding: EdgeInsets.zero,
        backgroundColor: Colors.white,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Brand.ink),
        dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Brand.ink),
      ),
    ),
  );
}

/// Renders a QR code to PNG bytes, e.g. for printing on a poster.
Future<Uint8List> qrPng(String data, {double size = 1024}) async {
  final painter = QrPainter(
    data: data,
    version: QrVersions.auto,
    errorCorrectionLevel: QrErrorCorrectLevel.M,
    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Brand.ink),
    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Brand.ink),
  );
  final margin = size * 0.08;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, size + 2 * margin, size + 2 * margin), Paint()..color = Colors.white);
  canvas.translate(margin, margin);
  painter.paint(canvas, Size(size, size));
  final image = await recorder.endRecording().toImage((size + 2 * margin).round(), (size + 2 * margin).round());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// Captures a widget wrapped in a [RepaintBoundary] with [key] as PNG bytes.
Future<Uint8List> capturePng(GlobalKey key, {double pixelRatio = 3}) async {
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// Copies text and says so.
Future<void> copyText(BuildContext context, String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what copied')));
  }
}

/// Saves a file, or explains where to do it instead.
void saveOrExplain(BuildContext context, String fileName, Uint8List bytes, String mime) {
  final ok = saveFile(fileName, bytes, mime);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(ok ? 'Downloaded $fileName' : 'Downloads work in the web app. Open JobDrives in a browser.'),
    ),
  );
}

/// Where a link or message can be posted, each as a plain share URL (no app SDKs).
class ShareTarget {
  const ShareTarget(this.label, this.icon, this.url);

  final String label;
  final IconData icon;
  final Uri url;

  static List<ShareTarget> all({required String link, required String message, required String subject}) {
    final full = '$message\n$link';
    return [
      ShareTarget('WhatsApp', Icons.chat_rounded, Uri.parse('https://wa.me/?text=${Uri.encodeComponent(full)}')),
      ShareTarget(
        'LinkedIn',
        Icons.work_outline_rounded,
        Uri.parse('https://www.linkedin.com/sharing/share-offsite/?url=${Uri.encodeComponent(link)}'),
      ),
      ShareTarget(
        'X',
        Icons.alternate_email_rounded,
        Uri.parse(
          'https://twitter.com/intent/tweet?text=${Uri.encodeComponent(message)}&url=${Uri.encodeComponent(link)}',
        ),
      ),
      ShareTarget(
        'Facebook',
        Icons.thumb_up_alt_outlined,
        Uri.parse('https://www.facebook.com/sharer/sharer.php?u=${Uri.encodeComponent(link)}'),
      ),
      ShareTarget(
        'Telegram',
        Icons.send_rounded,
        Uri.parse('https://t.me/share/url?url=${Uri.encodeComponent(link)}&text=${Uri.encodeComponent(message)}'),
      ),
      ShareTarget(
        'Email',
        Icons.mail_outline_rounded,
        Uri.parse('mailto:?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(full)}'),
      ),
    ];
  }
}

class ShareTargetsRow extends StatelessWidget {
  const ShareTargetsRow({super.key, required this.targets});

  final List<ShareTarget> targets;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final t in targets)
        OutlinedButton.icon(
          icon: Icon(t.icon, size: 18),
          label: Text(t.label),
          onPressed: () => launchUrl(t.url, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank'),
        ),
    ],
  );
}
