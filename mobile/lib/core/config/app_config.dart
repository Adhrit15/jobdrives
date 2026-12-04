/// Build-time configuration, injected with --dart-define.
///
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
///
/// 10.0.2.2 is the host machine as seen from the Android emulator.
/// API_BASE_URL=same-origin is for the web app hosted by the backend itself (the public demo):
/// it calls the server the page was loaded from.
class AppConfig {
  const AppConfig._();

  static const _apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:8080');

  static String get apiBaseUrl => _apiBaseUrl == 'same-origin' ? Uri.base.origin : _apiBaseUrl;

  /// Public demo build (D-68): shows the demo accounts on the sign-in screens.
  static const demo = bool.fromEnvironment('DEMO');

  /// Generous timeouts: candidates are often on slow mobile networks.
  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 30);
}
