import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/invites/data/invites_controller.dart';
import 'package:kaquiz/features/invites/ui/search_user_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';

class Harness {
  Harness(this.server) {
    final repository = server.repository();
    controller = InvitesController(repository: repository, onSessionExpired: () => expiries++);
    screen = SearchUserScreen(
      repository: repository,
      controller: controller,
      onShowMap: () => mapTaps++,
      onSessionExpired: () => expiries++,
      bottomInset: 0,
    );
  }

  final FakeInvitesServer server;
  late final InvitesController controller;
  late final SearchUserScreen screen;
  int mapTaps = 0;
  int expiries = 0;

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(MaterialApp(home: Scaffold(body: screen)));

  Future<void> search(WidgetTester tester, String email) async {
    await tester.enterText(find.byType(TextField), email);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  int get searches => server.callsTo('GET', '/api/users');
}

void main() {
  testWidgets('a malformed email is refused without calling the server', (tester) async {
    final harness = Harness(FakeInvitesServer());
    await harness.pump(tester);

    await harness.search(tester, 'fatou.ndiaye@');

    expect(find.text('Adresse email invalide, par exemple nom@domaine.com'), findsOneWidget);
    expect(harness.searches, 0);
  });

  testWidgets('explains an email nobody uses', (tester) async {
    final harness = Harness(FakeInvitesServer());
    await harness.pump(tester);

    await harness.search(tester, 'paul.martin@gmail.com');

    expect(find.textContaining('Personne n\'utilise kaquiz avec cette adresse.'), findsOneWidget);
  });

  testWidgets('explains that the email is the user\'s own', (tester) async {
    final harness = Harness(FakeInvitesServer()..failWith = 400);
    await harness.pump(tester);

    await harness.search(tester, 'ana@example.com');

    expect(find.text('C\'est votre adresse. Saisissez celle d\'un ami.'), findsOneWidget);
  });

  testWidgets('sends a request to a new user, then shows it as pending', (tester) async {
    final server = FakeInvitesServer()..addUser(4, 'Fatou Ndiaye', 'fatou.ndiaye@gmail.com');
    final harness = Harness(server);
    await harness.pump(tester);
    await harness.search(tester, 'Fatou.Ndiaye@gmail.com');
    expect(find.text('1 RÉSULTAT'), findsOneWidget);

    await tester.tap(find.text('Envoyer une demande'));
    await tester.pumpAndSettle();

    expect(server.callsTo('POST', '/api/invites/4'), 1);
    expect(find.text('Demande envoyée à Fatou Ndiaye'), findsOneWidget);
    expect(find.text('Demande envoyée, en attente'), findsOneWidget);
    expect(harness.controller.outgoing.single.recipient.id, 4);
  });

  testWidgets('a request already pending shows the current state instead', (tester) async {
    final server = FakeInvitesServer()..addUser(4, 'Fatou Ndiaye', 'fatou.ndiaye@gmail.com');
    final harness = Harness(server);
    await harness.pump(tester);
    await harness.search(tester, 'fatou.ndiaye@gmail.com');
    server
      ..postStatus = 409
      ..addUser(4, 'Fatou Ndiaye', 'fatou.ndiaye@gmail.com', relation: 'invite_sent');

    await tester.tap(find.text('Envoyer une demande'));
    await tester.pumpAndSettle();

    expect(harness.searches, 2);
    expect(find.text('Demande envoyée, en attente'), findsOneWidget);
  });

  testWidgets('a friend is shown as such, with a way to the map', (tester) async {
    final server = FakeInvitesServer()..addUser(2, 'Awa Diop', 'awa.diop@gmail.com', relation: 'friend');
    final harness = Harness(server);
    await harness.pump(tester);
    await harness.search(tester, 'awa.diop@gmail.com');

    expect(find.text('Ami'), findsOneWidget);
    await tester.tap(find.text('Voir sur la carte'));

    expect(harness.mapTaps, 1);
    expect(find.text('Envoyer une demande'), findsNothing);
  });

  testWidgets('accepts the request of a user who already invited', (tester) async {
    final server = FakeInvitesServer()
      ..addUser(3, 'Cheikh Ndao', 'cheikh.ndao@gmail.com', relation: 'invite_received')
      ..receiveFrom(3, 'Cheikh Ndao');
    final harness = Harness(server);
    await harness.pump(tester);
    await harness.search(tester, 'cheikh.ndao@gmail.com');

    await tester.tap(find.text('Accepter sa demande'));
    await tester.pumpAndSettle();

    expect(server.callsTo('POST', '/api/invites/3/accept'), 1);
    expect(find.text('Vous êtes maintenant ami avec Cheikh Ndao'), findsOneWidget);
    expect(find.text('Voir sur la carte'), findsOneWidget);
  });

  testWidgets('editing the email clears the previous result', (tester) async {
    final server = FakeInvitesServer()..addUser(4, 'Fatou Ndiaye', 'fatou.ndiaye@gmail.com');
    final harness = Harness(server);
    await harness.pump(tester);
    await harness.search(tester, 'fatou.ndiaye@gmail.com');

    await tester.enterText(find.byType(TextField), 'fatou.ndiaye@gmail.co');
    await tester.pump();

    expect(find.text('Fatou Ndiaye'), findsNothing);
  });

  testWidgets('a 401 signs out', (tester) async {
    final harness = Harness(FakeInvitesServer()..failWith = 401);
    await harness.pump(tester);

    await harness.search(tester, 'fatou.ndiaye@gmail.com');

    expect(harness.expiries, 1);
  });
}
