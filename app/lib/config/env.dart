import 'dart:io' show Platform;

/// Build-time configuration.
abstract final class Env {
  /// The Google "Web" OAuth client: the audience of the ID token the server
  /// checks (`GOOGLE_CLIENT_IDS` on the server side).
  static const googleServerClientId =
      '1017575695908-se5luafgmtrvgfroco51q1i9trg0p1lt.apps.googleusercontent.com';

  static const _apiBaseUrlOverride = String.fromEnvironment('API_BASE_URL');

  /// The server, without `/api`. Set it with
  /// `--dart-define=API_BASE_URL=http://192.168.1.10:8080` on a real device.
  /// By default the Android emulator reaches the host at 10.0.2.2 and the iOS
  /// simulator at localhost.
  static Uri get apiBaseUrl {
    if (_apiBaseUrlOverride.isNotEmpty) return Uri.parse(_apiBaseUrlOverride);
    return Uri.parse(Platform.isAndroid ? 'http://10.0.2.2:8080' : 'http://localhost:8080');
  }

  /// CARTO basemaps key, read from the git-ignored `config/secrets.json`
  /// with `--dart-define-from-file=config/secrets.json`. Empty: the map
  /// falls back to OpenStreetMap's tiles.
  static const cartoApiKey = String.fromEnvironment('CARTO_API_KEY');
}
