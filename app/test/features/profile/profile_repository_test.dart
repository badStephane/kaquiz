import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/profile/data/profile_repository.dart';
import 'package:kaquiz/features/profile/models/me.dart';

import '../../support/fakes.dart';

const meJson = {
  'id': 7,
  'name': 'Stéphane B.',
  'avatar': 'https://example.com/s.png',
  'email': 's@example.com',
  'proximity_alerts': true,
  'share_day': false,
};

ProfileRepository repositoryWith(MockClientHandler handler, {String? token = 'server-token'}) {
  return ProfileRepository(
    api: ApiClient(baseUrl: Uri.parse('http://server:8080'), httpClient: MockClient(handler)),
    tokens: MemoryTokenStore(token),
  );
}

Future<ApiException> apiErrorFrom(Future<Object?> call) async {
  try {
    await call;
  } on ApiException catch (e) {
    return e;
  }
  fail('expected an ApiException');
}

void main() {
  test('fetches the signed-in user with the stored token', () async {
    late http.Request sent;
    final repository = repositoryWith((request) async {
      sent = request;
      return http.Response(jsonEncode(meJson), 200, headers: {'content-type': 'application/json'});
    });

    final me = await repository.fetchMe();

    expect(sent.url.path, '/api/users/me');
    expect(sent.headers['Authorization'], 'Bearer server-token');
    expect(me.id, 7);
    expect(me.name, 'Stéphane B.');
    expect(me.avatar, 'https://example.com/s.png');
    expect(me.email, 's@example.com');
    expect(me.proximityAlerts, isTrue);
    expect(me.shareDay, isFalse);
  });

  test('saves the trimmed name and returns the updated profile', () async {
    late http.Request sent;
    final repository = repositoryWith((request) async {
      sent = request;
      return http.Response(jsonEncode({...meJson, 'name': 'Ana'}), 200);
    });

    final me = await repository.updateName('  Ana  ');

    expect(sent.method, 'PUT');
    expect(sent.url.path, '/api/users');
    expect(jsonDecode(sent.body), {'name': 'Ana'});
    expect(me.name, 'Ana');
  });

  test('sends only the settings that change', () async {
    late http.Request sent;
    final repository = repositoryWith((request) async {
      sent = request;
      return http.Response(jsonEncode({...meJson, 'share_day': true}), 200);
    });

    final me = await repository.updateSettings(shareDay: true);

    expect(sent.method, 'PUT');
    expect(sent.url.path, '/api/users');
    expect(jsonDecode(sent.body), {'share_day': true});
    expect(me.shareDay, isTrue);
  });

  test('without a session, fails like an expired token and calls nothing', () async {
    var calls = 0;
    final repository = repositoryWith((_) async {
      calls++;
      return http.Response('{}', 200);
    }, token: null);

    final error = await apiErrorFrom(repository.fetchMe());

    expect(error.statusCode, 401);
    expect(calls, 0);
  });

  test('passes server errors on', () async {
    final repository = repositoryWith((_) async => http.Response('{"error":"name must be at most 30 characters"}', 400));

    final error = await apiErrorFrom(repository.updateName('x'));

    expect(error.statusCode, 400);
  });

  test('rejects a profile without id or email', () async {
    final repository = repositoryWith((_) async => http.Response('{"name":"Ana"}', 200));

    final error = await apiErrorFrom(repository.fetchMe());

    expect(error.message, contains('unexpected profile'));
  });

  test('defaults missing optional fields', () {
    final me = Me.fromJson({'id': 1, 'email': 'a@example.com'});

    expect(me.name, isEmpty);
    expect(me.avatar, isEmpty);
    expect(me.proximityAlerts, isTrue);
    expect(me.shareDay, isTrue);
  });
}
