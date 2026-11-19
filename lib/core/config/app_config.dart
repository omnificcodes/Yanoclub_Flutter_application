/// Build-time configuration.
///
/// Pass values with `--dart-define`, e.g.
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8010
///   flutter build apk --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=ENV=production
///
/// Nothing secret lives here: the app only ever holds the signed-in user's
/// own Sanctum token, stored in the platform keystore (see TokenStorage).
class AppConfig {
  AppConfig._();

  static const String env = String.fromEnvironment('ENV', defaultValue: 'development');

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://yanoclub.com',
  );

  static const String webBaseUrl = String.fromEnvironment('WEB_BASE_URL', defaultValue: apiBaseUrl);

  static bool get isProduction => env == 'production';

  static String get apiRoot => '${apiBaseUrl.replaceAll(RegExp(r'/+$'), '')}/api';

  /// Sent as `X-YanoClub-Client: app/<version>`; the server's activity log attributes actions to the app with it.
  static const String clientVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 25);

  /// Public pages on the web app that the mobile app links to.
  static String termsUrl = '$webBaseUrl/terms-and-conditions';
  static String privacyUrl = '$webBaseUrl/privacy-policy';
  static String supportUrl = '$webBaseUrl/support';
}
