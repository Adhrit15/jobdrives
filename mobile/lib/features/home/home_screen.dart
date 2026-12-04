import 'package:material_ui/material_ui.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Semantics(label: 'Loading', liveRegion: true, child: const CircularProgressIndicator()),
      ),
    );
  }
}
