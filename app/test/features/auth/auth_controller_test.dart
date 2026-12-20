import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/features/auth/data/auth_controller.dart';
import 'package:kaquiz/features/auth/data/auth_failure.dart';
import 'package:kaquiz/features/auth/data/auth_repository.dart';

import '../../support/fakes.dart';

AuthController controllerWith({
  FakeGoogleIdTokenSource? google,
  MemoryTokenStore? tokens,
  int status = 200,
  Future<http.Response>? pending,
}) {
  final repository = AuthRepository(
    google: google ?? FakeGoogleIdTokenSource(),
    api: ApiClient(
      baseUrl: Uri.parse('http://server:8080'),
      httpClient: MockClient((_) =>
          pending ??
          Future.value(http.Response(
              status == 200 ? '{"access_token":"server-token"}' : '{"error":"x"}', status))),
    ),
    tokens: tokens ?? MemoryTokenStore(),
  );
  return AuthController(repository);
}

void main() {
  test('starts unknown, then restores a stored session', () async {
    final controller = controllerWith(tokens: MemoryTokenStore('server-token'));
    expect(controller.status, AuthStatus.unknown);

    await controller.restore();

    expect(controller.status, AuthStatus.signedIn);
  });

  test('restores to signed out without a stored token', () async {
    final controller = controllerWith();

    await controller.restore();

    expect(controller.status, AuthStatus.signedOut);
  });

  test('restores to signed out when secure storage fails', () async {
    final tokens = MemoryTokenStore()..readError = StateError('keystore unavailable');
    final controller = controllerWith(tokens: tokens);
    final reported = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = reported.add;
    addTearDown(() => FlutterError.onError = previous);

    await controller.restore();

    expect(controller.status, AuthStatus.signedOut);
    expect(reported, hasLength(1));
  });

  test('shows signing in while the request runs, then signed in', () async {
    final response = Completer<http.Response>();
    final controller = controllerWith(pending: response.future);
    final statuses = <AuthStatus>[];
    controller.addListener(() => statuses.add(controller.status));

    final done = controller.signIn();
    await Future<void>.delayed(Duration.zero);
    expect(controller.status, AuthStatus.signingIn);
    response.complete(http.Response('{"access_token":"server-token"}', 200));
    await done;

    expect(controller.status, AuthStatus.signedIn);
    expect(statuses, [AuthStatus.signingIn, AuthStatus.signedIn]);
    expect(controller.failure, isNull);
  });

  test('ignores a second tap while signing in', () async {
    final google = FakeGoogleIdTokenSource();
    final response = Completer<http.Response>();
    final controller = controllerWith(google: google, pending: response.future);

    final first = controller.signIn();
    await controller.signIn();
    response.complete(http.Response('{"access_token":"server-token"}', 200));
    await first;

    expect(google.signInCalls, 1);
  });

  test('a cancelled sign-in returns to signed out without an error', () async {
    final controller = controllerWith(google: FakeGoogleIdTokenSource(idToken: null));

    await controller.signIn();

    expect(controller.status, AuthStatus.signedOut);
    expect(controller.failure, isNull);
  });

  test('a failed sign-in keeps the reason for the screen', () async {
    final controller = controllerWith(status: 409);

    await controller.signIn();

    expect(controller.status, AuthStatus.signedOut);
    expect(controller.failure, AuthFailureReason.emailTaken);
  });

  test('an unexpected error is reported and shown as unknown', () async {
    final controller = controllerWith(google: FakeGoogleIdTokenSource(error: StateError('boom')));
    final reported = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = reported.add;
    addTearDown(() => FlutterError.onError = previous);

    await controller.signIn();

    expect(controller.failure, AuthFailureReason.unknown);
    expect(reported, hasLength(1));
  });

  test('a new attempt clears the previous failure', () async {
    final google = FakeGoogleIdTokenSource(idToken: null);
    final controller = controllerWith(google: google, status: 409);
    google.idToken = 'google-id-token';
    await controller.signIn();
    expect(controller.failure, AuthFailureReason.emailTaken);

    google.idToken = null;
    await controller.signIn();

    expect(controller.failure, isNull);
  });

  test('sign-out returns to signed out', () async {
    final tokens = MemoryTokenStore('server-token');
    final controller = controllerWith(tokens: tokens);
    await controller.restore();

    await controller.signOut();

    expect(controller.status, AuthStatus.signedOut);
    expect(tokens.token, isNull);
  });
}
