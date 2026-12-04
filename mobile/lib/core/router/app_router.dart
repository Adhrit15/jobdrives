import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_home_screen.dart';
import '../../features/auth/change_password_screen.dart';
import '../../features/auth/sign_in_screen.dart';
import '../../features/auth/staff_sign_in_screen.dart';
import '../../features/auth/verify_otp_screen.dart';
import '../../features/cv/cv_card.dart';
import '../../features/drives/thread_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/profile/onboarding_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/recruiter/drive_form_screen.dart';
import '../../features/recruiter/recruiter_drive_screen.dart';
import '../../features/recruiter/recruiter_home_screen.dart';
import '../../features/seeker/drive_detail_screen.dart';
import '../../features/seeker/notifications_view.dart';
import '../../features/seeker/seeker_shell.dart';
import '../widgets/brand.dart';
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
      // Seekers set up their profile before anything else; eligibility needs it.
      if (!user.isStaff) {
        if (!user.profileComplete) return location == '/onboarding' ? null : '/onboarding';
        if (location == '/onboarding') return user.role.homePath;
      }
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
      GoRoute(
        path: '/staff-sign-in',
        builder: (_, state) =>
            StaffSignInScreen(prefill: state.extra is DemoAccount ? state.extra! as DemoAccount : null),
      ),
      GoRoute(path: '/change-password', builder: (_, _) => const ChangePasswordScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: Role.admin.homePath, builder: (_, _) => const AdminHomeScreen()),
      GoRoute(
        path: Role.seeker.homePath,
        builder: (_, _) => const SeekerShell(),
        routes: [
          GoRoute(path: 'profile', builder: (_, _) => const ProfileScreen()),
          GoRoute(path: 'cv', builder: (_, _) => const CvScreen()),
          GoRoute(
            path: 'drives/:id',
            builder: (_, s) => DriveDetailScreen(driveId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'enrollments/:id/messages',
            builder: (_, s) => ThreadScreen(enrollmentId: s.pathParameters['id']!, asRecruiter: false),
          ),
        ],
      ),
      GoRoute(
        path: Role.recruiter.homePath,
        builder: (_, _) => const RecruiterHomeScreen(),
        routes: [
          GoRoute(path: 'drives/new', builder: (_, _) => const DriveFormScreen()),
          GoRoute(
            path: 'drives/:id',
            builder: (_, s) => RecruiterDriveScreen(driveId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'enrollments/:id/messages',
            builder: (_, s) => ThreadScreen(enrollmentId: s.pathParameters['id']!, asRecruiter: true),
          ),
          GoRoute(path: 'alerts', builder: (_, _) => const NotificationsScreen()),
        ],
      ),
    ],
  );
});
