import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/home/ui/home_shell.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/map/ui/map_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';
import '../../support/fakes.dart';

Future<int Function()> pumpShell(
  WidgetTester tester, {
  FakeInvitesServer? invites,
  LocationAccess access = LocationAccess.denied,
}) async {
  var signOuts = 0;
  final server = invites ?? FakeInvitesServer();
  await tester.pumpWidget(MaterialApp(
    home: HomeShell(
      permissions: FakeLocationPermissions(access: access),
      positions: FakePositionSource(),
      locations: FakeLocationSender(),
      invites: server.repository(),
      friends: server.friendsRepository(),
      profile: server.profileRepository(),
      onSessionExpired: () {},
      onSignOut: () => signOuts++,
    ),
  ));
  await tester.pump();
  return () => signOuts;
}

bool isOnScreen(WidgetTester tester, Finder finder) =>
    finder.hitTestable().evaluate().isNotEmpty;

void main() {
  testWidgets('opens on the map', (tester) async {
    await pumpShell(tester);

    expect(isOnScreen(tester, find.byType(MapScreen)), isTrue);
  });

  testWidgets('has the five tabs, labelled for screen readers', (tester) async {
    await pumpShell(tester);

    for (final label in ['Amis', 'Demandes', 'Carte', 'Ajouter', 'Profil']) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('switches tabs and back to the map', (tester) async {
    await pumpShell(tester);

    await tester.tap(find.bySemanticsLabel('Amis'));
    await tester.pump();
    expect(isOnScreen(tester, find.text('Pas encore d\'amis')), isTrue);
    expect(isOnScreen(tester, find.byType(MapScreen)), isFalse);

    await tester.tap(find.bySemanticsLabel('Carte'));
    await tester.pump();
    expect(isOnScreen(tester, find.byType(MapScreen)), isTrue);
  });

  testWidgets('shows a friend picked in Amis on the map, with their sheet', (tester) async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa Diop', latitude: 14.68515, longitude: -17.4467);
    await pumpShell(tester, invites: server);
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Amis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Awa Diop'));
    await tester.pumpAndSettle();

    expect(isOnScreen(tester, find.text('Retirer des amis')), isTrue);
    expect(find.text('En ligne · position reçue il y a 0 s'), findsOneWidget);
  });

  testWidgets('alerts when a friend is nearby, on any tab, until ignored', (tester) async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa Diop', latitude: 14.6900, longitude: -17.4467);
    await pumpShell(tester, invites: server, access: LocationAccess.granted);
    await tester.pumpAndSettle();

    expect(find.text('Awa est tout près'), findsOneWidget);
    expect(find.textContaining('À 310 m de vous'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Amis'));
    await tester.pumpAndSettle();
    expect(isOnScreen(tester, find.text('Awa est tout près')), isTrue);

    await tester.tap(find.text('Ignorer'));
    await tester.pumpAndSettle();

    expect(find.text('Awa est tout près'), findsNothing);
  });

  testWidgets('shows the nearby friend on the map from the alert', (tester) async {
    final server = FakeInvitesServer()..addFriend(2, 'Awa Diop', latitude: 14.6900, longitude: -17.4467);
    await pumpShell(tester, invites: server, access: LocationAccess.granted);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Voir'));
    await tester.pumpAndSettle();

    expect(find.text('Awa est tout près'), findsNothing);
    expect(isOnScreen(tester, find.text('Retirer des amis')), isTrue);
  });

  testWidgets('raises no alert when the user turned them off', (tester) async {
    final server = FakeInvitesServer()
      ..addFriend(2, 'Awa Diop', latitude: 14.6900, longitude: -17.4467)
      ..me = {...FakeInvitesServer().me, 'proximity_alerts': false};
    await pumpShell(tester, invites: server, access: LocationAccess.granted);
    await tester.pumpAndSettle();

    expect(find.text('Awa est tout près'), findsNothing);
  });

  testWidgets('marks Demandes while requests wait for an answer', (tester) async {
    final server = FakeInvitesServer()
      ..receiveFrom(3, 'Cheikh Ndao')
      ..receiveFrom(5, 'Léa Bernard');
    await pumpShell(tester, invites: server);
    await tester.pumpAndSettle();

    final tab = tester.getSemantics(find.bySemanticsLabel('Demandes'));
    expect(tab.value, '2 en attente');
  });

  testWidgets('reloads requests when Demandes is opened', (tester) async {
    final server = FakeInvitesServer();
    await pumpShell(tester, invites: server);
    await tester.pumpAndSettle();
    server.receiveFrom(3, 'Cheikh Ndao');

    await tester.tap(find.bySemanticsLabel('Demandes'));
    await tester.pumpAndSettle();

    expect(isOnScreen(tester, find.text('Cheikh Ndao')), isTrue);
  });

  testWidgets('signs out from the profile tab', (tester) async {
    final signOuts = await pumpShell(tester);

    await tester.tap(find.bySemanticsLabel('Profil'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Se déconnecter'));

    expect(signOuts(), 1);
  });
}
