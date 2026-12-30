import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import 'drive_models.dart';
import 'drive_widgets.dart';

/// "Add to Google Calendar" for a drive's reporting time (India time), with no sign-in needed.
Uri calendarLink(Drive d) {
  String stamp(String hhmmss) {
    final p = hhmmss.split(':');
    final y = d.date.year.toString().padLeft(4, '0');
    final m = d.date.month.toString().padLeft(2, '0');
    final day = d.date.day.toString().padLeft(2, '0');
    return '$y$m$day'
        'T${p[0].padLeft(2, '0')}${p[1].padLeft(2, '0')}00';
  }

  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': '${d.companyName} walk-in drive: ${d.title}',
    'dates': '${stamp(d.reportingTime)}/${stamp(d.endTime)}',
    'ctz': 'Asia/Kolkata',
    'location': '${d.venueName}, ${d.venueAddress}, ${d.venueCityName}',
    'details': [
      'Report by ${formatTime(d.reportingTime)}.',
      if (d.whatToBring.isNotEmpty) 'Bring: ${d.whatToBring}',
      'Details on JobDrives.',
    ].join('\n'),
  });
}

/// What to bring, how selection works, whom to ask, and the map: the questions candidates have.
class DriveInfoSections extends StatelessWidget {
  const DriveInfoSections({super.key, required this.drive});

  final Drive drive;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final d = drive;
    // A job has no day to prepare for.
    if (d.isJob) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (d.mapUrl != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.map_outlined),
                label: const Text('Open map'),
                onPressed: () => launchUrl(Uri.parse(d.mapUrl!), webOnlyWindowName: '_blank'),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Add to calendar'),
              onPressed: () => launchUrl(calendarLink(d), webOnlyWindowName: '_blank'),
            ),
          ],
        ),
        if (d.whatToBring.isNotEmpty) ...[
          const SectionTitle('What to bring'),
          Text(d.whatToBring, style: text.bodyLarge),
        ],
        if (d.selectionProcess.isNotEmpty) ...[
          const SectionTitle('How selection works'),
          Text(d.selectionProcess, style: text.bodyLarge),
        ],
        if (d.contactNote.isNotEmpty) ...[
          const SectionTitle('Questions on the day'),
          Text(d.contactNote, style: text.bodyLarge),
        ],
      ],
    );
  }
}

/// The candidate's token for the desk, and whether they've checked in.
class TokenBadge extends StatelessWidget {
  const TokenBadge({super.key, required this.tokenNo, required this.checkedIn});

  final int tokenNo;
  final bool checkedIn;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: 'Your token number is $tokenNo${checkedIn ? ', checked in' : ''}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: Brand.ink, borderRadius: BorderRadius.circular(14)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TOKEN', style: text.labelSmall?.copyWith(color: Brand.onDarkMuted, letterSpacing: 1.2)),
                  Text(
                    '#$tokenNo',
                    style: text.headlineSmall?.copyWith(color: Brand.lime, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Flexible(
                child: Text(
                  checkedIn ? 'Checked in' : 'Show this at the desk',
                  style: text.bodySmall?.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The candidate's result once the recruiter publishes it.
class ResultCard extends StatelessWidget {
  const ResultCard({super.key, required this.result, this.note, required this.companyName});

  final String result;
  final String? note;
  final String companyName;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final (icon, title, body, bg) = switch (result) {
      'SELECTED' => (
        Icons.celebration_outlined,
        "You've been selected",
        '$companyName will contact you about the next steps.',
        Brand.lime.withValues(alpha: 0.35),
      ),
      'ON_HOLD' => (
        Icons.hourglass_bottom_rounded,
        "You're on hold",
        '$companyName is still deciding and may contact you.',
        scheme.tertiaryContainer,
      ),
      _ => (
        Icons.info_outline,
        'Not selected this time',
        "Thank you for coming. Keep an eye out for $companyName's next drive.",
        scheme.surfaceContainerHighest,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Card(
        color: bg,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Result: $title', style: text.titleMedium),
                    const SizedBox(height: 4),
                    Text(body),
                    if (note != null && note!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Note from the recruiter: $note', style: text.bodyMedium),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
