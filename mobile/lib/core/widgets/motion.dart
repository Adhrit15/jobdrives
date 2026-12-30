import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Every moving part of the design. All of it stands still when the system asks for reduced motion.
bool reducedMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

const fluid = Curves.easeOutQuint;

/// Slow drifting colour behind every screen. The glass surfaces are translucent and sit on this.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> with WidgetsBindingObserver {
  final _phase = ValueNotifier(0.0);
  Timer? _timer;

  // The drift is slow, so a dozen repaints a second look continuous and spare the battery.
  static const _step = Duration(milliseconds: 80);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reducedMotion(context) ? _stop() : _start();
  }

  void _start() => _timer ??= Timer.periodic(_step, (_) => _phase.value += 0.0055);

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      state == AppLifecycleState.resumed && !reducedMotion(context) ? _start() : _stop();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(child: CustomPaint(painter: _AuroraPainter(_phase))),
      widget.child,
    ],
  );
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.phase) : super(repaint: phase);

  final ValueListenable<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    final t = phase.value;
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = Brand.ink);
    final reach = math.max(size.width, size.height);
    void blob(Color color, double x, double y, double r, double dx, double dy) {
      final center = Offset(
        size.width * (x + 0.12 * math.sin(t + dx)),
        size.height * (y + 0.12 * math.cos(t * 0.8 + dy)),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color,
              color.withValues(alpha: color.a * 0.35),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(Rect.fromCircle(center: center, radius: reach * r)),
      );
    }

    blob(const Color(0x990B5F6B), 0.12, 0.05, 0.55, 0, 1);
    blob(const Color(0x8A1E3F9E), 0.95, 0.30, 0.55, 2, 3);
    blob(const Color(0x4D4E7A16), 0.45, 1.05, 0.50, 4, 5);
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.phase != phase;
}

/// Content that rises into place when it first appears; [index] staggers a list.
class Reveal extends StatelessWidget {
  const Reveal({super.key, this.index = 0, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reducedMotion(context)) return child;
    final wait = 70 * index.clamp(0, 8);
    final total = 620 + wait;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: fluid),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 28 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}

/// The colour that follows the pointer across a panel.
class Spotlight extends StatefulWidget {
  const Spotlight({super.key, required this.color, required this.child, this.radius = 260});

  final Color color;
  final double radius;
  final Widget child;

  @override
  State<Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<Spotlight> {
  final _at = ValueNotifier<Offset?>(null);

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onHover: (e) => _at.value = e.localPosition,
    onExit: (_) => _at.value = null,
    child: CustomPaint(painter: _SpotlightPainter(_at, widget.color, widget.radius), child: widget.child),
  );
}

class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter(this.at, this.color, this.radius) : super(repaint: at);

  final ValueListenable<Offset?> at;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final p = at.value;
    if (p == null) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: p, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.color != color || old.at != at;
}

/// A glass card you can open: it lifts, its edge lights up and a glow follows the pointer.
class HoverCard extends StatefulWidget {
  const HoverCard({super.key, required this.child, required this.onTap, this.accent = Brand.lime});

  final Widget child;
  final VoidCallback onTap;
  final Color accent;

  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool _over = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final still = reducedMotion(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 320);
    final radius = BorderRadius.circular(22);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AnimatedScale(
        scale: _down && !still ? 0.985 : 1,
        duration: const Duration(milliseconds: 140),
        child: AnimatedContainer(
          duration: duration,
          curve: fluid,
          transform: Matrix4.translationValues(0, _over && !still ? -5 : 0, 0),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: Brand.glass(_over ? 1.6 : 1),
            border: Border.all(color: _over ? widget.accent.withValues(alpha: 0.65) : Brand.glassLine),
            boxShadow: [
              BoxShadow(
                color: _over ? widget.accent.withValues(alpha: 0.16) : Colors.transparent,
                blurRadius: 32,
                // Only outside the card: it would show through the glass.
                blurStyle: BlurStyle.outer,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onTap,
                onHover: (v) => setState(() => _over = v),
                onFocusChange: (v) => setState(() => _over = v),
                onHighlightChanged: (v) => setState(() => _down = v),
                hoverColor: Colors.transparent,
                child: Spotlight(color: widget.accent, child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Headline text filled with a gradient.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, this.style, this.colors = const [Colors.white, Color(0xFFB9F3E4)]});

  final String text;
  final TextStyle? style;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (r) => LinearGradient(colors: colors).createShader(r),
    child: Text(text, style: style?.copyWith(color: Colors.white)),
  );
}

/// Card shapes with a passing sheen, shown while a list loads.
class SkeletonCards extends StatefulWidget {
  const SkeletonCards({super.key});

  @override
  State<SkeletonCards> createState() => _SkeletonCardsState();
}

class _SkeletonCardsState extends State<SkeletonCards> with SingleTickerProviderStateMixin {
  late final _sheen = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reducedMotion(context) ? _sheen.stop() : _sheen.repeat();
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  Widget _bar(double width, double height) => FractionallySizedBox(
    widthFactor: width,
    child: Container(
      height: height,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _sheen,
    builder: (_, child) => ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment(-3 + 4 * _sheen.value, 0),
        end: Alignment(-1 + 4 * _sheen.value, 0.3),
        colors: const [Color(0x14FFFFFF), Color(0x38FFFFFF), Color(0x14FFFFFF)],
      ).createShader(r),
      child: child,
    ),
    child: Column(
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(0.35, 12),
                const SizedBox(height: 12),
                _bar(0.7, 20),
                const SizedBox(height: 18),
                _bar(0.55, 12),
                const SizedBox(height: 10),
                _bar(0.45, 12),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Lifts the bottom navigation off the edge as a rounded glass dock.
class GlassDock extends StatelessWidget {
  const GlassDock({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: Brand.glass(1.4),
            border: Border.all(color: Brand.glassLine),
          ),
          child: MediaQuery.removePadding(context: context, removeBottom: true, child: child),
        ),
      ),
    ),
  );
}

/// Keeps a screen readable on a wide window.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, this.max = 1080, required this.child});

  final double max;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: child,
    ),
  );
}

/// Lets a list fade out above the dock instead of being cut off.
class FadeAboveDock extends StatelessWidget {
  const FadeAboveDock({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (r) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const [Colors.white, Colors.white, Color(0x00FFFFFF)],
      stops: [0, (1 - 28 / r.height).clamp(0.0, 1.0), 1],
    ).createShader(r),
    child: child,
  );
}

/// Page change: the old page fades back while the new one glides up.
Page<void> fluidPage(BuildContext context, GoRouterState state, Widget child) {
  final still = reducedMotion(context);
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: still ? Duration.zero : const Duration(milliseconds: 460),
    reverseTransitionDuration: still ? Duration.zero : const Duration(milliseconds: 300),
    transitionsBuilder: (_, enter, leave, child) {
      final shown = CurvedAnimation(
        parent: enter,
        curve: const Interval(0.25, 1, curve: fluid),
      );
      final gone = CurvedAnimation(
        parent: leave,
        curve: const Interval(0, 0.35, curve: Curves.easeOut),
      );
      return FadeTransition(
        opacity: ReverseAnimation(gone),
        child: FadeTransition(
          opacity: shown,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.035), end: Offset.zero).animate(shown),
            child: child,
          ),
        ),
      );
    },
  );
}
