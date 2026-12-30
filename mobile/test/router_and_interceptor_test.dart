import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/api/api_client.dart';
import 'package:jobdrive/core/auth/auth_controller.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/router/app_router.dart';

import 'support/fakes.dart';

/// Answers 401 unless the request carries the expected bearer token.
class TokenCheckingAdapter implements HttpClientAdapter {
  TokenCheckingAdapter(this.validToken);

  String validToken;
  final List<String?> seenAuth = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final auth = options.headers['Authorization'] as String?;
    seenAuth.add(auth);
    final ok = auth == 'Bearer $validToken';
    return ResponseBody.fromString(
      jsonEncode(ok ? {'ok': true} : {'code': 'UNAUTHORIZED'}),
      ok ? 200 : 401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('authRedirect', () {
    final seeker = SignedIn(sessionFor(Role.seeker));
    final admin = SignedIn(sessionFor(Role.admin));

    test('restoring always shows the splash', () {
      expect(authRedirect(const AuthRestoring(), '/seeker'), '/splash');
      expect(authRedirect(const AuthRestoring(), '/splash'), isNull);
    });

    test('signed-out visitors browse open drives and sign-in pages only', () {
      expect(authRedirect(const SignedOut(), '/admin'), '/home');
      expect(authRedirect(const SignedOut(), '/home'), isNull);
      expect(authRedirect(const SignedOut(), '/drives'), isNull);
      expect(authRedirect(const SignedOut(), '/drive/d1'), isNull);
      expect(authRedirect(const SignedOut(), '/sign-up'), isNull);
      expect(authRedirect(const SignedOut(), '/forgot-password'), isNull);
      expect(authRedirect(const SignedOut(), '/staff-sign-in'), '/home');
    });

    test('signed-in people browse drives in their own area', () {
      expect(authRedirect(seeker, '/drives'), '/seeker');
      expect(authRedirect(seeker, '/home'), '/seeker');
      expect(authRedirect(admin, '/drives'), '/admin');
    });

    test('each role is kept in its own area', () {
      expect(authRedirect(seeker, '/sign-in'), '/seeker');
      expect(authRedirect(seeker, '/admin'), '/seeker');
      expect(authRedirect(seeker, '/seeker'), isNull);
      expect(authRedirect(admin, '/recruiter'), '/admin');
    });
  });

  group('AuthInterceptor', () {
    late Dio dio;
    late TokenCheckingAdapter adapter;
    late String? current;
    late int refreshes;

    setUp(() {
      adapter = TokenCheckingAdapter('fresh');
      dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = adapter;
      current = 'stale';
      refreshes = 0;
      dio.interceptors.add(
        AuthInterceptor(
          retryClient: Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = adapter,
          accessToken: () => current,
          refresh: () async {
            refreshes++;
            current = 'fresh';
            return current;
          },
        ),
      );
    });

    test('a 401 triggers one refresh and the request is retried with the new token', () async {
      final res = await dio.get<Map<String, dynamic>>('/api/v1/me');
      expect(res.statusCode, 200);
      expect(refreshes, 1);
      expect(adapter.seenAuth, ['Bearer stale', 'Bearer fresh']);
    });

    test('parallel 401s share a single refresh', () async {
      await Future.wait([dio.get<void>('/a'), dio.get<void>('/b'), dio.get<void>('/c')]);
      expect(refreshes, 1);
    });

    test('if the retry is also 401 it gives up instead of looping', () async {
      adapter.validToken = 'never';
      await expectLater(dio.get<void>('/a'), throwsA(isA<DioException>()));
      expect(refreshes, 1);
      expect(adapter.seenAuth, hasLength(2));
    });
  });

  group('friendlyError', () {
    test('shows the server detail for 4xx', () {
      expect(friendlyError(apiError(400, 'OTP_INVALID', 'That code is wrong.')), 'That code is wrong.');
      expect(apiErrorCode(apiError(400, 'OTP_INVALID', 'x')), 'OTP_INVALID');
    });

    test('hides server internals for 5xx', () {
      expect(friendlyError(apiError(500, 'X', 'NullPointerException at ...')), contains('on our side'));
    });
  });
}
