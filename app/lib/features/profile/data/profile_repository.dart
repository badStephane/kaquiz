import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../auth/data/token_store.dart';
import '../models/me.dart';

/// The signed-in user's profile: `GET /users/me` and `PUT /users`.
///
/// Every call throws [ApiException] on failure; a missing session is a 401,
/// like an expired one.
class ProfileRepository {
  ProfileRepository({required this._api, required this._tokens});

  final ApiClient _api;
  final TokenStore _tokens;

  Future<Me> fetchMe() async {
    final body = await _api.getJson('/users/me', accessToken: await _token());
    return _parse(body);
  }

  /// Saves [name], trimmed, and returns the updated profile.
  Future<Me> updateName(String name) async {
    final body = await _api.putJson('/users', {'name': name.trim()}, accessToken: await _token());
    return _parse(body);
  }

  /// Saves the settings given, leaves the others unchanged, and returns the
  /// updated profile.
  Future<Me> updateSettings({bool? proximityAlerts, bool? shareDay}) async {
    final body = await _api.putJson(
      '/users',
      {'proximity_alerts': ?proximityAlerts, 'share_day': ?shareDay},
      accessToken: await _token(),
    );
    return _parse(body);
  }

  Future<String> _token() => requireAccessToken(_tokens);

  static Me _parse(Map<String, dynamic> body) {
    try {
      return Me.fromJson(body);
    } on FormatException catch (e) {
      throw ApiException(statusCode: 200, message: 'unexpected profile: ${e.message}');
    }
  }
}
