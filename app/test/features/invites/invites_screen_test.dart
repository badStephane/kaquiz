import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/invites/data/invites_controller.dart';
import 'package:kaquiz/features/invites/ui/invites_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';

class Harness {
  Harness(this.server) : controller = InvitesController(repository: server.repository(), onSessionExpired: () {});

  final FakeInvitesServer server;
  final InvitesController controller;
  int addFriendTaps = 0;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: InvitesScreen(controller: controller, onAddFriend: () => addFriendTaps++, bottomInset: 0),
      ),
    ));
    await controller.refresh();
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('lists received requests with their age and counts both lists', (tester) async {
    final server = FakeInvitesServer()
      ..receiveFrom(3, 'Cheikh Ndao', at: DateTime.now().subtract(const Duration(minutes: 10)))
      ..receiveFrom(5, 'Léa Bernard')
      ..sendTo(4, 'Fatou Ndiaye');
    await Harness(server).pump(tester);

    expect(find.text('Reçues · 2'), findsOneWidget);
    expect(find.text('Envoyées · 1'), findsOneWidget);
    expect(find.text('Cheikh Ndao'), findsOneWidget);
    expect(find.text('Reçue il y a 10 min'), findsOneWidget);
    expect(find.text('Fatou Ndiaye'), findsNothing);
  });

  testWidgets('shows sent requests as waiting', (tester) async {
    final server = FakeInvitesServer()..sendTo(4, 'Fatou Ndiaye');
    await Harness(server).pump(tester);

    await tester.tap(find.text('Envoyées · 1'));
    await tester.pumpAndSettle();

    expect(find.text('Fatou Ndiaye'), findsOneWidget);
    expect(find.text('En attente'), findsOneWidget);
  });

  testWidgets('accepting confirms and removes the request', (tester) async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh Ndao');
    await Harness(server).pump(tester);

    await tester.tap(find.bySemanticsLabel('Accepter la demande de Cheikh Ndao'));
    await tester.pumpAndSettle();

    expect(server.callsTo('POST', '/api/invites/3/accept'), 1);
    expect(find.text('Vous êtes maintenant ami avec Cheikh Ndao'), findsOneWidget);
    expect(find.text('Reçues · 0'), findsOneWidget);
    expect(find.text('Aucune demande reçue'), findsOneWidget);
  });

  testWidgets('declining confirms and removes the request', (tester) async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh Ndao');
    await Harness(server).pump(tester);

    await tester.tap(find.bySemanticsLabel('Refuser la demande de Cheikh Ndao'));
    await tester.pumpAndSettle();

    expect(server.callsTo('POST', '/api/invites/3/decline'), 1);
    expect(find.text('Demande de Cheikh Ndao refusée'), findsOneWidget);
  });

  testWidgets('says so when the server cannot be reached', (tester) async {
    final server = FakeInvitesServer()..receiveFrom(3, 'Cheikh Ndao');
    await Harness(server).pump(tester);
    server.isOffline = true;

    await tester.tap(find.bySemanticsLabel('Accepter la demande de Cheikh Ndao'));
    await tester.pumpAndSettle();

    expect(find.text('Impossible de joindre le serveur. Vérifiez votre connexion.'), findsOneWidget);
    expect(find.text('Cheikh Ndao'), findsOneWidget);
  });

  testWidgets('an empty sent list offers to add a friend', (tester) async {
    final harness = Harness(FakeInvitesServer());
    await harness.pump(tester);

    await tester.tap(find.text('Envoyées · 0'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter un ami'));

    expect(harness.addFriendTaps, 1);
  });

  testWidgets('a failed first load offers to retry', (tester) async {
    final server = FakeInvitesServer()..failWith = 500;
    await Harness(server).pump(tester);
    expect(find.text('Impossible de charger vos demandes'), findsOneWidget);

    server
      ..failWith = null
      ..receiveFrom(3, 'Cheikh Ndao');
    await tester.tap(find.widgetWithText(FilledButton, 'Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Cheikh Ndao'), findsOneWidget);
  });
}
