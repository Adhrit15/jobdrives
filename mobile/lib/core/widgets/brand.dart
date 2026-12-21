import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// The wordmark: "job" in white, "drives" in lime, and a lime square. Only used on charcoal.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, fontWeight: FontWeight.w900, letterSpacing: -0.6, height: 1);
    return Semantics(
      label: 'JobDrives',
      excludeSemantics: true,
      // A logo: it keeps its size when the system text size changes, and shrinks if it has to.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 0.95,
              height: size * 0.95,
              decoration: BoxDecoration(color: Brand.lime, borderRadius: BorderRadius.circular(size * 0.22)),
              alignment: Alignment.center,
              child: Icon(Icons.north_east_rounded, size: size * 0.7, color: Brand.ink),
            ),
            SizedBox(width: size * 0.4),
            Text(
              'job',
              textScaler: TextScaler.noScaling,
              style: style.copyWith(color: Colors.white),
            ),
            Text(
              'drives',
              textScaler: TextScaler.noScaling,
              style: style.copyWith(color: Brand.lime),
            ),
          ],
        ),
      ),
    );
  }
}

/// A charcoal block at the top of a screen, with rounded lower corners.
class HeroBand extends StatelessWidget {
  const HeroBand({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 28)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Brand.ink,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: padding,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: child,
      ),
    );
  }
}

/// A small uppercase label, e.g. above a headline. Lime on charcoal, deep green on paper.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.onDark = false});

  final String text;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      color: onDark ? Brand.lime : (Theme.of(context).brightness == Brightness.light ? Brand.limeDeep : Brand.lime),
      letterSpacing: 1.4,
      fontWeight: FontWeight.w800,
    ),
  );
}

/// The company behind JobDrives. Shown on every screen (D-79).
const companyName = 'BhaskyITSolutions';
const companyUrl = 'https://mybitsolutions.com/';

/// "Built by BhaskyITSolutions", linking to the company's website.
class BuiltByCredit extends StatelessWidget {
  const BuiltByCredit({super.key, this.onDark = false});

  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final muted = onDark ? Brand.onDarkMuted : Theme.of(context).colorScheme.onSurfaceVariant;
    final strong = onDark
        ? Brand.lime
        : (Theme.of(context).brightness == Brightness.light ? Brand.limeDeep : Brand.lime);
    return Semantics(
      link: true,
      label: 'Built by $companyName. Opens their website.',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => launchUrl(Uri.parse(companyUrl), webOnlyWindowName: '_blank'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 12, color: muted, letterSpacing: 0.2),
              children: [
                const TextSpan(text: 'Built by '),
                TextSpan(
                  text: companyName,
                  style: TextStyle(fontWeight: FontWeight.w800, color: strong),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A slim footer with the credit, for the bottom of every screen.
class CreditFooter extends StatelessWidget {
  const CreditFooter({super.key});

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: SafeArea(
      top: false,
      child: SizedBox(height: 28, child: Center(child: BuiltByCredit())),
    ),
  );
}
