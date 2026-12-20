import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/features/auth/data/auth_failure.dart';
import 'package:kaquiz/features/auth/data/auth_repository.dart';

import '../../support/fakes.dart';

class Harness {
  Harness({http.Response? response, FakeGoogleIdTokenSource? google})
      : google = google ?? FakeGoogleIdTokenSource(),
        tokens = MemoryTokenStore() {
    repository = AuthRepository(
      google: this.google,
      api: ApiClient(
        baseUrl: Uri.parse('http://server:8080'),
        httpClient: MockClient((request) async {
          requests.add(request);
          return response ?? http.Response('{"access_token":"server-token"}', 200);
        }),
      ),
      tokens: tokens,
    );
  }

  final FakeGoogleIdTokenSource google;
  final MemoryTokenStore tokens;
  final List<http.Request> requests = [];
  late final AuthRepository repository;
}

Future<AuthFailureReason> failureFrom(Future<Object?> call) async {
  try {
    await call;
  } on AuthFailure catch (e) {
    return e.reason;
  }
  fail('expected an AuthFailure');
}

void main() {
  test('exchanges the Google ID token for a server token and stores it', () async {
    final h = Harness();

    final signedIn = await h.repository.signInWithGoogle();

    expect(signedIn, isTrue);
    expect(h.tokens.token, 'server-token');
    expect(h.requests.single.url.path, '/api/auth');
    expect(jsonDecode(h.requests.single.body), {'id_token': 'google-id-token'});
    expect(await h.repository.currentToken(), 'server-token');
  });

  test('returns false without calling the server when the user cancels', () async {
    final h = Harness(google: FakeGoogleIdTokenSource(idToken: null));

    final signedIn = await h.repository.signInWithGoogle();

    expect(signedIn, isFalse);
    expect(h.requests, isEmpty);
    expect(h.tokens.token, isNull);
  });

  test('maps each server answer to a failure reason', () async {
    final cases = {
      400: AuthFailureReason.invalidGoogleToken,
      409: AuthFailureReason.emailTaken,
      503: AuthFailureReason.googleUnavailable,
      500: AuthFailureReason.unknown,
    };
    for (final MapEntry(key: status, value: reason) in cases.entries) {
      final h = Harness(response: http.Response('{"error":"x"}', status));

      expect(await failureFrom(h.repository.signInWithGoogle()), reason, reason: 'HTTP $status');
      expect(h.tokens.token, isNull, reason: 'HTTP $status');
    }
  });

  test('reports an unreachable server as a network failure', () async {
    final h = Harness();
    final repository = AuthRepository(
      google: h.google,
      api: ApiClient(
        baseUrl: Uri.parse('http://server:8080'),
        httpClient: MockClient((_) async => throw http.ClientException('Connection refused')),
      ),
      tokens: h.tokens,
    );

    expect(await failureFrom(repository.signInWithGoogle()), AuthFailureReason.network);
  });

  test('rejects a success answer without an access token', () async {
    final h = Harness(response: http.Response('{"access_token":""}', 200));

    expect(await failureFrom(h.repository.signInWithGoogle()), AuthFailureReason.unknown);
    expect(h.tokens.token, isNull);
  });

  test('passes Google failures through', () async {
    final h = Harness(
      google: FakeGoogleIdTokenSource(error: const AuthFailure(AuthFailureReason.googleMisconfigured)),
    );

    expect(await failureFrom(h.repository.signInWithGoogle()), AuthFailureReason.googleMisconfigured);
    expect(h.requests, isEmpty);
  });

  test('sign-out forgets the token and signs out of Google', () async {
    final h = Harness();
    await h.repository.signInWithGoogle();

    await h.repository.signOut();

    expect(h.tokens.token, isNull);
    expect(h.google.signOutCalls, 1);
  });

  test('sign-out forgets the token even if Google sign-out fails', () async {
    final h = Harness(google: _FailingSignOut());
    h.tokens.token = 'server-token';

    await h.repository.signOut();

    expect(h.tokens.token, isNull);
  });
}

class _FailingSignOut extends FakeGoogleIdTokenSource {
  @override
  Future<void> signOut() async => throw StateError('Google sign-out failed');
}
