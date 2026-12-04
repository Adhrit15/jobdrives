import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/app.dart';
import 'package:jobdrive/core/auth/auth_api.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/features/admin/admin_api.dart';
import 'package:material_ui/material_ui.dart';

/// Builds the error the real API returns (RFC 7807 with a `code`).
DioException apiError(int status, String code, String detail) {
  final req = RequestOptions(path: '/');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: req, statusCode: status, data: {'code': code, 'detail': detail}),
  );
}

Session sessionFor(Role role,
        {String? phone, String? email, String refresh = 'refresh-1', bool mustChangePassword = false}) =>
    Session(
      accessToken: 'access-${role.name}',
      refreshToken: refresh,
      user: AppUser(
        id: 'u-${role.name}',
        role: role,
        phone: phone,
        email: email,
        mustChangePassword: mustChangePassword,
        displayName: role == Role.recruiter ? 'Priya Sharma' : null,
        companyName: role == Role.recruiter ? 'Wipro' : null,
      ),
    );

/// In-memory stand-in for the backend's /api/v1/auth endpoints.
class FakeAuthApi implements AuthApi {
  static const validCode = '123456';
  static const staffEmail = 'recruiter@wipro.test';
  static const staffPassword = 'correct-horse-battery';

  final List<String> otpRequests = [];
  final List<String> loggedOut = [];
  int refreshCalls = 0;
  Role staffRole = Role.recruiter;

  /// Staff login returns a session that must change its temporary password.
  bool staffMustChangePassword = false;
  final List<String> passwordChanges = [];

  /// Refresh token -> session it renews to. Unknown tokens get a 401.
  final Map<String, Session> refreshable = {};

  @override
  Future<OtpChallenge> requestOtp(String destination) async {
    otpRequests.add(destination);
    return OtpChallenge(
      challengeId: 'c-${otpRequests.length}',
      channel: destination.contains('@') ? 'EMAIL' : 'SMS',
      expiresInSeconds: 300,
      destination: destination.trim(),
    );
  }

  @override
  Future<Session> verifyOtp(String challengeId, String code) async {
    if (code != validCode) {
      throw apiError(400, 'OTP_INVALID', 'That code is wrong or has expired. Check it, or ask for a new code.');
    }
    return sessionFor(Role.seeker, phone: '+919876543210', refresh: 'seeker-refresh');
  }

  @override
  Future<Session> staffLogin(String email, String password) async {
    if (email != staffEmail || password != staffPassword) {
      throw apiError(401, 'LOGIN_FAILED', 'Wrong email or password.');
    }
    return sessionFor(staffRole, email: email, refresh: 'staff-refresh', mustChangePassword: staffMustChangePassword);
  }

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
    if (currentPassword != staffPassword) {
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
  Size size = const Size(360, 640),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        authApiProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(store),
        if (adminApi != null) adminApiProvider.overrideWithValue(adminApi),
      ],
      child: const JobDriveApp(),
    ),
  );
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
  Future<List<Recruiter>> recruiters({String? companyId}) async =>
      recruiterList.where((r) => companyId == null || r.companyId == companyId).toList();

  @override
  Future<IssuedPassword> createRecruiter(
      {required String companyId, required String displayName, required String email}) async {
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
