import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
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
      PillTone.good => (Brand.lime, Brand.ink),
      PillTone.warn => (Brand.amber.withValues(alpha: 0.18), Brand.amber),
      PillTone.bad => (s.error.withValues(alpha: 0.18), s.error),
      PillTone.info => (Brand.aqua.withValues(alpha: 0.16), Brand.aqua),
      PillTone.muted => (Colors.white.withValues(alpha: 0.10), s.onSurface),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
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

String applicationLabel(String status) => switch (status) {
  'PENDING' => 'Applied',
  'CONFIRMED' => 'Moving forward',
  'REJECTED' => 'Not taken forward',
  _ => 'Withdrawn',
};

class EnrollmentStatusPill extends StatelessWidget {
  const EnrollmentStatusPill({super.key, required this.status, this.waitlistPosition, this.job = false});

  final String status;
  final int? waitlistPosition;

  /// A job application, which is worded differently from a place at a drive.
  final bool job;

  @override
  Widget build(BuildContext context) {
    final label = job
        ? applicationLabel(status)
        : status == 'WAITLISTED' && waitlistPosition != null
        ? 'Waitlist #$waitlistPosition'
        : statusLabel(status);
    return StatusPill(label: label, tone: toneFor(status));
  }
}

/// A ring or bar that fills up when it first appears.
class _Filling extends StatelessWidget {
  const _Filling({required this.value, required this.builder});

  final double value;
  final Widget Function(double value) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: Duration(milliseconds: reducedMotion(context) ? 0 : 1100),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => builder(v),
  );
}

/// "82% match" in a ring. The word "profile match" is used wherever there is room (D-57).
class ScoreBadge extends StatelessWidget {
  const ScoreBadge({super.key, required this.score, this.size = 56, this.overridden = false});

  final int score;
  final double size;
  final bool overridden;

  @override
  Widget build(BuildContext context) {
    // On a charcoal disc in both themes, so lime reads well.
    final color = score >= 70
        ? Brand.lime
        : score >= 40
        ? const Color(0xFFFFB547)
        : const Color(0xFF8A8F98);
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
            const DecoratedBox(
              decoration: BoxDecoration(color: Brand.ink, shape: BoxShape.circle),
              child: SizedBox.expand(),
            ),
            Padding(
              padding: const EdgeInsets.all(3),
              child: SizedBox.expand(
                child: _Filling(
                  value: score / 100,
                  builder: (v) => CircularProgressIndicator(
                    value: v,
                    strokeWidth: 4,
                    strokeCap: StrokeCap.round,
                    color: color,
                    backgroundColor: Brand.inkLine,
                  ),
                ),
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
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    if (overridden) const Icon(Icons.edit, size: 10, color: Brand.onDarkMuted),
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

/// The drive's day as a charcoal tile: big lime day number over the month.
class DateTile extends StatelessWidget {
  const DateTile({super.key, required this.date});

  final DateTime date;

  static const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

  @override
  Widget build(BuildContext context) {
    final grow = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.5);
    return ExcludeSemantics(
      child: Container(
        width: 54 * grow,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Brand.aqua.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Brand.aqua.withValues(alpha: 0.35)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Text(
                '${date.day}',
                textScaler: TextScaler.noScaling,
                style: TextStyle(color: Brand.aqua, fontSize: 24 * grow, fontWeight: FontWeight.w900, height: 1),
              ),
              const SizedBox(height: 2),
              Text(
                _months[date.month - 1],
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11 * grow,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The square at the start of a card: a drive's date, or a briefcase for a job.
class PostingTile extends StatelessWidget {
  const PostingTile({super.key, required this.drive});

  final Drive drive;

  @override
  Widget build(BuildContext context) {
    if (!drive.isJob) return DateTile(date: drive.date);
    return ExcludeSemantics(
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Brand.lime, Brand.mint],
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.work_outline, color: Brand.ink, size: 28),
      ),
    );
  }
}

/// When and where for a drive; terms, pay and closing date for a job.
class PostingFacts extends StatelessWidget {
  const PostingFacts({super.key, required this.drive, this.showSeats = true});

  final Drive drive;
  final bool showSeats;

  @override
  Widget build(BuildContext context) {
    final d = drive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (d.isJob) ...[
          IconLine(icon: Icons.place_outlined, text: d.jobLine),
          if (d.salary.isNotEmpty) IconLine(icon: Icons.payments_outlined, text: d.salary),
          IconLine(
            icon: Icons.event,
            text: d.status == 'CLOSED' ? 'Applications closed' : 'Apply by ${formatDate(d.date)}',
          ),
        ] else ...[
          IconLine(icon: Icons.schedule, text: '${formatDate(d.date)} · report by ${formatTime(d.reportingTime)}'),
          IconLine(icon: Icons.place_outlined, text: '${d.venueName}, ${d.venueCityName}'),
          if (showSeats) ...[const SizedBox(height: 12), SlotsBar(drive: d)],
        ],
      ],
    );
  }
}

/// The search box at the top of the lists.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.label,
    required this.active,
    required this.onSearch,
  });

  final TextEditingController controller;
  final String label;

  /// A search is applied, so it can be cleared.
  final bool active;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: label,
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.never,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: !active
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: () {
                controller.clear();
                onSearch('');
              },
            ),
    ),
    onSubmitted: onSearch,
  );
}

/// Cards in one column on a phone and two on a wide screen.
class CardColumns extends StatelessWidget {
  const CardColumns({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final n = box.maxWidth >= 780 && children.length > 1 ? 2 : 1;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < n; c++) ...[
            if (c > 0) const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (var i = c; i < children.length; i += n) children[i]],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// All, walk-in drives or jobs.
class PostingFilterChips extends StatelessWidget {
  const PostingFilterChips({super.key, required this.value, required this.onChanged});

  final PostingFilter value;
  final ValueChanged<PostingFilter> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final f in PostingFilter.values)
        ChoiceChip(label: Text(f.label), selected: value == f, onSelected: (_) => onChanged(f)),
    ],
  );
}

/// The seeker's interview slot: a charcoal card with the time in lime, so it stands out (D-70).
class InterviewSlotCard extends StatelessWidget {
  const InterviewSlotCard({super.key, required this.slot, this.pending = false});

  final InterviewSlot slot;

  /// The recruiter hasn't approved the enrollment yet: the slot is held, not final.
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: 'Your interview slot: ${slot.label}${pending ? ', held while the recruiter reviews' : ''}',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Brand.lime.withValues(alpha: 0.16), Brand.aqua.withValues(alpha: 0.10)]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Brand.lime.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            const Icon(Icons.schedule, color: Brand.lime),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pending ? 'INTERVIEW SLOT (HELD)' : 'YOUR INTERVIEW SLOT',
                    style: text.labelSmall?.copyWith(
                      color: Brand.lime,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    slot.label,
                    style: text.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Slot ${slot.number} · India time. We\'ll alert you if it changes.',
                    style: text.bodySmall?.copyWith(color: Brand.onDarkMuted),
                  ),
                ],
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
          child: _Filling(
            value: filled.clamp(0, 1),
            builder: (v) => LinearProgressIndicator(
              value: v,
              minHeight: 6,
              color: drive.slotsLeft <= drive.enrollmentCap * 0.1 ? s.error : Brand.aqua,
              backgroundColor: Colors.white.withValues(alpha: 0.10),
              semanticsLabel: label,
            ),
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
