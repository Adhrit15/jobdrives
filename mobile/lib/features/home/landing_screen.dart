import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/motion.dart';
import '../drives/drive_api.dart';
import '../share/share_site.dart';
import 'choice_art.dart';

class _Choice {
  const _Choice(this.title, this.brief, this.action, this.color, this.art, this.path);

  final String title;
  final String brief;
  final String action;
  final Color color;
  final ChoiceArt art;
  final String path;
}

const _choices = [
  _Choice(
    'Find a job',
    'See how well your CV matches each job, apply with it, and chat with the recruiter.',
    'See jobs',
    Brand.lime,
    ChoiceArt.match,
    '/drives?show=jobs',
  ),
  _Choice(
    'Walk-in drives',
    'Book a seat before you travel. You get an interview time and a token, so there is no queue.',
    'See drives',
    Brand.aqua,
    ChoiceArt.seats,
    '/drives?show=drives',
  ),
  _Choice(
    'Hire people',
    'Post a job or run a walk-in drive. Read ranked applicants, chat, check in and publish results.',
    'Start hiring',
    Brand.coral,
    ChoiceArt.applicants,
    '/sign-up?as=recruiter',
  ),
];

/// The front page: three ways in. Pointing at one opens it up and says what it is.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});

  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen> {
  int _open = 0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 1000;
    final text = Theme.of(context).textTheme;
    final open = ref.watch(publicDrivesProvider('')).value;
    String? live(int i) {
      if (open == null || i == 2) return null;
      final n = open.where((d) => d.isJob == (i == 0)).length;
      return n == 0 ? null : '$n open now';
    }

    void go(int i) => context.go(_choices[i].path);

    return Scaffold(
      bottomNavigationBar: const CreditFooter(),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Padding(
                padding: EdgeInsets.fromLTRB(wide ? 40 : 20, 16, wide ? 40 : 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SiteHeader(),
                    SizedBox(height: wide ? size.height * 0.07 : 36),
                    Reveal(
                      child: Semantics(
                        header: true,
                        child: GradientText(
                          'Your next job, without the queue.',
                          style: wide ? text.displayLarge : text.displaySmall,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Reveal(
                      index: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Text(
                          'Jobs and walk-in drives from companies hiring now. Look around freely; you only need an '
                          'account to apply.',
                          style: text.bodyLarge?.copyWith(color: Brand.onDarkMuted, height: 1.5),
                        ),
                      ),
                    ),
                    SizedBox(height: wide ? 40 : 28),
                    if (wide)
                      LayoutBuilder(
                        builder: (context, box) {
                          const gap = 16.0;
                          final room = box.maxWidth - gap * 2;
                          final big = room * 0.46, small = room * 0.27;
                          return SizedBox(
                            height: (size.height - 430).clamp(330.0, 460.0),
                            child: Row(
                              children: [
                                for (var i = 0; i < _choices.length; i++) ...[
                                  if (i > 0) const SizedBox(width: gap),
                                  AnimatedContainer(
                                    duration: Duration(milliseconds: reducedMotion(context) ? 0 : 560),
                                    curve: fluid,
                                    width: _open == i ? big : small,
                                    child: Reveal(
                                      index: i + 2,
                                      child: _Panel(
                                        choice: _choices[i],
                                        live: live(i),
                                        open: _open == i,
                                        openWidth: big,
                                        onOpen: () => setState(() => _open = i),
                                        onTap: () => go(i),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      )
                    else
                      for (var i = 0; i < _choices.length; i++)
                        Reveal(
                          index: i + 2,
                          child: _RowPanel(choice: _choices[i], live: live(i), onTap: () => go(i)),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The logo and links at the top of the pages anyone can read.
class SiteHeader extends StatelessWidget {
  const SiteHeader({super.key, this.signIn = true});

  final bool signIn;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => context.go('/home'),
            child: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: BrandMark()),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Share JobDrives',
        icon: const Icon(Icons.qr_code_2_rounded),
        onPressed: () => showShareSite(context),
      ),
      if (signIn) ...[
        const SizedBox(width: 4),
        TextButton(onPressed: () => context.go('/sign-in'), child: const Text('Sign in')),
      ],
    ],
  );
}

/// A tall panel on a wide screen. It widens when pointed at or focused, and its brief slides in.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.choice,
    required this.live,
    required this.open,
    required this.openWidth,
    required this.onOpen,
    required this.onTap,
  });

  final _Choice choice;
  final String? live;
  final bool open;
  final double openWidth;
  final VoidCallback onOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = choice;
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(28);
    return Semantics(
      button: true,
      label: '${c.title}. ${c.brief}',
      excludeSemantics: true,
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: open ? 1 : 0),
        duration: Duration(milliseconds: reducedMotion(context) ? 0 : 560),
        curve: fluid,
        builder: (context, t, _) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(const Color(0x1FFFFFFF), c.color.withValues(alpha: 0.26), t)!,
                const Color(0x0AFFFFFF),
              ],
            ),
            border: Border.all(color: Color.lerp(Brand.glassLine, c.color.withValues(alpha: 0.7), t)!),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              onHover: (v) => v ? onOpen() : null,
              onFocusChange: (v) => v ? onOpen() : null,
              hoverColor: Colors.transparent,
              child: Spotlight(
                color: c.color,
                radius: 320,
                child: Stack(
                  children: [
                    Positioned(
                      top: 26,
                      right: 26,
                      width: 120 + 40 * t,
                      height: 120 + 40 * t,
                      child: CustomPaint(painter: ChoiceArtPainter(c.art, c.color, t)),
                    ),
                    Positioned(
                      left: 26,
                      bottom: 24,
                      // Laid out at its open width, so lines don't rewrap while the panel moves.
                      width: openWidth - 52,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (live != null) ...[LivePill(live!, color: c.color), const SizedBox(height: 10)],
                          SizedBox(
                            width: 230 + (openWidth - 282) * t,
                            child: Text(c.title, style: text.headlineLarge?.copyWith(color: Colors.white)),
                          ),
                          ClipRect(
                            child: Align(
                              alignment: Alignment.topLeft,
                              heightFactor: t,
                              child: Opacity(
                                opacity: t,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 10),
                                    Text(c.brief, style: text.bodyLarge?.copyWith(height: 1.45)),
                                    const SizedBox(height: 16),
                                    _Go(c),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The same choice on a phone, where nothing can hover: the brief is always there.
class _RowPanel extends StatelessWidget {
  const _RowPanel({required this.choice, required this.live, required this.onTap});

  final _Choice choice;
  final String? live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = choice;
    final text = Theme.of(context).textTheme;
    return HoverCard(
      accent: c.color,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.title, style: text.headlineSmall),
                  const SizedBox(height: 6),
                  Text(c.brief, style: text.bodyMedium?.copyWith(color: Brand.onDarkMuted, height: 1.45)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Go(c),
                      if (live != null) LivePill(live!, color: c.color),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            SizedBox.square(
              dimension: 68,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: reducedMotion(context) ? 0 : 1400),
                curve: Curves.easeInOutCubic,
                builder: (_, t, _) => CustomPaint(painter: ChoiceArtPainter(c.art, c.color, t)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Go extends StatelessWidget {
  const _Go(this.choice);

  final _Choice choice;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(choice.action, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: choice.color)),
      ),
      const SizedBox(width: 6),
      Icon(Icons.arrow_forward_rounded, size: 20, color: choice.color),
    ],
  );
}

class LivePill extends StatelessWidget {
  const LivePill(this.label, {super.key, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
    child: Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color, fontSize: 13)),
  );
}
