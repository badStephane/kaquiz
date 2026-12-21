import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/friends/models/friend.dart';

import '../../support/fake_invites_server.dart';

Future<ApiException> apiErrorFrom(Future<Object?> call) async {
  try {
    await call;
  } on ApiException catch (e) {
    return e;
  }
  fail('expected an ApiException');
}

void main() {
  test('lists friends with their position parsed from strings', () async {
    final at = DateTime.utc(2026, 12, 21, 9, 30);
    final server = FakeInvitesServer()
      ..addFriend(2, 'Awa Diop', latitude: 14.6928, longitude: -17.4467, at: at)
      ..addFriend(5, 'Omar Fall');

    final friends = await server.friendsRepository().fetchFriends();

    expect(server.requests.single.headers['Authorization'], 'Bearer server-token');
    expect(friends.map((f) => f.name), ['Awa Diop', 'Omar Fall']);
    expect(friends[0].location!.latitude, 14.6928);
    expect(friends[0].location!.longitude, -17.4467);
    expect(friends[0].location!.recordedAt, at);
    expect(friends[1].location, isNull);
  });

  test('deletes on the swagger path', () async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa');

    await server.friendsRepository().remove(2);

    expect(server.requests.single.method, 'DELETE');
    expect(server.requests.single.url.path, '/api/friends/2');
    expect(server.friends, isEmpty);
  });

  test('passes the 404 for someone who is not a friend', () async {
    final error = await apiErrorFrom(FakeInvitesServer().friendsRepository().remove(2));

    expect(error.statusCode, 404);
  });

  test('without a session, fails like an expired token and calls nothing', () async {
    final server = FakeInvitesServer();

    final error = await apiErrorFrom(server.friendsRepository(token: null).fetchFriends());

    expect(error.statusCode, 401);
    expect(server.requests, isEmpty);
  });

  test('refuses coordinates that are not numbers or out of range', () {
    Map<String, Object?> at(Object latitude, Object longitude) => {
          'id': 1,
          'location': {'latitude': latitude, 'longitude': longitude, 'timestamp': '2026-12-21T09:30:00Z'},
        };

    expect(() => Friend.fromJson(at('north', '2')), throwsFormatException);
    expect(() => Friend.fromJson(at('91', '2')), throwsFormatException);
    expect(() => Friend.fromJson(at('1', '-180.5')), throwsFormatException);
    expect(Friend.fromJson(at('-90', '180')).location!.longitude, 180);
  });
}
