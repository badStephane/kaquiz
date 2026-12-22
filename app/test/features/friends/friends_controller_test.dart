import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/action_outcome.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/friends/data/friends_controller.dart';

import '../../support/fake_invites_server.dart';

({FriendsController controller, int Function() expiries}) controllerFor(FakeInvitesServer server) {
  var expiries = 0;
  final controller = FriendsController(repository: server.friendsRepository(), onSessionExpired: () => expiries++);
  return (controller: controller, expiries: () => expiries);
}

void main() {
  testWidgets('reloads every 5 seconds between start and stop', (tester) async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa');
    final (:controller, expiries: _) = controllerFor(server);

    controller.start();
    await tester.pump();
    expect(controller.status, FriendsStatus.ready);
    expect(server.callsTo('GET', '/api/friends'), 1);

    await tester.pump(FriendsController.pollInterval);
    await tester.pump(FriendsController.pollInterval);
    expect(server.callsTo('GET', '/api/friends'), 3);

    controller.stop();
    await tester.pump(FriendsController.pollInterval * 3);
    expect(server.callsTo('GET', '/api/friends'), 3);
    controller.dispose();
  });

  test('keeps the last list when a reload fails', () async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    server.isOffline = true;
    await controller.refresh();

    expect(controller.status, FriendsStatus.ready);
    expect(controller.friends.single.name, 'Awa');
  });

  test('reports a first load that fails', () async {
    final (:controller, expiries: _) = controllerFor(FakeInvitesServer()..failWith = 500);

    await controller.refresh();

    expect(controller.status, FriendsStatus.failed);
  });

  test('removing takes the friend off the list', () async {
    final server = FakeInvitesServer()
      ..addFriend(2, 'Awa')
      ..addFriend(5, 'Omar');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    final outcome = await controller.remove(2);

    expect(outcome, ActionOutcome.done);
    expect(controller.friends.map((f) => f.name), ['Omar']);
    expect(server.callsTo('DELETE', '/api/friends/2'), 1);
  });

  test('a reload started before a removal does not bring the friend back', () async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    final staleReload = controller.refresh(); // answered with Awa still there
    await controller.remove(2);
    await staleReload;

    expect(controller.friends, isEmpty);
  });

  test('a friend already gone leaves the list', () async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();
    server.friends = [];

    expect(await controller.remove(2), ActionOutcome.gone);
    expect(controller.friends, isEmpty);
  });

  test('a failed removal keeps the friend', () async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    server.isOffline = true;

    expect(await controller.remove(2), ActionOutcome.offline);
    expect(controller.friends, hasLength(1));
    expect(controller.isRemoving(2), isFalse);
  });

  testWidgets('a 401 stops the reloads and signs out', (tester) async {
    final server = FakeInvitesServer()..failWith = 401;
    final (:controller, :expiries) = controllerFor(server);

    controller.start();
    await tester.pump();
    await tester.pump(FriendsController.pollInterval * 3);

    expect(expiries(), 1);
    expect(server.callsTo('GET', '/api/friends'), 1);
    controller.dispose();
  });

  test("loads a friend's day", () async {
    final server = FakeInvitesServer()
      ..addFriend(2, 'Awa')
      ..addStop(2, latitude: 14.69, longitude: -17.44, arrived: DateTime.utc(2026, 12, 22, 8));
    final (:controller, :expiries) = controllerFor(server);

    final day = await controller.fetchDay(2);

    expect(day.isShared, isTrue);
    expect(day.stops.single.isCurrent, isTrue);
    expect(expiries(), 0);
    controller.dispose();
  });

  test("a 401 on a friend's day signs out, and is still thrown", () async {
    final server = FakeInvitesServer()..failWith = 401;
    final (:controller, :expiries) = controllerFor(server);

    await expectLater(controller.fetchDay(2), throwsA(isA<ApiException>()));

    expect(expiries(), 1);
    controller.dispose();
  });
}
