import 'dart:convert';

import 'package:http/http.dart' as http;

/// A fake server holding demo data, so the README screenshots show a full
/// app without real accounts. Every person and email here is made up.
///
/// Times are computed from the clock at each request, so "online" friends
/// stay online however long the run takes.
class DemoBackend {
  static const myId = 1;

  /// Where the user stands: the Plateau, in Dakar.
  static const myLatitude = 14.6681;
  static const myLongitude = -17.4319;

  /// Set to make a friend wave, as in "Faire signe".
  bool isWaving = false;

  /// Set to bring Moussa within 500 m, which raises a proximity alert.
  bool isMoussaNearby = false;

  String _name = 'Mariama Ndiaye';
  DateTime? _wavedAt;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api', '');
    final Object body = switch ((request.method, path)) {
      ('POST', '/auth') => {'access_token': 'demo-token'},
      ('GET', '/users/me') => _me(),
      ('PUT', '/users') => _rename(request),
      ('GET', '/users') => _found(request.url.queryParameters['email'] ?? ''),
      ('GET', '/invites/1') => _invites(),
      ('GET', '/friends') => _friends(),
      ('GET', '/friends/2/history') => _awasDay(),
      ('GET', '/pings') => _pings(request.url.queryParameters['since']),
      _ => <String, Object>{},
    };
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  }

  Map<String, Object> _me() => {
        'id': myId,
        'name': _name,
        'avatar': '',
        'email': 'mariama@example.com',
        'proximity_alerts': true,
        'share_day': true,
      };

  Map<String, Object> _rename(http.Request request) {
    final name = (jsonDecode(request.body) as Map<String, dynamic>)['name'];
    if (name is String && name.trim().isNotEmpty) _name = name.trim();
    return _me();
  }

  Map<String, Object> _found(String email) => {
        'id': 9,
        'name': 'Binta Faye',
        'avatar': '',
        'email': email,
        'relation': 'none',
      };

  Map<String, Object> _invites() => {
        'incoming': [
          _invite(6, 'sender', 'Khady Ndiaye', const Duration(minutes: 12)),
          _invite(7, 'sender', 'Cheikh Gueye', const Duration(hours: 3)),
        ],
        'outgoing': [
          _invite(8, 'recipient', 'Aminata Diallo', const Duration(days: 1)),
        ],
      };

  Map<String, Object> _invite(int id, String role, String name, Duration age) => {
        'id': id,
        role: {'id': id, 'name': name, 'avatar': ''},
        'created_at': _ago(age),
      };

  List<Object> _friends() => [
        _friend(2, 'Awa Diop', 14.6748, -17.4371, const Duration(seconds: 4)),
        isMoussaNearby
            ? _friend(3, 'Moussa Sarr', 14.6702, -17.4297, const Duration(seconds: 2))
            : _friend(3, 'Moussa Sarr', 14.6738, -17.4268, const Duration(seconds: 8)),
        _friend(4, 'Fatou Ba', 14.6652, -17.4378, const Duration(hours: 2, minutes: 40)),
        {'id': 5, 'name': 'Ibrahima Fall', 'avatar': '', 'location': null},
      ];

  Map<String, Object> _friend(int id, String name, double latitude, double longitude, Duration age) => {
        'id': id,
        'name': name,
        'avatar': '',
        'location': {
          'latitude': '$latitude',
          'longitude': '$longitude',
          'timestamp': _ago(age),
        },
      };

  /// Awa's stops, newest first: she is still at the last one.
  Map<String, Object> _awasDay() => {
        'shared': true,
        'stops': [
          _stop(14.6748, -17.4371, arrived: const Duration(hours: 1, minutes: 50)),
          _stop(14.6869, -17.4553,
              arrived: const Duration(hours: 4, minutes: 20), left: const Duration(hours: 2, minutes: 5)),
          _stop(14.6937, -17.4728,
              arrived: const Duration(hours: 6, minutes: 10), left: const Duration(hours: 4, minutes: 45)),
          _stop(14.7167, -17.4677,
              arrived: const Duration(hours: 9, minutes: 30), left: const Duration(hours: 6, minutes: 40)),
        ],
      };

  Map<String, Object> _stop(double latitude, double longitude, {required Duration arrived, Duration? left}) => {
        'latitude': latitude,
        'longitude': longitude,
        'arrived_at': _ago(arrived),
        'left_at': left == null ? '' : _ago(left),
        'place': '',
      };

  /// One wave from Awa, sent once [isWaving] is set and listed until the
  /// app asks only for newer ones.
  List<Object> _pings(String? since) {
    if (!isWaving) return const [];
    final wavedAt = _wavedAt ??= DateTime.now();
    final after = since == null ? null : DateTime.tryParse(since);
    if (after != null && !wavedAt.isAfter(after)) return const [];
    return [
      {
        'id': 1,
        'sender': {'id': 2, 'name': 'Awa Diop', 'avatar': ''},
        'created_at': wavedAt.toUtc().toIso8601String(),
      },
    ];
  }

  static String _ago(Duration age) => DateTime.now().subtract(age).toUtc().toIso8601String();
}
