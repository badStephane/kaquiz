import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../auth/data/token_store.dart';
import '../models/friend.dart';

/// The friend list: `GET /friends` and `DELETE /friends/{id}`.
///
/// Every call throws [ApiException] on failure; a missing session is a 401,
/// like an expired one.
class FriendsRepository {
  FriendsRepository({required this._api, required this._tokens});

  final ApiClient _api;
  final TokenStore _tokens;

  /// Every friend, with their last known position.
  Future<List<Friend>> fetchFriends() async {
    final body = await _api.getJsonList('/friends', accessToken: await _token());
    try {
      return List.unmodifiable(body.map(Friend.fromJson));
    } on FormatException catch (e) {
      throw ApiException(statusCode: 200, message: 'unexpected friends: ${e.message}');
    }
  }

  /// Ends the friendship, for both users.
  Future<void> remove(int friendId) async {
    await _api.deleteJson('/friends/$friendId', accessToken: await _token());
  }

  Future<String> _token() => requireAccessToken(_tokens);
}
