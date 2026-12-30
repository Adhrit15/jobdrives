import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_home_screen.dart';
import '../../features/auth/change_password_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/sign_in_screen.dart';
import '../../features/auth/verify_email_screen.dart';
import '../../features/company/company_screen.dart';
import '../../features/company/company_setup_screen.dart';
import '../../features/legal/legal_screens.dart';
import '../../features/recruiter/cv_bank_screen.dart';
import '../../features/seeker/explore_screen.dart';
import '../../features/seeker/public_drive_screen.dart';
import '../../features/cv/cv_card.dart';
import '../../features/drives/thread_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/profile/onboarding_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/recruiter/drive_form_screen.dart';
import '../../features/recruiter/job_form_screen.dart';
import '../../features/recruiter/recruiter_drive_screen.dart';
import '../../features/recruiter/recruiter_home_screen.dart';
import '../../features/seeker/drive_detail_screen.dart';
import '../../features/seeker/notifications_view.dart';
import '../../features/seeker/seeker_shell.dart';
import '../auth/auth_controller.dart';
import '../auth/session.dart';

const _signedOutPaths = {'/sign-in', '/sign-up', '/verify-email', '/forgot-password'};

/// Readable by anyone, signed in or not.
bool _openToAll(String location) =>
    location == '/privacy' || location == '/terms' || location == '/drives' || location.startsWith('/drive/');

/// A drive a signed-out visitor opened from a shared link; they land on it after signing in.
String? returnToDrive;

/// The address the app was opened at, kept while the saved session is restored.
String? pendingDeepLink;

/// Redirect rules, kept free of widgets so they can be tested.
String? authRedirect(AuthState auth, String location) {
  switch (auth) {
    case AuthRestoring():
      return location == '/splash' ? null : '/splash';
    case SignedOut():
      // Visitors start on the open drives; only enrolling (or running drives) needs an account.
      return _signedOutPaths.contains(location) || _openToAll(location) ? null : '/drives';
    case SignedIn(:final user):
      // A temporary password must be replaced before anything else.
      if (user.mustChangePassword) return location == '/change-password' ? null : '/change-password';
      if (location == '/change-password') return null;
      if (location == '/privacy' || location == '/terms') return null;
      // A shared drive link opens the drive in the seeker's own area.
      if (location.startsWith('/drive/')) {
        if (user.isStaff) return null;
        final id = location.substring('/drive/'.length);
        // A new candidate fills in their profile first, then comes back to this drive.
        if (!user.profileComplete) {
          returnToDrive = id;
          return '/onboarding';
        }
        return '${user.role.homePath}/drives/$id';
      }
      // Signed-in people browse drives in their own area.
      if (location == '/drives') return user.role.homePath;
      // Seekers set up their profile before anything else; eligibility needs it.
      if (!user.isStaff) {
        if (!user.profileComplete) return location == '/onboarding' ? null : '/onboarding';
        if (location == '/onboarding') return user.role.homePath;
        final pending = returnToDrive;
        if (pending != null && location == user.role.homePath) {
          returnToDrive = null;
          return '${user.role.homePath}/drives/$pending';
        }
      }
      // Recruiters join or register a company, and are approved, before anything else (D-72).
      if (user.role == Role.recruiter) {
        if (!user.canRecruit) return location == '/recruiter/setup' ? null : '/recruiter/setup';
        if (location == '/recruiter/setup') return '/recruiter';
      }
      // The platform admin may also run their own company's drives.
      if (user.role == Role.admin &&
          user.canRecruit &&
          location.startsWith('/recruiter') &&
          location != '/recruiter/setup') {
        return null;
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
    redirect: (context, state) {
      final auth = refresh.value;
      final location = state.matchedLocation;
      // A link opened from outside (a shared drive's QR code, Google Drive's return) arrives while the
      // session is still being restored; keep it, and go there once we know who is signed in.
      if (auth is AuthRestoring) {
        if (location != '/splash') pendingDeepLink = state.uri.toString();
        return authRedirect(auth, location);
      }
      final pending = pendingDeepLink;
      if (location == '/splash' && pending != null) {
        pendingDeepLink = null;
        return pending;
      }
      return authRedirect(auth, location);
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/sign-up', builder: (_, _) => const SignInScreen(startWithSignUp: true)),
      GoRoute(
        path: '/verify-email',
        redirect: (_, state) => state.extra is EmailCode ? null : '/sign-in',
        builder: (_, state) => VerifyEmailScreen(code: state.extra! as EmailCode),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, state) => ForgotPasswordScreen(email: state.extra is String ? state.extra! as String : ''),
      ),
      GoRoute(path: '/privacy', builder: (_, _) => const LegalScreen.privacy()),
      GoRoute(path: '/terms', builder: (_, _) => const LegalScreen.terms()),
      GoRoute(path: '/drives', builder: (_, _) => const ExploreScreen()),
      GoRoute(
        path: '/drive/:id',
        builder: (_, s) => PublicDriveScreen(driveId: s.pathParameters['id']!),
      ),
      GoRoute(path: '/change-password', builder: (_, _) => const ChangePasswordScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: Role.admin.homePath,
        builder: (_, s) => AdminHomeScreen(storageResult: s.uri.queryParameters['storage']),
      ),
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
          GoRoute(path: 'jobs/new', builder: (_, _) => const JobFormScreen()),
          GoRoute(
            path: 'drives/:id',
            builder: (_, s) => RecruiterDriveScreen(driveId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'enrollments/:id/messages',
            builder: (_, s) => ThreadScreen(enrollmentId: s.pathParameters['id']!, asRecruiter: true),
          ),
          GoRoute(path: 'alerts', builder: (_, _) => const NotificationsScreen()),
          GoRoute(path: 'setup', builder: (_, _) => const CompanySetupScreen()),
          GoRoute(
            path: 'company',
            builder: (_, s) => CompanyScreen(driveResult: s.uri.queryParameters['drive']),
          ),
          GoRoute(path: 'cv-bank', builder: (_, _) => const CvBankScreen()),
        ],
      ),
    ],
  );
});
