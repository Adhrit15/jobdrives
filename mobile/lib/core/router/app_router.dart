import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/status/server_status_screen.dart';

/// Role-based redirects (seeker / recruiter / admin) are added in step 1.1.
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const ServerStatusScreen()),
    ],
  );
});
