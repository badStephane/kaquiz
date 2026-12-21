import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/invites/models/invite.dart';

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
  test('finds a user by email, encoding the query, with the token', () async {
    final server = FakeInvitesServer()..addUser(3, 'Fatou Ndiaye', 'fatou+kaquiz@gmail.com', relation: 'invite_received');

    final user = await server.repository().findByEmail('  fatou+kaquiz@gmail.com ');

    final sent = server.requests.single;
    expect(sent.url.queryParameters['email'], 'fatou+kaquiz@gmail.com');
    expect(sent.url.query, contains('fatou%2Bkaquiz%40gmail.com'));
    expect(sent.headers['Authorization'], 'Bearer server-token');
    expect(user.id, 3);
    expect(user.name, 'Fatou Ndiaye');
    expect(user.relation, Relation.inviteReceived);
  });

  test('reads each relation the server can return', () {
    for (final (json, relation) in [
      ('none', Relation.none),
      ('friend', Relation.friend),
      ('invite_sent', Relation.inviteSent),
      ('invite_received', Relation.inviteReceived),
    ]) {
      expect(Relation.fromJson(json), relation);
    }
    expect(() => Relation.fromJson('blocked'), throwsFormatException);
  });

  test('passes the 404 for an unknown email on', () async {
    final error = await apiErrorFrom(FakeInvitesServer().repository().findByEmail('nobody@example.com'));

    expect(error.statusCode, 404);
  });

  test('lists invites under the signed-in user id, read once per token', () async {
    final at = DateTime.utc(2026, 12, 20, 18, 42);
    final server = FakeInvitesServer()
      ..receiveFrom(3, 'Cheikh Ndao', at: at)
      ..sendTo(4, 'Fatou Ndiaye');
    final repository = server.repository();

    final invites = await repository.fetchInvites();
    await repository.fetchInvites();

    expect(server.callsTo('GET', '/api/users/me'), 1);
    expect(server.callsTo('GET', '/api/invites/${FakeInvitesServer.meId}'), 2);
    expect(invites.incoming.single.sender.name, 'Cheikh Ndao');
    expect(invites.incoming.single.sender.id, 3);
    expect(invites.incoming.single.createdAt, at);
    expect(invites.outgoing.single.recipient.name, 'Fatou Ndiaye');
  });

  test('sends, accepts and declines on the swagger paths', () async {
    final server = FakeInvitesServer()
      ..receiveFrom(3, 'Cheikh')
      ..receiveFrom(5, 'Léa');
    final repository = server.repository();

    await repository.send(4);
    await repository.accept(3);
    await repository.decline(5);

    expect(server.requests.map((r) => '${r.method} ${r.url.path}'), [
      'POST /api/invites/4',
      'POST /api/invites/3/accept',
      'POST /api/invites/5/decline',
    ]);
    expect(server.requests.every((r) => r.body == '{}'), isTrue);
  });

  test('passes a 409 on sending', () async {
    final server = FakeInvitesServer()..postStatus = 409;

    final error = await apiErrorFrom(server.repository().send(4));

    expect(error.statusCode, 409);
  });

  test('without a session, fails like an expired token and calls nothing', () async {
    final server = FakeInvitesServer();

    final error = await apiErrorFrom(server.repository(token: null).fetchInvites());

    expect(error.statusCode, 401);
    expect(server.requests, isEmpty);
  });

  test('rejects a malformed invite list', () {
    expect(() => Invites.fromJson({'incoming': [{'id': 1}], 'outgoing': []}), throwsFormatException);
    expect(() => Invites.fromJson({'incoming': null, 'outgoing': []}), throwsFormatException);
  });
}
