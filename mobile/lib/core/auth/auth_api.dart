import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'session.dart';

/// The /api/v1/auth endpoints (docs/api.md#accounts).
abstract class AuthApi {
  Future<SiteConfig> config();

  /// accountType: SEEKER or RECRUITER.
  Future<SignUpOutcome> signUp({
    required String accountType,
    required String name,
    required String email,
    required String password,
  });
  Future<Session> verifyEmail(String challengeId, String code);
  Future<EmailCode> resendVerification(String email);
  Future<Session> login(String email, String password);
  Future<EmailCode> forgotPassword(String email);
  Future<Session> resetPassword(String challengeId, String code, String newPassword);

  /// A new person gets a 409 ACCOUNT_TYPE_REQUIRED (with their name and email) until accountType is given.
  Future<Session> google(String idToken, {String? accountType});
  Future<Session> refresh(String refreshToken);
  Future<void> logout(String refreshToken);

  /// Returns a fresh session; all other sessions are signed out.
  Future<Session> changePassword(String accessToken, String currentPassword, String newPassword);
}

class DioAuthApi implements AuthApi {
  DioAuthApi(this._dio);

  final Dio _dio;

  @override
  Future<SiteConfig> config() async {
    final res = await _dio.get<Map<String, dynamic>>('/api/v1/public/config');
    return SiteConfig.fromJson(res.data!);
  }

  @override
  Future<SignUpOutcome> signUp({
    required String accountType,
    required String name,
    required String email,
    required String password,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/signup',
      data: {'accountType': accountType, 'name': name.trim(), 'email': email.trim(), 'password': password},
    );
    final d = res.data!;
    if (d['verificationRequired'] == true) {
      return ConfirmEmail(EmailCode(challengeId: d['challengeId'] as String, email: d['email'] as String));
    }
    return SignedUp(Session.fromJson(d));
  }

  @override
  Future<Session> verifyEmail(String challengeId, String code) =>
      _session('/api/v1/auth/email/verify', {'challengeId': challengeId, 'code': code.trim()});

  @override
  Future<EmailCode> resendVerification(String email) => _code('/api/v1/auth/email/resend', email);

  @override
  Future<Session> login(String email, String password) =>
      _session('/api/v1/auth/login', {'email': email.trim(), 'password': password});

  @override
  Future<EmailCode> forgotPassword(String email) => _code('/api/v1/auth/password/forgot', email);

  @override
  Future<Session> resetPassword(String challengeId, String code, String newPassword) => _session(
    '/api/v1/auth/password/reset',
    {'challengeId': challengeId, 'code': code.trim(), 'newPassword': newPassword},
  );

  @override
  Future<Session> google(String idToken, {String? accountType}) =>
      _session('/api/v1/auth/google', {'idToken': idToken, 'accountType': ?accountType});

  @override
  Future<Session> refresh(String refreshToken) => _session('/api/v1/auth/refresh', {'refreshToken': refreshToken});

  @override
  Future<void> logout(String refreshToken) async {
    await _dio.post<void>('/api/v1/auth/logout', data: {'refreshToken': refreshToken});
  }

  @override
  Future<Session> changePassword(String accessToken, String currentPassword, String newPassword) => _session(
    '/api/v1/me/password',
    {'currentPassword': currentPassword, 'newPassword': newPassword},
    accessToken: accessToken,
  );

  Future<EmailCode> _code(String path, String email) async {
    final res = await _dio.post<Map<String, dynamic>>(path, data: {'email': email.trim()});
    return EmailCode(challengeId: res.data!['challengeId'] as String, email: email.trim());
  }

  Future<Session> _session(String path, Map<String, dynamic> body, {String? accessToken}) async {
    final res = await _dio.post<Map<String, dynamic>>(
      path,
      data: body,
      options: accessToken == null ? null : Options(headers: {'Authorization': 'Bearer $accessToken'}),
    );
    return Session.fromJson(res.data!);
  }
}

final authApiProvider = Provider<AuthApi>((ref) => DioAuthApi(ref.watch(publicDioProvider)));

/// Loaded once per app start; sign-in falls back to email only if it can't be read.
final siteConfigProvider = FutureProvider<SiteConfig>((ref) async {
  try {
    return await ref.watch(authApiProvider).config();
  } on DioException {
    return const SiteConfig();
  }
});
