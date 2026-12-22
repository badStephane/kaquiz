import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../auth/data/token_store.dart';
import '../../invites/models/invite.dart';

/// A friend waved at the signed-in user ("Faire signe"): an item of
/// `GET /pings`.
class Ping {
  const Ping({required this.id, required this.sender, required this.createdAt});

  /// Throws [FormatException] when a field is missing or malformed.
  factory Ping.fromJson(Object? json) {
    if (json is! Map<String, dynamic> || json['id'] is! int) {
      throw const FormatException('a ping needs an integer id');
    }
    final createdAt = json['created_at'] is String ? DateTime.tryParse(json['created_at'] as String) : null;
    if (createdAt == null) throw const FormatException('a ping needs created_at');
    return Ping(id: json['id'] as int, sender: InviteUser.fromJson(json['sender']), createdAt: createdAt);
  }

  final int id;
  final InviteUser sender;

  /// The server's time: the next `since`, whatever the phone's clock says.
  final DateTime createdAt;
}

/// "Faire signe": `POST /pings/{friend_id}` and `GET /pings`.
///
/// Every call throws [ApiException] on failure; a missing session is a 401,
/// like an expired one.
class PingsRepository {
  PingsRepository({required this._api, required this._tokens});

  final ApiClient _api;
  final TokenStore _tokens;

  /// Waves at [friendId]. A 429 means the user did less than a minute ago.
  Future<void> send(int friendId) async {
    await _api.postJson('/pings/$friendId', const {}, accessToken: await _token());
  }

  /// Pings received after [since], newest first; the last 10 minutes when
  /// it is null.
  Future<List<Ping>> fetch({DateTime? since}) async {
    final query = since == null ? '' : '?${Uri(queryParameters: {'since': since.toUtc().toIso8601String()}).query}';
    final body = await _api.getJsonList('/pings$query', accessToken: await _token());
    try {
      return List.unmodifiable(body.map(Ping.fromJson));
    } on FormatException catch (e) {
      throw ApiException(statusCode: 200, message: 'unexpected pings: ${e.message}');
    }
  }

  Future<String> _token() => requireAccessToken(_tokens);
}
