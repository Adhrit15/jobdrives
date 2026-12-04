import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/app_theme.dart';

/// The wordmark: "job" in white, "drives" in lime, and a lime square. Only used on charcoal.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, fontWeight: FontWeight.w900, letterSpacing: -0.6, height: 1);
    return Semantics(
      label: 'Job Drives',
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

/// One published demo account (D-68).
class DemoAccount {
  const DemoAccount(this.role, this.email, [this.password]);

  final String role;
  final String email;
  final String? password;
}

const demoAdmin = DemoAccount('Admin', 'admin@demo.example', 'Demo-Admin-2026');
const demoRecruiter = DemoAccount('Recruiter', 'recruiter@demo.example', 'Demo-Recruiter-2026');
const demoSeeker = DemoAccount('Job seeker', 'seeker@demo.example');

/// Shown only in the public demo build: the test accounts, each with a button that fills the form.
class DemoAccountsCard extends StatelessWidget {
  const DemoAccountsCard({super.key, required this.accounts, required this.onUse, this.note});

  final List<DemoAccount> accounts;
  final ValueChanged<DemoAccount> onUse;
  final String? note;

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.demo) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: Brand.ink,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Brand.lime, width: 1.5),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Eyebrow('Demo accounts', onDark: true),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note!, style: text.bodySmall?.copyWith(color: Brand.onDarkMuted)),
          ],
          const SizedBox(height: 6),
          for (final a in accounts)
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.role, style: text.titleSmall?.copyWith(color: Colors.white)),
                        SelectableText(
                          a.password == null ? a.email : '${a.email}  ·  ${a.password}',
                          style: text.bodySmall?.copyWith(color: Brand.onDarkMuted, fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Brand.lime),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onUse(a);
                  },
                  child: Text('Use', semanticsLabel: 'Use the ${a.role.toLowerCase()} demo account'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
