import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../auth/data/token_store.dart';
import '../models/invite.dart';

/// Friend search and requests: `GET /users?email=` and `/invites/{user_id}`.
///
/// Every call throws [ApiException] on failure; a missing session is a 401,
/// like an expired one.
class InvitesRepository {
  InvitesRepository({required this._api, required this._tokens});

  final ApiClient _api;
  final TokenStore _tokens;

  /// The signed-in user's id, which `GET /invites/{user_id}` needs, kept for
  /// the token it was read with: another account gets its own.
  ({String token, int id})? _me;

  /// Finds the user with exactly this email (case ignored).
  Future<FoundUser> findByEmail(String email) async {
    final query = Uri(queryParameters: {'email': email.trim()}).query;
    final body = await _api.getJson('/users?$query', accessToken: await _token());
    return _parse(() => FoundUser.fromJson(body), 'user');
  }

  /// The pending requests, received and sent.
  Future<Invites> fetchInvites() async {
    final token = await _token();
    final body = await _api.getJson('/invites/${await _myId(token)}', accessToken: token);
    return _parse(() => Invites.fromJson(body), 'invites');
  }

  Future<void> send(int userId) => _post('/invites/$userId');

  /// Accepts the request [senderId] sent.
  Future<void> accept(int senderId) => _post('/invites/$senderId/accept');

  /// Declines the request [senderId] sent.
  Future<void> decline(int senderId) => _post('/invites/$senderId/decline');

  Future<void> _post(String path) async {
    await _api.postJson(path, const {}, accessToken: await _token());
  }

  Future<int> _myId(String token) async {
    final known = _me;
    if (known != null && known.token == token) return known.id;
    final body = await _api.getJson('/users/me', accessToken: token);
    final id = body['id'];
    if (id is! int) throw const ApiException(statusCode: 200, message: 'unexpected profile: no id');
    _me = (token: token, id: id);
    return id;
  }

  Future<String> _token() => requireAccessToken(_tokens);

  static T _parse<T>(T Function() parse, String what) {
    try {
      return parse();
    } on FormatException catch (e) {
      throw ApiException(statusCode: 200, message: 'unexpected $what: ${e.message}');
    }
  }
}
