/// App configuration loaded from compile-time --dart-define-from-file=.env
///
/// Run with:  flutter run --dart-define-from-file=.env
/// Build with: flutter build apk --dart-define-from-file=.env
class AppConfig {
  AppConfig._();

  /// Base URL for the REST API (includes /api suffix).
  static const String backendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: '',
  );

  static bool get hasBackend {
    final uri = Uri.tryParse(backendUrl);
    if (uri == null || !uri.hasAuthority) return false;
    return uri.scheme == 'https' ||
        const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host);
  }

  /// Base URL for WebSocket connections (no /api suffix).
  /// Automatically strips the /api suffix from backendUrl so that
  /// WsLocationService can append /ws correctly.
  static String get wsBaseUrl {
    final url = backendUrl;
    if (url.endsWith('/api')) {
      return url.substring(0, url.length - 4);
    }
    return url;
  }
}

