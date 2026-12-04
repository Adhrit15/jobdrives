import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_home_screen.dart';
import '../../features/auth/change_password_screen.dart';
import '../../features/auth/sign_in_screen.dart';
import '../../features/auth/staff_sign_in_screen.dart';
import '../../features/auth/verify_otp_screen.dart';
import '../../features/home/home_screen.dart';
import '../auth/auth_controller.dart';
import '../auth/session.dart';

const _publicPaths = {'/sign-in', '/sign-in/verify', '/staff-sign-in'};

/// Pure redirect rules, so they can be tested without widgets.
String? authRedirect(AuthState auth, String location) {
  switch (auth) {
    case AuthRestoring():
      return location == '/splash' ? null : '/splash';
    case SignedOut():
      return _publicPaths.contains(location) ? null : '/sign-in';
    case SignedIn(:final user):
      // A temporary password must be replaced before anything else.
      if (user.mustChangePassword) return location == '/change-password' ? null : '/change-password';
      if (location == '/change-password' && user.isStaff) return null;
      final home = user.role.homePath;
      // Each role may only see its own area.
      return location.startsWith(home) ? null : home;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  ref.listen(authControllerProvider, (_, next) => refresh.value = next);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(refresh.value, state.matchedLocation),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(
        path: '/sign-in/verify',
        redirect: (_, state) => state.extra is OtpChallenge ? null : '/sign-in',
        builder: (_, state) => VerifyOtpScreen(challenge: state.extra! as OtpChallenge),
      ),
      GoRoute(path: '/staff-sign-in', builder: (_, _) => const StaffSignInScreen()),
      GoRoute(path: '/change-password', builder: (_, _) => const ChangePasswordScreen()),
      GoRoute(path: Role.admin.homePath, builder: (_, _) => const AdminHomeScreen()),
      for (final role in [Role.seeker, Role.recruiter])
        GoRoute(path: role.homePath, builder: (_, _) => HomeScreen(role: role)),
    ],
  );
});
