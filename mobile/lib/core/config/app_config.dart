/// Build-time configuration, injected with --dart-define.
///
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
///
/// 10.0.2.2 is the host machine as seen from the Android emulator.
/// API_BASE_URL=same-origin is for the web app hosted by the backend itself (the public site):
/// it calls the server the page was loaded from.
class AppConfig {
  const AppConfig._();

  static const _apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:8080');

  static String get apiBaseUrl => _apiBaseUrl == 'same-origin' ? Uri.base.origin : _apiBaseUrl;

  /// Where share links and QR codes point: the site's own address on the web, or
  /// PUBLIC_URL for app builds (e.g. https://jobdrives-sqj9.onrender.com).
  static const _publicUrl = String.fromEnvironment('PUBLIC_URL');

  static String get publicUrl {
    if (_publicUrl.isNotEmpty) return _publicUrl.replaceAll(RegExp(r'/+$'), '');
    if (Uri.base.scheme.startsWith('http')) return Uri.base.origin;
    return _apiBaseUrl == 'same-origin' ? '' : _apiBaseUrl;
  }

  /// Generous timeouts: candidates are often on slow mobile networks.
  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 30);
}
