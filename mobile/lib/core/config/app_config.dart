/// Build-time configuration, injected with --dart-define.
///
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
///
/// 10.0.2.2 is the host machine as seen from the Android emulator.
class AppConfig {
  const AppConfig._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8080',
  );

  /// Generous timeouts: candidates are often on slow mobile networks.
  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 30);
}
