import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

/// The wordmark: "job" in white, "drives" in lime, and a lime square. Only used on charcoal.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, fontWeight: FontWeight.w900, letterSpacing: -size * 0.04, height: 1);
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
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Brand.lime, Brand.mint]),
                borderRadius: BorderRadius.circular(size * 0.26),
              ),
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

/// The opening block of a screen: headline and search, straight on the background.
class HeroBand extends StatelessWidget {
  const HeroBand({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 28)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(padding: padding, child: child);
}

/// The company behind a posting, above its title.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = Brand.lime});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color, letterSpacing: 0.1));
}

/// The company behind JobDrives. Shown on every screen (D-79).
const companyName = 'BhaskyITSolutions';
const companyUrl = 'https://mybitsolutions.com/';

/// "Built by BhaskyITSolutions", linking to the company's website.
class BuiltByCredit extends StatelessWidget {
  const BuiltByCredit({super.key});

  @override
  Widget build(BuildContext context) {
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
              style: const TextStyle(fontSize: 12, color: Brand.onDarkMuted, letterSpacing: 0.2),
              children: const [
                TextSpan(text: 'Built by '),
                TextSpan(
                  text: companyName,
                  style: TextStyle(fontWeight: FontWeight.w800, color: Brand.lime),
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
  Widget build(BuildContext context) => const SafeArea(
    top: false,
    child: SizedBox(height: 32, child: Center(child: BuiltByCredit())),
  );
}
