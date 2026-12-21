/// Global runtime configuration for HOT POTATO.
///
/// Pass `--dart-define=API_BASE_URL=https://your-server.example.com` at build
/// time to ship a pre-configured production server. Players can also update
/// the server URL inside Settings at runtime (e.g., for local Wi-Fi play).
class AppConfig {
  const AppConfig._();

  static const String appName = 'HOT POTATO';
  static const String appVersion = '1.0.0';

  /// Default points to the live online Render + PostgreSQL backend.
  /// Override with `--dart-define=API_BASE_URL=https://...` if self-hosting elsewhere.
  static const String defaultServerUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://hot-potato-server-g5c4.onrender.com',
  );

  static const int minDurationSec = 15;
  static const int maxDurationSec = 1800;
  static const List<int> durationPresets = [60, 120, 180, 300, 600, 0];
  static const int roomCodeLength = 6;

  static String normalizeServerUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultServerUrl;
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  static Uri wsUriFromHttp(String httpBase, String token) {
    final parsed = Uri.parse(normalizeServerUrl(httpBase));
    final wsScheme = parsed.scheme == 'https' ? 'wss' : 'ws';
    return parsed.replace(
      scheme: wsScheme,
      path: '/ws',
      queryParameters: {'token': token},
    );
  }
}
