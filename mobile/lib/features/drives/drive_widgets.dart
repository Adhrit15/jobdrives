import 'package:material_ui/material_ui.dart';

import 'drive_models.dart';

enum PillTone { good, warn, bad, info, muted }

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, this.tone = PillTone.info, this.icon});

  final String label;
  final PillTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final (bg, fg) = switch (tone) {
      PillTone.good => (const Color(0xFFDDF3E4), const Color(0xFF14532D)),
      PillTone.warn => (const Color(0xFFFFF1D6), const Color(0xFF7A4B00)),
      PillTone.bad => (s.errorContainer, s.onErrorContainer),
      PillTone.info => (s.primaryContainer, s.onPrimaryContainer),
      PillTone.muted => (s.surfaceContainerHighest, s.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg)),
          ),
        ],
      ),
    );
  }
}

PillTone toneFor(String status) => switch (status) {
  'CONFIRMED' => PillTone.good,
  'PENDING' || 'WAITLISTED' => PillTone.warn,
  'REJECTED' => PillTone.bad,
  _ => PillTone.muted,
};

class EnrollmentStatusPill extends StatelessWidget {
  const EnrollmentStatusPill({super.key, required this.status, this.waitlistPosition});

  final String status;
  final int? waitlistPosition;

  @override
  Widget build(BuildContext context) {
    final label = status == 'WAITLISTED' && waitlistPosition != null
        ? 'Waitlist #$waitlistPosition'
        : statusLabel(status);
    return StatusPill(label: label, tone: toneFor(status));
  }
}

/// "82% match" in a ring. The word "profile match" is used wherever there is room (D-57).
class ScoreBadge extends StatelessWidget {
  const ScoreBadge({super.key, required this.score, this.size = 56, this.overridden = false});

  final int score;
  final double size;
  final bool overridden;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final color = score >= 70
        ? const Color(0xFF1B7F4A)
        : score >= 40
        ? const Color(0xFFB7791F)
        : s.outline;
    // Grows a little with large text, and the number shrinks to fit rather than overflowing the ring.
    final grow = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.5);
    return Semantics(
      label: '$score percent profile match${overridden ? ', adjusted by recruiter' : ''}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size * grow,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: score / 100,
                strokeWidth: 5,
                color: color,
                backgroundColor: s.surfaceContainerHighest,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$score%',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (overridden) Icon(Icons.edit, size: 10, color: s.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class IconLine extends StatelessWidget {
  const IconLine({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

/// Slots left out of the cap, with a bar.
class SlotsBar extends StatelessWidget {
  const SlotsBar({super.key, required this.drive});

  final Drive drive;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final filled = drive.enrollmentCap == 0 ? 0.0 : drive.activeCount / drive.enrollmentCap;
    final label = drive.isFull
        ? 'Full · ${drive.activeCount} enrolled'
        : !drive.isOpen
        ? 'Enrollment closed · ${drive.activeCount} enrolled'
        : '${drive.slotsLeft} of ${drive.enrollmentCap} slots left · ${drive.activeCount} enrolled';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: filled.clamp(0, 1),
            minHeight: 6,
            color: drive.slotsLeft <= drive.enrollmentCap * 0.1 ? s.error : s.primary,
            backgroundColor: s.surfaceContainerHighest,
            semanticsLabel: label,
          ),
        ),
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );
}

/// The four score components, so the number is never a black box.
class MatchBreakdown extends StatelessWidget {
  const MatchBreakdown({super.key, required this.match});

  final Match match;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('Required skills', 50, match.requiredPct),
      ('Preferred skills', 20, match.preferredPct),
      ('Experience', 15, match.experiencePct),
      ('Keywords in your CV', 15, match.keywordPct),
    ];
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final (label, weight, pct) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(child: Text('$label ($weight%)', style: text.bodySmall)),
                Text(pct < 0 ? 'n/a' : '$pct%', style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
      ],
    );
  }
}

class SkillChips extends StatelessWidget {
  const SkillChips({super.key, required this.skills, this.tone = PillTone.muted, this.icon});

  final List<Named> skills;
  final PillTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [for (final s in skills) StatusPill(label: s.name, tone: tone, icon: icon)],
  );
}
