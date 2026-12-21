import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/action_outcome.dart';
import 'package:kaquiz/features/invites/data/invites_controller.dart';

import '../../support/fake_invites_server.dart';

({InvitesController controller, int Function() expiries}) controllerFor(FakeInvitesServer server) {
  var expiries = 0;
  final controller = InvitesController(repository: server.repository(), onSessionExpired: () => expiries++);
  return (controller: controller, expiries: () => expiries);
}

void main() {
  test('starts loading, then holds both lists', () async {
    final server = FakeInvitesServer()
      ..receiveFrom(3, 'Cheikh')
      ..sendTo(4, 'Fatou');
    final (:controller, expiries: _) = controllerFor(server);
    expect(controller.status, InvitesStatus.loading);

    await controller.refresh();

    expect(controller.status, InvitesStatus.ready);
    expect(controller.incoming.single.sender.name, 'Cheikh');
    expect(controller.outgoing.single.recipient.name, 'Fatou');
  });

  test('fails only when it has nothing to show', () async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    server.failWith = 500;
    await controller.refresh();

    expect(controller.status, InvitesStatus.ready);
    expect(controller.incoming, hasLength(1));
  });

  test('reports a first load that fails', () async {
    final (:controller, expiries: _) = controllerFor(FakeInvitesServer()..isOffline = true);

    await controller.refresh();

    expect(controller.status, InvitesStatus.failed);
  });

  test('accepting removes the request and reloads', () async {
    final server = FakeInvitesServer()
      ..receiveFrom(3, 'Cheikh')
      ..receiveFrom(5, 'Léa');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    final outcome = await controller.accept(3);

    expect(outcome, ActionOutcome.done);
    expect(controller.incoming.map((i) => i.sender.name), ['Léa']);
    expect(server.callsTo('POST', '/api/invites/3/accept'), 1);
  });

  test('ignores a second tap while the first answer is on its way', () async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    final first = controller.decline(3);
    expect(controller.isBusy(3), isTrue);
    final second = await controller.decline(3);
    await first;

    expect(second, ActionOutcome.failed);
    expect(server.callsTo('POST', '/api/invites/3/decline'), 1);
    expect(controller.isBusy(3), isFalse);
  });

  test('a request that no longer exists is gone and leaves the list', () async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();
    server.incoming = []; // withdrawn meanwhile

    final outcome = await controller.accept(3);

    expect(outcome, ActionOutcome.gone);
    expect(controller.incoming, isEmpty);
  });

  test('tells offline from other failures', () async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh');
    final (:controller, expiries: _) = controllerFor(server);
    await controller.refresh();

    server.postStatus = 500;
    expect(await controller.accept(3), ActionOutcome.failed);
    server.isOffline = true;
    expect(await controller.accept(3), ActionOutcome.offline);
    expect(controller.incoming, hasLength(1));
  });

  test('a 401 signs out, on loading or on answering', () async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh');
    final (:controller, :expiries) = controllerFor(server);
    await controller.refresh();

    server.postStatus = 401;
    final outcome = await controller.accept(3);
    server.failWith = 401;
    await controller.refresh();

    expect(outcome, ActionOutcome.sessionExpired);
    expect(expiries(), 2);
  });
}
