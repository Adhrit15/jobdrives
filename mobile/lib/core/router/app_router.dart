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
import '../../features/home/landing_screen.dart';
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
import '../widgets/motion.dart';

const _signedOutPaths = {'/sign-in', '/sign-up', '/verify-email', '/forgot-password'};

/// Readable by anyone, signed in or not.
bool _openToAll(String location) =>
    location == '/home' ||
    location == '/privacy' ||
    location == '/terms' ||
    location == '/drives' ||
    location.startsWith('/drive/');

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
      // Visitors start on the front page; only applying, enrolling or hiring needs an account.
      return _signedOutPaths.contains(location) || _openToAll(location) ? null : '/home';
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
      if (location == '/drives' || location == '/home') return user.role.homePath;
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
      GoRoute(path: '/home', pageBuilder: (c, s) => fluidPage(c, s, const LandingScreen())),
      GoRoute(path: '/splash', pageBuilder: (c, s) => fluidPage(c, s, const SplashScreen())),
      GoRoute(path: '/sign-in', pageBuilder: (c, s) => fluidPage(c, s, const SignInScreen())),
      GoRoute(
        path: '/sign-up',
        pageBuilder: (c, s) =>
            fluidPage(c, s, SignInScreen(startWithSignUp: true, hiring: s.uri.queryParameters['as'] == 'recruiter')),
      ),
      GoRoute(
        path: '/verify-email',
        redirect: (_, state) => state.extra is EmailCode ? null : '/sign-in',
        pageBuilder: (c, s) => fluidPage(c, s, VerifyEmailScreen(code: s.extra! as EmailCode)),
      ),
      GoRoute(
        path: '/forgot-password',
        pageBuilder: (c, s) =>
            fluidPage(c, s, ForgotPasswordScreen(email: s.extra is String ? s.extra! as String : '')),
      ),
      GoRoute(path: '/privacy', pageBuilder: (c, s) => fluidPage(c, s, const LegalScreen.privacy())),
      GoRoute(path: '/terms', pageBuilder: (c, s) => fluidPage(c, s, const LegalScreen.terms())),
      GoRoute(
        path: '/drives',
        pageBuilder: (c, s) => fluidPage(c, s, ExploreScreen(show: s.uri.queryParameters['show'])),
      ),
      GoRoute(
        path: '/drive/:id',
        pageBuilder: (c, s) => fluidPage(c, s, PublicDriveScreen(driveId: s.pathParameters['id']!)),
      ),
      GoRoute(path: '/change-password', pageBuilder: (c, s) => fluidPage(c, s, const ChangePasswordScreen())),
      GoRoute(path: '/onboarding', pageBuilder: (c, s) => fluidPage(c, s, const OnboardingScreen())),
      GoRoute(
        path: Role.admin.homePath,
        pageBuilder: (c, s) => fluidPage(c, s, AdminHomeScreen(storageResult: s.uri.queryParameters['storage'])),
      ),
      GoRoute(
        path: Role.seeker.homePath,
        pageBuilder: (c, s) => fluidPage(c, s, const SeekerShell()),
        routes: [
          GoRoute(path: 'profile', pageBuilder: (c, s) => fluidPage(c, s, const ProfileScreen())),
          GoRoute(path: 'cv', pageBuilder: (c, s) => fluidPage(c, s, const CvScreen())),
          GoRoute(
            path: 'drives/:id',
            pageBuilder: (c, s) => fluidPage(c, s, DriveDetailScreen(driveId: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: 'enrollments/:id/messages',
            pageBuilder: (c, s) =>
                fluidPage(c, s, ThreadScreen(enrollmentId: s.pathParameters['id']!, asRecruiter: false)),
          ),
        ],
      ),
      GoRoute(
        path: Role.recruiter.homePath,
        pageBuilder: (c, s) => fluidPage(c, s, const RecruiterHomeScreen()),
        routes: [
          GoRoute(path: 'drives/new', pageBuilder: (c, s) => fluidPage(c, s, const DriveFormScreen())),
          GoRoute(path: 'jobs/new', pageBuilder: (c, s) => fluidPage(c, s, const JobFormScreen())),
          GoRoute(
            path: 'drives/:id',
            pageBuilder: (c, s) => fluidPage(c, s, RecruiterDriveScreen(driveId: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: 'enrollments/:id/messages',
            pageBuilder: (c, s) =>
                fluidPage(c, s, ThreadScreen(enrollmentId: s.pathParameters['id']!, asRecruiter: true)),
          ),
          GoRoute(path: 'alerts', pageBuilder: (c, s) => fluidPage(c, s, const NotificationsScreen())),
          GoRoute(path: 'setup', pageBuilder: (c, s) => fluidPage(c, s, const CompanySetupScreen())),
          GoRoute(
            path: 'company',
            pageBuilder: (c, s) => fluidPage(c, s, CompanyScreen(driveResult: s.uri.queryParameters['drive'])),
          ),
          GoRoute(path: 'cv-bank', pageBuilder: (c, s) => fluidPage(c, s, const CvBankScreen())),
        ],
      ),
    ],
  );
});
