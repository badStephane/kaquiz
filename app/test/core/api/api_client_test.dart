import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/core/api/api_exception.dart';

ApiClient clientWith(MockClientHandler handler, {String baseUrl = 'http://server:8080'}) {
  return ApiClient(baseUrl: Uri.parse(baseUrl), httpClient: MockClient(handler));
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
  test('posts JSON under /api and returns the decoded object', () async {
    late http.Request sent;
    final client = clientWith((request) async {
      sent = request;
      return http.Response('{"access_token":"server-token"}', 200);
    });

    final body = await client.postJson('/auth', {'id_token': 'abc'});

    expect(body, {'access_token': 'server-token'});
    expect(sent.method, 'POST');
    expect(sent.url.toString(), 'http://server:8080/api/auth');
    expect(sent.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(sent.body), {'id_token': 'abc'});
    expect(sent.headers.containsKey('Authorization'), isFalse);
  });

  test('keeps a base path and ignores a trailing slash', () async {
    late Uri url;
    final client = clientWith((request) async {
      url = request.url;
      return http.Response('{}', 200);
    }, baseUrl: 'https://example.com/kaquiz/');

    await client.postJson('/auth', {});

    expect(url.toString(), 'https://example.com/kaquiz/api/auth');
  });

  test('sends the access token as a bearer token', () async {
    late http.Request sent;
    final client = clientWith((request) async {
      sent = request;
      return http.Response('{}', 200);
    });

    await client.postJson('/locations', {}, accessToken: 'server-token');

    expect(sent.headers['Authorization'], 'Bearer server-token');
  });

  test('turns an error response into an ApiException with the server message', () async {
    final client = clientWith((_) async => http.Response('{"error":"invalid ID token"}', 400));

    final error = await apiErrorFrom(client.postJson('/auth', {}));

    expect(error.statusCode, 400);
    expect(error.message, 'invalid ID token');
    expect(error.isNetworkError, isFalse);
  });

  test('handles an error response without a JSON body', () async {
    final client = clientWith((_) async => http.Response('<html>Bad Gateway</html>', 502));

    final error = await apiErrorFrom(client.postJson('/auth', {}));

    expect(error.statusCode, 502);
    expect(error.message, 'HTTP 502');
  });

  test('rejects a success response that is not a JSON object', () async {
    final client = clientWith((_) async => http.Response('["not", "an", "object"]', 200));

    final error = await apiErrorFrom(client.postJson('/auth', {}));

    expect(error.statusCode, 200);
  });

  test('reports an unreachable server as a network error', () async {
    for (final failure in <Object>[
      const SocketException('Connection refused'),
      http.ClientException('Connection closed'),
    ]) {
      final client = clientWith((_) async => throw failure);

      final error = await apiErrorFrom(client.postJson('/auth', {}));

      expect(error.isNetworkError, isTrue, reason: '$failure');
    }
  });

  test('gives up after the timeout', () async {
    final client = ApiClient(
      baseUrl: Uri.parse('http://server:8080'),
      httpClient: MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 10),
    );

    final error = await apiErrorFrom(client.postJson('/auth', {}));

    expect(error.isNetworkError, isTrue);
  });
}
