import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'session.dart';

/// The /api/v1/auth endpoints (docs/api.md#auth).
abstract class AuthApi {
  Future<OtpChallenge> requestOtp(String destination);
  Future<Session> verifyOtp(String challengeId, String code);
  Future<Session> staffLogin(String email, String password);
  Future<Session> refresh(String refreshToken);
  Future<void> logout(String refreshToken);

  /// Staff only. Returns a fresh session; all other sessions are signed out.
  Future<Session> changePassword(String accessToken, String currentPassword, String newPassword);
}

class DioAuthApi implements AuthApi {
  DioAuthApi(this._dio);

  final Dio _dio;

  @override
  Future<OtpChallenge> requestOtp(String destination) async {
    final res = await _dio.post<Map<String, dynamic>>('/api/v1/auth/otp/request', data: {'destination': destination});
    final d = res.data!;
    return OtpChallenge(
      challengeId: d['challengeId'] as String,
      channel: d['channel'] as String,
      expiresInSeconds: (d['expiresInSeconds'] as num).toInt(),
      destination: destination.trim(),
    );
  }

  @override
  Future<Session> verifyOtp(String challengeId, String code) => _session(
        '/api/v1/auth/otp/verify',
        {'challengeId': challengeId, 'code': code},
      );

  @override
  Future<Session> staffLogin(String email, String password) => _session(
        '/api/v1/auth/login',
        {'email': email, 'password': password},
      );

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
