import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/home/ui/home_shell.dart';
import 'package:kaquiz/features/map/ui/map_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes.dart';

Future<int Function()> pumpShell(WidgetTester tester) async {
  var signOuts = 0;
  await tester.pumpWidget(MaterialApp(
    home: HomeShell(
      permissions: FakeLocationPermissions(),
      positions: FakePositionSource(),
      locations: FakeLocationSender(),
      onSessionExpired: () {},
      onSignOut: () => signOuts++,
      showMapTiles: false,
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
    expect(isOnScreen(tester, find.text('La liste de vos amis arrive bientôt.')), isTrue);
    expect(isOnScreen(tester, find.byType(MapScreen)), isFalse);

    await tester.tap(find.bySemanticsLabel('Carte'));
    await tester.pump();
    expect(isOnScreen(tester, find.byType(MapScreen)), isTrue);
  });

  testWidgets('signs out from the profile tab', (tester) async {
    final signOuts = await pumpShell(tester);

    await tester.tap(find.bySemanticsLabel('Profil'));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Se déconnecter'));

    expect(signOuts(), 1);
  });
}
