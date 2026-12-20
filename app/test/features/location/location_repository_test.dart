import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/location/location_repository.dart';

import '../../support/fakes.dart';

void main() {
  test('posts the coordinates as numbers with the token', () async {
    late http.Request sent;
    final repository = LocationRepository(
      api: ApiClient(
        baseUrl: Uri.parse('http://server:8080'),
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response('{}', 200);
        }),
      ),
      tokens: MemoryTokenStore('server-token'),
    );

    await repository.send(dakar);

    expect(sent.method, 'POST');
    expect(sent.url.path, '/api/locations');
    expect(sent.headers['Authorization'], 'Bearer server-token');
    expect(jsonDecode(sent.body), {'latitude': 14.6928, 'longitude': -17.4467});
  });

  test('without a session, fails with a 401 and sends nothing', () async {
    var calls = 0;
    final repository = LocationRepository(
      api: ApiClient(
        baseUrl: Uri.parse('http://server:8080'),
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      ),
      tokens: MemoryTokenStore(),
    );

    await expectLater(
      repository.send(dakar),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
    );
    expect(calls, 0);
  });
}
