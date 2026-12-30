import 'package:material_ui/material_ui.dart';

import '../../core/widgets/brand.dart';

/// Shown while the saved session is restored.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Semantics(
          label: 'Loading',
          liveRegion: true,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandMark(size: 34),
              SizedBox(height: 22),
              SizedBox(width: 120, child: LinearProgressIndicator(minHeight: 3)),
            ],
          ),
        ),
      ),
    );
  }
}
