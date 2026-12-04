import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import '../config/app_config.dart';

BaseOptions _options() => BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      headers: {'Accept': 'application/json'},
    );

/// Bare client for the sign-in endpoints, which must never trigger a token refresh.
final publicDioProvider = Provider<Dio>((ref) => Dio(_options()));

/// Client for everything else: adds the access token and refreshes it once on a 401.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(_options());
  dio.interceptors.add(AuthInterceptor(
    retryClient: Dio(_options())..httpClientAdapter = dio.httpClientAdapter,
    accessToken: () => ref.read(authControllerProvider.notifier).accessToken,
    refresh: () => ref.read(authControllerProvider.notifier).refreshAccessToken(),
  ));
  return dio;
});

class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({required this.retryClient, required this.accessToken, required this.refresh});

  /// Sends the one retry. Must not carry this interceptor: a queued interceptor that waits
  /// on a request passing back through itself deadlocks when that request fails too.
  final Dio retryClient;
  final String? Function() accessToken;

  /// Returns a new access token, or null if the session has ended (the user is signed out).
  final Future<String?> Function() refresh;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = accessToken();
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401) return handler.next(err);

    // Errors are handled one at a time. If an earlier 401 already refreshed the token, reuse
    // it instead of refreshing again.
    final sent = options.headers['Authorization'];
    final current = accessToken();
    final fresh = (current != null && sent != 'Bearer $current') ? current : await refresh();
    if (fresh == null) return handler.next(err);

    options.headers['Authorization'] = 'Bearer $fresh';
    try {
      handler.resolve(await retryClient.fetch(options));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}

/// The server's stable error code (e.g. OTP_INVALID), if the error came from the API.
String? apiErrorCode(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['code'] is String) return data['code'] as String;
  }
  return null;
}

/// Per-field messages from a VALIDATION_FAILED response (`errors: {field: message}`), else empty.
Map<String, String> apiFieldErrors(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['errors'] is Map) {
      return (data['errors'] as Map).map((k, v) => MapEntry(k.toString(), v.toString()));
    }
  }
  return const {};
}

/// Turns any error into a short message a candidate can act on.
String friendlyError(Object error) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return 'The network is slow. Check your connection and try again.';
      case DioExceptionType.connectionError:
        return "Can't reach the server. Check your connection and try again.";
      case DioExceptionType.badResponse:
        final code = error.response?.statusCode ?? 0;
        final data = error.response?.data;
        if (code < 500 && data is Map && data['detail'] is String) return data['detail'] as String;
        if (code >= 500) return 'Something went wrong on our side. Please try again.';
        return 'Request failed ($code).';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
  return 'Something went wrong. Please try again.';
}
