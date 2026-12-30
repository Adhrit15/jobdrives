import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/motion.dart';

class JobDriveApp extends ConsumerWidget {
  const JobDriveApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'JobDrives by BhaskyITSolutions',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      routerConfig: ref.watch(routerProvider),
      // One background behind every page; pages and their surfaces are translucent.
      builder: (_, child) => AuroraBackground(child: child!),
    );
  }
}
