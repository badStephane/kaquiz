import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/features/friends/data/friends_repository.dart';
import 'package:kaquiz/features/invites/data/invites_repository.dart';
import 'package:kaquiz/features/pings/data/pings_repository.dart';
import 'package:kaquiz/features/profile/data/profile_repository.dart';

import 'fakes.dart';

/// The user, invite and friend routes of the API, in memory. The signed-in
/// user is [meId], described by [me].
class FakeInvitesServer {
  static const meId = 7;

  /// Users `GET /users?email=` finds, by lower-case email.
  final Map<String, Map<String, Object?>> users = {};
  List<Map<String, Object?>> incoming = [];
  List<Map<String, Object?>> outgoing = [];
  List<Map<String, Object?>> friends = [];

  /// `GET /friends/{id}/history` by friend id; a friend missing here shares
  /// an empty day.
  final Map<int, Map<String, Object?>> days = {};

  /// `GET /pings`, newest first.
  List<Map<String, Object?>> pings = [];

  /// Friend ids the signed-in user waved at, in order.
  final List<int> waves = [];

  /// Status of `POST /pings/{id}` when set: 429, 404...
  int? waveStatus;

  /// `GET /users/me`; `PUT /users` merges its body in.
  Map<String, Object?> me = {
    'id': meId,
    'name': 'Ana',
    'avatar': '',
    'email': 'ana@example.com',
    'proximity_alerts': true,
    'share_day': true,
  };

  /// Status answered by every call when set: 500, 401...
  int? failWith;

  /// Status of the changes when set: `POST /invites/{id}` (and accept,
  /// decline), `DELETE /friends/{id}` and `PUT /users`.
  int? postStatus;
  bool isOffline = false;

  final List<http.Request> requests = [];

  int callsTo(String method, String path) =>
      requests.where((r) => r.method == method && r.url.path == path).length;

  InvitesRepository repository({String? token = 'server-token'}) =>
      InvitesRepository(api: _api, tokens: MemoryTokenStore(token));

  FriendsRepository friendsRepository({String? token = 'server-token'}) =>
      FriendsRepository(api: _api, tokens: MemoryTokenStore(token));

  PingsRepository pingsRepository({String? token = 'server-token'}) =>
      PingsRepository(api: _api, tokens: MemoryTokenStore(token));

  ProfileRepository profileRepository({String? token = 'server-token'}) =>
      ProfileRepository(api: _api, tokens: MemoryTokenStore(token));

  ApiClient get _api => ApiClient(baseUrl: Uri.parse('http://server:8080'), httpClient: MockClient(handle));

  /// Adds a friend, at [latitude], [longitude] since [at] when given.
  void addFriend(int id, String name, {double? latitude, double? longitude, DateTime? at}) => friends = [
        ...friends,
        {
          'id': id,
          'name': name,
          'avatar': '',
          'location': latitude == null
              ? null
              : {'latitude': '$latitude', 'longitude': '$longitude', 'timestamp': _date(at)},
        },
      ];

  /// Adds someone who sent the signed-in user a request.
  void receiveFrom(int id, String name, {DateTime? at}) => incoming = [
        ...incoming,
        {'id': 100 + id, 'sender': _summary(id, name), 'created_at': _date(at)},
      ];

  void sendTo(int id, String name, {DateTime? at}) => outgoing = [
        ...outgoing,
        {'id': 200 + id, 'recipient': _summary(id, name), 'created_at': _date(at)},
      ];

  void addUser(int id, String name, String email, {String relation = 'none'}) =>
      users[email.toLowerCase()] = {'id': id, 'name': name, 'avatar': '', 'email': email, 'relation': relation};

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    if (isOffline) throw http.ClientException('offline');
    if (failWith case final status?) return _json(status, {'error': 'failed'});
    final path = request.url.path;
    final segments = request.url.pathSegments; // api, invites, 3, accept
    return switch ((request.method, path)) {
      ('GET', '/api/users/me') => _json(200, me),
      ('PUT', '/api/users') => _update(jsonDecode(request.body) as Map<String, dynamic>),
      ('GET', '/api/users') => _find(request.url.queryParameters['email'] ?? ''),
      ('GET', '/api/friends') => _json(200, friends),
      ('GET', '/api/pings') => _listPings(request.url.queryParameters['since']),
      ('GET', _) when segments.length == 4 && segments[1] == 'friends' && segments[3] == 'history' =>
        _day(int.parse(segments[2])),
      ('POST', _) when segments.length == 3 && segments[1] == 'pings' => _wave(int.parse(segments[2])),
      ('DELETE', _) when segments.length == 3 && segments[1] == 'friends' => _unfriend(int.parse(segments[2])),
      ('GET', '/api/invites/$meId') => _json(200, {'incoming': incoming, 'outgoing': outgoing}),
      ('POST', _) when segments.length == 3 => _send(int.parse(segments[2])),
      ('POST', _) when segments.length == 4 => _answer(int.parse(segments[2])),
      _ => _json(404, {'error': 'no route'}),
    };
  }

  http.Response _find(String email) {
    final user = users[email.toLowerCase()];
    return user == null ? _json(404, {'error': 'no user with this email'}) : _json(200, user);
  }

  http.Response _send(int id) {
    if (postStatus case final status?) return _json(status, {'error': 'refused'});
    final user = users.values.firstWhere((u) => u['id'] == id, orElse: () => {'id': id, 'name': '?'});
    sendTo(id, user['name'] as String);
    return _json(200, {});
  }

  http.Response _answer(int senderId) {
    if (postStatus case final status?) return _json(status, {'error': 'refused'});
    final before = incoming.length;
    incoming = incoming.where((i) => (i['sender'] as Map)['id'] != senderId).toList();
    return incoming.length == before ? _json(404, {'error': 'invitation not found'}) : _json(200, {});
  }

  http.Response _unfriend(int id) {
    if (postStatus case final status?) return _json(status, {'error': 'refused'});
    final before = friends.length;
    friends = friends.where((f) => f['id'] != id).toList();
    return friends.length == before ? _json(404, {'error': 'friend not found'}) : _json(200, {});
  }

  /// Adds a stop to friend [id]'s day, below the ones already there (the
  /// list is newest first). A null [left] is where the friend is now.
  void addStop(int id, {required double latitude, required double longitude, required DateTime arrived, DateTime? left, String place = ''}) {
    final day = days[id] ?? {'shared': true, 'stops': <Object?>[]};
    days[id] = {
      ...day,
      'stops': [
        ...day['stops'] as List<Object?>,
        {
          'latitude': latitude,
          'longitude': longitude,
          'place': place,
          'arrived_at': _date(arrived),
          'left_at': left == null ? '' : _date(left),
        },
      ],
    };
  }

  http.Response _day(int id) {
    if (!friends.any((f) => f['id'] == id)) return _json(404, {'error': 'friend not found'});
    return _json(200, days[id] ?? {'shared': true, 'stops': <Object?>[]});
  }

  /// Adds a ping from friend [id] at [at] (now by default), on top.
  void pingFrom(int id, String name, {DateTime? at}) => pings = [
        {'id': 500 + pings.length, 'sender': _summary(id, name), 'created_at': _date(at)},
        ...pings,
      ];

  http.Response _listPings(String? since) {
    final after = since == null ? null : DateTime.parse(since);
    return _json(200, [
      for (final ping in pings)
        if (after == null || DateTime.parse(ping['created_at'] as String).isAfter(after)) ping,
    ]);
  }

  http.Response _wave(int id) {
    if (waveStatus case final status?) return _json(status, {'error': 'refused'});
    waves.add(id);
    return _json(200, {});
  }

  http.Response _update(Map<String, dynamic> body) {
    if (postStatus case final status?) return _json(status, {'error': 'refused'});
    me = {...me, ...body};
    return _json(200, me);
  }

  static Map<String, Object?> _summary(int id, String name) => {'id': id, 'name': name, 'avatar': ''};

  static String _date(DateTime? at) => (at ?? DateTime.now()).toUtc().toIso8601String();

  static http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
}
