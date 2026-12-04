import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/app.dart';
import 'package:jobdrive/core/auth/auth_api.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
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

Session sessionFor(Role role, {String? phone, String? email, String refresh = 'refresh-1'}) => Session(
      accessToken: 'access-${role.name}',
      refreshToken: refresh,
      user: AppUser(id: 'u-${role.name}', role: role, phone: phone, email: email),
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
    return sessionFor(staffRole, email: email, refresh: 'staff-refresh');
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
}

/// Pumps the whole app on a 360dp-wide phone, optionally at a larger text size.
Future<void> pumpApp(
  WidgetTester tester, {
  required FakeAuthApi api,
  required MemoryTokenStore store,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(360, 640);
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
      ],
      child: const JobDriveApp(),
    ),
  );
  await tester.pumpAndSettle();
}
