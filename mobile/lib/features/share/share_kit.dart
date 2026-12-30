import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../drives/drive_models.dart';
import 'share_widgets.dart';

/// The link a drive is shared with: a small server page with a link preview that opens the
/// drive in the app (D-78). The QR code points here too, never at the home page.
String driveShareLink(Drive d) => '${AppConfig.publicUrl}/d/${d.id}';

/// The ready-to-paste message for WhatsApp groups, LinkedIn posts and so on.
String driveShareMessage(Drive d) {
  if (d.isJob) {
    return [
      '${d.companyName} is hiring: ${d.title}',
      '📍 ${d.jobLine}',
      if (d.salary.isNotEmpty) '💰 ${d.salary}',
      '📅 Apply by ${formatDate(d.date)}',
      'See how well you match and apply with your CV:',
    ].join('\n');
  }
  final roles = d.roles.map((r) => '${r.name} (${r.openings})').join(', ');
  return [
    '${d.companyName} walk-in drive: ${d.title}',
    '📅 ${formatDate(d.date)}, report by ${formatTime(d.reportingTime)}',
    '📍 ${d.venueName}, ${d.venueCityName}',
    if (roles.isNotEmpty) '💼 $roles',
    'Seats are limited. Check your eligibility and book your place:',
  ].join('\n');
}

/// Everything to promote a drive: a flyer image, the QR code, the message and the link.
Future<void> showShareKit(BuildContext context, Drive d) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _ShareKit(drive: d),
);

class _ShareKit extends StatefulWidget {
  const _ShareKit({required this.drive});

  final Drive drive;

  @override
  State<_ShareKit> createState() => _ShareKitState();
}

class _ShareKitState extends State<_ShareKit> {
  final _flyerKey = GlobalKey();

  Drive get d => widget.drive;

  String get _file => d.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final link = driveShareLink(d);
    final message = driveShareMessage(d);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text(d.isJob ? 'Share this job' : 'Share this drive', style: text.titleLarge),
          const SizedBox(height: 4),
          Text(
            d.isDraft
                ? "Publish it first: until then the link and QR code show \"not found\"."
                : 'The link and QR code open this ${d.isJob ? 'job' : 'drive'} directly. Anyone can read it; '
                      'candidates sign in to ${d.isJob ? 'apply' : 'enroll'}.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 16),
          Center(
            child: RepaintBoundary(
              key: _flyerKey,
              child: DriveFlyer(drive: d, link: link),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: const Text('Download flyer'),
                onPressed: () async {
                  final png = await capturePng(_flyerKey);
                  if (context.mounted) saveOrExplain(context, '$_file-flyer.png', png, 'image/png');
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Download QR code'),
                onPressed: () async {
                  final png = await qrPng(link);
                  if (context.mounted) saveOrExplain(context, '$_file-qr.png', png, 'image/png');
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Link', style: text.titleSmall),
          const SizedBox(height: 6),
          _CopyBox(value: link, what: 'Link'),
          const SizedBox(height: 16),
          Text('Message', style: text.titleSmall),
          const SizedBox(height: 6),
          _CopyBox(value: '$message\n$link', what: 'Message'),
          const SizedBox(height: 16),
          Text('Post it on', style: text.titleSmall),
          const SizedBox(height: 8),
          ShareTargetsRow(
            targets: ShareTarget.all(
              link: link,
              message: message,
              subject: d.isJob
                  ? '${d.companyName} is hiring: ${d.title}'
                  : '${d.companyName} walk-in drive: ${d.title}',
            ),
          ),
        ],
      ),
    );
  }
}

class _CopyBox extends StatelessWidget {
  const _CopyBox({required this.value, required this.what});

  final String value;
  final String what;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Expanded(child: SelectableText(value)),
        IconButton(
          tooltip: 'Copy ${what.toLowerCase()}',
          icon: const Icon(Icons.copy_rounded),
          onPressed: () => copyText(context, value, what),
        ),
      ],
    ),
  );
}

/// A square poster for social media and notice boards.
class DriveFlyer extends StatelessWidget {
  const DriveFlyer({super.key, required this.drive, required this.link});

  final Drive drive;
  final String link;

  @override
  Widget build(BuildContext context) {
    final d = drive;
    const white = Colors.white;
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: 360,
        height: 450,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Brand.ink),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Flexible(child: BrandMark(size: 16)),
                    const SizedBox(width: 12),
                    Text(
                      d.isJob ? 'NOW HIRING' : 'WALK-IN DRIVE',
                      maxLines: 1,
                      style: const TextStyle(
                        color: Brand.lime,
                        fontSize: 11,
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // The details take what room is left, so a long title or address never pushes the QR off.
                Expanded(
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.companyName.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Brand.onDarkMuted,
                            fontSize: 12,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          d.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: white,
                            fontSize: 26,
                            height: 1.1,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (d.isJob) ...[
                          _line(Icons.place_outlined, d.jobLine),
                          if (d.salary.isNotEmpty) _line(Icons.payments_outlined, d.salary),
                          _line(Icons.event, 'Apply by ${formatDate(d.date)}'),
                        ] else ...[
                          _line(Icons.event, '${formatDate(d.date)} · ${formatTime(d.reportingTime)}'),
                          _line(Icons.place_outlined, '${d.venueName}, ${d.venueCityName}'),
                          _line(Icons.work_outline, d.roles.map((r) => r.name).join(' · ')),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scan to check your match\nand ${d.isJob ? 'apply' : 'book your seat'}',
                            style: const TextStyle(
                              color: white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Free for candidates',
                            style: TextStyle(color: Brand.lime, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          const Text('Built by $companyName', style: TextStyle(color: Brand.onDarkMuted, fontSize: 10)),
                        ],
                      ),
                    ),
                    BrandQr(
                      data: link,
                      size: 116,
                      semanticLabel: 'QR code that opens this ${d.isJob ? 'job' : 'drive'}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _line(IconData icon, String s) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: Brand.lime),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            s,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
