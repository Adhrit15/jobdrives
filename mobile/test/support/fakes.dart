import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/app.dart';
import 'package:jobdrive/core/auth/auth_api.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/core/router/app_router.dart';
import 'package:jobdrive/features/admin/admin_api.dart';
import 'package:jobdrive/features/cv/cv_api.dart';
import 'package:jobdrive/features/drives/drive_api.dart';
import 'package:jobdrive/features/drives/drive_models.dart';
import 'package:jobdrive/features/drives/live_roster.dart';
import 'package:jobdrive/features/profile/profile_api.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_drives.dart';

export 'fake_company.dart';
export 'fake_drives.dart';

/// Builds the error the real API returns (RFC 7807 with a `code`).
DioException apiError(int status, String code, String detail) {
  final req = RequestOptions(path: '/');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: req, statusCode: status, data: {'code': code, 'detail': detail}),
  );
}

/// A 400 VALIDATION_FAILED with per-field messages, as the API sends it.
DioException apiFieldError(Map<String, String> errors) {
  final req = RequestOptions(path: '/');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: req,
      statusCode: 400,
      data: {'code': 'VALIDATION_FAILED', 'detail': 'Please check the highlighted fields.', 'errors': errors},
    ),
  );
}

/// A recruiter approved by their company: may run drives.
const activeMembership = Membership(
  status: 'ACTIVE',
  companyId: 'c1',
  companyName: 'Wipro',
  companyApproval: 'APPROVED',
  companyActive: true,
  companyAdmin: true,
);

Session sessionFor(
  Role role, {
  String? phone,
  String? email,
  String refresh = 'refresh-1',
  bool mustChangePassword = false,
  bool profileComplete = true,
  Membership? membership,
  bool hasPassword = true,
}) => Session(
  accessToken: 'access-${role.name}',
  refreshToken: refresh,
  user: AppUser(
    id: 'u-${role.name}',
    role: role,
    phone: phone,
    email: email,
    mustChangePassword: mustChangePassword,
    displayName: role == Role.recruiter ? 'Priya Sharma' : (profileComplete ? 'Ravi Kumar' : null),
    companyName: role == Role.recruiter ? 'Wipro' : null,
    profileComplete: role != Role.seeker || profileComplete,
    membership: membership ?? (role == Role.recruiter ? activeMembership : null),
    hasPassword: hasPassword,
  ),
);

/// In-memory stand-in for the backend's /api/v1/auth endpoints.
class FakeAuthApi implements AuthApi {
  static const validCode = '123456';
  static const seekerEmail = 'ravi@college.test';
  static const staffEmail = 'recruiter@wipro.test';
  static const password = 'correct-horse-battery';
  static const staffPassword = password;

  final List<String> signUps = [];
  final List<String> loggedOut = [];
  final List<String> resetRequests = [];
  int refreshCalls = 0;
  Role staffRole = Role.recruiter;

  /// When true, sign-up asks for an emailed code first (SMTP configured).
  bool emailCodes = false;

  /// What GET /public/config says; a client id turns on the Google button (web only).
  SiteConfig siteConfig = const SiteConfig();

  /// A seeker signing in for the first time has no profile yet.
  bool seekerProfileComplete = true;

  /// The recruiter's company state after signing in.
  Membership? recruiterMembership;

  /// Staff login returns a session that must change its temporary password.
  bool staffMustChangePassword = false;
  final List<String> passwordChanges = [];

  /// Refresh token -> session it renews to. Unknown tokens get a 401.
  final Map<String, Session> refreshable = {};

  Session _seeker() =>
      sessionFor(Role.seeker, email: seekerEmail, refresh: 'seeker-refresh', profileComplete: seekerProfileComplete);

  Session _staff() => sessionFor(
    staffRole,
    email: staffEmail,
    refresh: 'staff-refresh',
    mustChangePassword: staffMustChangePassword,
    membership: recruiterMembership,
  );

  @override
  Future<SiteConfig> config() async => siteConfig;

  @override
  Future<SignUpOutcome> signUp({
    required String accountType,
    required String name,
    required String email,
    required String password,
  }) async {
    signUps.add('$accountType:$email');
    if (emailCodes) return ConfirmEmail(EmailCode(challengeId: 'verify-1', email: email));
    if (accountType == 'RECRUITER') {
      staffRole = Role.recruiter;
      recruiterMembership ??= Membership.none;
      return SignedUp(_staff());
    }
    seekerProfileComplete = false;
    return SignedUp(_seeker());
  }

  @override
  Future<Session> verifyEmail(String challengeId, String code) async {
    if (code != validCode) {
      throw apiError(400, 'OTP_INVALID', 'That code is wrong or has expired. Check it, or ask for a new code.');
    }
    seekerProfileComplete = false;
    return _seeker();
  }

  @override
  Future<EmailCode> resendVerification(String email) async => EmailCode(challengeId: 'verify-2', email: email);

  @override
  Future<Session> login(String email, String password) async {
    if (password != FakeAuthApi.password) throw apiError(401, 'LOGIN_FAILED', 'Wrong email or password.');
    if (email == seekerEmail) return _seeker();
    if (email == staffEmail) return _staff();
    throw apiError(401, 'LOGIN_FAILED', 'Wrong email or password.');
  }

  @override
  Future<EmailCode> forgotPassword(String email) async {
    resetRequests.add(email);
    return EmailCode(challengeId: 'reset-1', email: email);
  }

  @override
  Future<Session> resetPassword(String challengeId, String code, String newPassword) async {
    if (code != validCode) throw apiError(400, 'OTP_INVALID', 'That code is wrong or has expired.');
    passwordChanges.add(newPassword);
    return _seeker();
  }

  @override
  Future<Session> google(String idToken, {String? accountType}) async => _seeker();

  @override
  Future<Session> refresh(String refreshToken) async {
    refreshCalls++;
    final s = refreshable[refreshToken];
    if (s == null) throw apiError(401, 'REFRESH_INVALID', 'Your session has ended. Please sign in again.');
    return s;
  }

  @override
  Future<void> logout(String refreshToken) async => loggedOut.add(refreshToken);

  @override
  Future<Session> changePassword(String accessToken, String currentPassword, String newPassword) async {
    if (currentPassword != password) {
      throw apiError(400, 'CURRENT_PASSWORD_WRONG', 'Your current password is wrong.');
    }
    passwordChanges.add(newPassword);
    return sessionFor(staffRole, email: staffEmail, refresh: 'after-change');
  }
}

/// Pumps the whole app on a 360dp-wide phone, optionally at a larger text size.
Future<void> pumpApp(
  WidgetTester tester, {
  required FakeAuthApi api,
  required MemoryTokenStore store,
  double textScale = 1.0,
  AdminApi? adminApi,
  ProfileApi? profileApi,
  CvApi? cvApi,
  SeekerDriveApi? seekerDriveApi,
  RecruiterApi? recruiterApi,
  NotificationApi? notificationApi,
  LiveConnector? live,
  List<Override> overrides = const [],
  Size size = const Size(360, 640),
  List<Drive> publicDrives = const [],
  bool startAtSignIn = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  // Reduced motion: everything appears in its final place, and the background stands still.
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        authApiProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(store),
        if (adminApi != null) adminApiProvider.overrideWithValue(adminApi),
        profileApiProvider.overrideWithValue(profileApi ?? FakeProfileApi(stored: FakeProfileApi.ravi)),
        cvApiProvider.overrideWithValue(cvApi ?? FakeCvApi()),
        seekerDriveApiProvider.overrideWithValue(seekerDriveApi ?? FakeSeekerDriveApi()),
        recruiterApiProvider.overrideWithValue(recruiterApi ?? FakeRecruiterApi()),
        notificationApiProvider.overrideWithValue(notificationApi ?? FakeNotificationApi()),
        liveConnectorProvider.overrideWithValue(live ?? (_) => FakeLive()),
        publicDrivesProvider.overrideWith((ref, query) async => publicDrives),
        ...overrides,
      ],
      child: const JobDriveApp(),
    ),
  );
  await tester.pumpAndSettle();
  // Visitors land on the front page; most tests start from the sign-in page instead.
  final router = ProviderScope.containerOf(tester.element(find.byType(JobDriveApp))).read(routerProvider);
  if (startAtSignIn && router.state.matchedLocation == '/home') {
    router.go('/sign-in');
    await tester.pumpAndSettle();
  }
}

/// After signing out, people land on the front page; this opens the sign-in page from there.
Future<void> openSignIn(WidgetTester tester) async {
  ProviderScope.containerOf(tester.element(find.byType(JobDriveApp))).read(routerProvider).go('/sign-in');
  await tester.pumpAndSettle();
}

/// In-memory stand-in for /api/v1/admin.
class FakeAdminApi implements AdminApi {
  final List<Company> companyList = [
    const Company(id: 'c1', name: 'Wipro', slug: 'wipro', active: true, recruiterCount: 1),
  ];
  final List<Recruiter> recruiterList = [
    const Recruiter(
      id: 'r1',
      email: 'priya@wipro.test',
      displayName: 'Priya Sharma',
      companyId: 'c1',
      companyName: 'Wipro',
      active: true,
      mustChangePassword: false,
    ),
  ];
  final List<AuditEntry> auditEntries = [
    for (var i = 60; i >= 1; i--)
      AuditEntry(
        id: i,
        at: DateTime.utc(2026, 12, 4, 10, i % 60),
        action: i.isEven ? 'COMPANY_CREATED' : 'RECRUITER_CREATED',
        entityType: i.isEven ? 'COMPANY' : 'USER',
        entityId: 'e$i',
        actorRole: 'ADMIN',
        after: {'name': 'Entry $i'},
      ),
  ];
  int _seq = 100;
  CvStorageStatus storage = const CvStorageStatus(
    available: true,
    connected: false,
    waiting: 3,
    databaseBytes: 12582912,
  );

  @override
  Future<CvStorageStatus> cvStorage() async => storage;

  @override
  Future<String> cvStorageConnectUrl() async => 'https://accounts.test/consent';

  @override
  Future<List<Company>> companies() async => List.of(companyList);

  @override
  Future<Company> createCompany(String name) async {
    if (companyList.any((c) => c.name.toLowerCase() == name.toLowerCase())) {
      throw apiError(409, 'COMPANY_EXISTS', 'A company named "$name" (or very similar) already exists.');
    }
    final c = Company(id: 'c${_seq++}', name: name, slug: name.toLowerCase(), active: true, recruiterCount: 0);
    companyList.add(c);
    return c;
  }

  @override
  Future<Company> setCompanyActive(String id, bool active) async {
    final i = companyList.indexWhere((c) => c.id == id);
    final c = companyList[i];
    companyList[i] = Company(id: c.id, name: c.name, slug: c.slug, active: active, recruiterCount: c.recruiterCount);
    return companyList[i];
  }

  @override
  Future<List<Company>> decideCompany(String id, {required bool approve}) async {
    final i = companyList.indexWhere((c) => c.id == id);
    final c = companyList[i];
    companyList[i] = Company(
      id: c.id,
      name: c.name,
      slug: c.slug,
      active: c.active,
      recruiterCount: c.recruiterCount,
      approval: approve ? 'APPROVED' : 'REJECTED',
      website: c.website,
    );
    return List.of(companyList);
  }

  @override
  Future<List<Recruiter>> recruiters({String? companyId}) async =>
      recruiterList.where((r) => companyId == null || r.companyId == companyId).toList();

  @override
  Future<IssuedPassword> createRecruiter({
    required String companyId,
    required String displayName,
    required String email,
  }) async {
    final company = companyList.firstWhere((c) => c.id == companyId);
    final r = Recruiter(
      id: 'r${_seq++}',
      email: email,
      displayName: displayName,
      companyId: companyId,
      companyName: company.name,
      active: true,
      mustChangePassword: true,
    );
    recruiterList.add(r);
    return IssuedPassword(r, 'Abcd-Efgh-Jkmn-Pqrs');
  }

  @override
  Future<Recruiter> setRecruiterActive(String id, bool active) async {
    final i = recruiterList.indexWhere((r) => r.id == id);
    final r = recruiterList[i];
    recruiterList[i] = Recruiter(
      id: r.id,
      email: r.email,
      displayName: r.displayName,
      companyId: r.companyId,
      companyName: r.companyName,
      active: active,
      mustChangePassword: r.mustChangePassword,
    );
    return recruiterList[i];
  }

  @override
  Future<IssuedPassword> resetPassword(String id) async =>
      IssuedPassword(recruiterList.firstWhere((r) => r.id == id), 'Wxyz-Tuvw-Rstu-Mnpq');

  @override
  Future<AuditPage> audit({int? before, int limit = 50}) async {
    final rest = auditEntries.where((e) => before == null || e.id < before).toList();
    final page = rest.take(limit).toList();
    return AuditPage(page, rest.length > limit ? page.last.id : null);
  }
}

/// In-memory stand-in for /api/v1/seeker and /api/v1/reference.
class FakeProfileApi implements ProfileApi {
  FakeProfileApi({this.stored});

  static const sampleOptions = ProfileOptions(
    degrees: [
      CodeOption('BTECH', 'B.Tech', 'UG'),
      CodeOption('BCOM', 'B.Com', 'UG'),
      CodeOption('OTHER', 'Other', 'OTHER'),
    ],
    branches: [
      CodeOption('CSE', 'Computer Science and Engineering'),
      CodeOption('COMMERCE', 'Commerce'),
      CodeOption('OTHER', 'Other'),
    ],
    cities: [
      CodeOption('BENGALURU', 'Bengaluru', 'Karnataka'),
      CodeOption('CHENNAI', 'Chennai', 'Tamil Nadu'),
      CodeOption('HYDERABAD', 'Hyderabad', 'Telangana'),
      CodeOption('KOCHI', 'Kochi', 'Kerala'),
      CodeOption('MUMBAI', 'Mumbai', 'Maharashtra'),
      CodeOption('PUNE', 'Pune', 'Maharashtra'),
      CodeOption('NOIDA', 'Noida', 'Uttar Pradesh'),
      CodeOption('DELHI', 'Delhi', 'Delhi'),
      CodeOption('KOLKATA', 'Kolkata', 'West Bengal'),
      CodeOption('OTHER', 'Other'),
    ],
    minBatchYear: 1996,
    maxBatchYear: 2030,
  );

  static const ravi = SeekerProfile(
    fullName: 'Ravi Kumar',
    degreeCode: 'BTECH',
    degreeName: 'B.Tech',
    branchCode: 'CSE',
    branchName: 'Computer Science and Engineering',
    batchYear: 2025,
    aggregatePct: 72.5,
    cityCode: 'BENGALURU',
    cityName: 'Bengaluru',
  );

  SeekerProfile? stored;
  final List<SeekerProfile> saved = [];
  bool deleted = false;

  /// Set to make the next save or delete fail with this error.
  Object? nextError;

  Object? _takeError() {
    final e = nextError;
    nextError = null;
    return e;
  }

  @override
  Future<ProfileOptions> options() async => sampleOptions;

  @override
  Future<SeekerProfile?> profile() async => stored;

  @override
  Future<SeekerProfile> save(SeekerProfile p) async {
    final e = _takeError();
    if (e != null) throw e;
    saved.add(p);
    String name(List<CodeOption> list, String code) => list.firstWhere((o) => o.code == code).name;
    const o = sampleOptions;
    stored = SeekerProfile(
      fullName: p.fullName,
      degreeCode: p.degreeCode,
      degreeName: name(o.degrees, p.degreeCode),
      degreeOther: p.degreeOther,
      branchCode: p.branchCode,
      branchName: name(o.branches, p.branchCode),
      branchOther: p.branchOther,
      batchYear: p.batchYear,
      aggregatePct: p.aggregatePct,
      cityCode: p.cityCode,
      cityName: name(o.cities, p.cityCode),
      cityOther: p.cityOther,
      experienceMonths: p.experienceMonths,
      experienceSummary: p.experienceSummary,
    );
    return stored!;
  }

  @override
  Future<void> deleteAccount() async {
    final e = _takeError();
    if (e != null) throw e;
    deleted = true;
  }
}

/// In-memory stand-in for the CV and skills endpoints.
class FakeCvApi implements CvApi {
  static const taxonomyList = [
    SkillTag('JAVA', 'Java', 'Programming'),
    SkillTag('PYTHON', 'Python', 'Programming'),
    SkillTag('SQL', 'SQL', 'Data'),
    SkillTag('DOCKER', 'Docker', 'Cloud'),
  ];

  CvInfo? stored;
  List<SkillTag> tags = [];
  final List<PickedFile> uploads = [];
  Object? nextError;

  void _maybeFail() {
    final e = nextError;
    nextError = null;
    if (e != null) throw e;
  }

  @override
  Future<CvInfo?> cv() async => stored;

  @override
  Future<CvInfo> upload(PickedFile file, {required bool consent}) async {
    _maybeFail();
    uploads.add(file);
    tags = const [SkillTag('JAVA', 'Java', 'Programming', 'AUTO'), SkillTag('SQL', 'SQL', 'Data', 'AUTO')];
    return stored = CvInfo(
      fileName: file.name,
      sizeBytes: file.bytes.length,
      uploadedAt: DateTime(2026, 12, 1),
      textExtracted: true,
      tags: tags,
    );
  }

  @override
  Future<Uri> viewUrl() async => Uri.parse('https://storage.test/cv');

  @override
  Future<void> delete() async => stored = null;

  @override
  Future<List<SkillTag>> skills() async => tags;

  @override
  Future<List<SkillTag>> setSkills(List<String> codes) async {
    _maybeFail();
    return tags = taxonomyList.where((t) => codes.contains(t.code)).toList();
  }

  @override
  Future<List<SkillTag>> taxonomy() async => taxonomyList;
}
