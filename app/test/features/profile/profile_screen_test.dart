import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/legal/data/legal_texts.dart';
import 'package:kaquiz/features/location/location_heartbeat.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/profile/data/profile_controller.dart';
import 'package:kaquiz/features/profile/ui/profile_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';
import '../../support/fakes.dart';

class Harness {
  Harness({FakeInvitesServer? server, LocationAccess access = LocationAccess.granted, DevicePosition? position})
      : server = server ?? FakeInvitesServer(),
        permissions = FakeLocationPermissions(access: access),
        positions = FakePositionSource(position: position ?? dakar) {
    controller = ProfileController(repository: this.server.profileRepository(), onSessionExpired: () {});
    heartbeat = LocationHeartbeat(
      permissions: permissions,
      positions: positions,
      sender: FakeLocationSender(),
      onSessionExpired: () {},
      now: () => DateTime(2026, 12, 20, 19, 33, 40),
    );
  }

  final FakeInvitesServer server;
  final FakeLocationPermissions permissions;
  final FakePositionSource positions;
  late final ProfileController controller;
  late final LocationHeartbeat heartbeat;
  int signOuts = 0;

  Future<void> pump(WidgetTester tester) async {
    addTearDown(heartbeat.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfileScreen(
          controller: controller,
          heartbeat: heartbeat,
          permissions: permissions,
          onSignOut: () => signOuts++,
          bottomInset: 0,
        ),
      ),
    ));
    heartbeat.start();
    await controller.load();
    await tester.pumpAndSettle();
  }
}

bool switchValue(WidgetTester tester, String title) =>
    tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title)).value;

void main() {
  testWidgets('shows who friends see and how the position is shared', (tester) async {
    await Harness().pump(tester);

    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('ana@example.com'), findsOneWidget);
    expect(find.text('Actif'), findsOneWidget);
    expect(find.text('5 s'), findsOneWidget);
    expect(find.text('19:33:40'), findsOneWidget);
    expect(find.text('Exacte'), findsOneWidget);
    expect(switchValue(tester, 'Alertes de proximité'), isTrue);
    expect(switchValue(tester, 'Partager ma journée'), isTrue);
  });

  testWidgets('calls a coarse position approximate', (tester) async {
    await Harness(position: const DevicePosition(latitude: 14.69, longitude: -17.44, accuracy: 3000)).pump(tester);

    expect(find.text('Approximative'), findsOneWidget);
  });

  testWidgets('says the sharing is cut when location is refused', (tester) async {
    await Harness(access: LocationAccess.denied).pump(tester);

    expect(find.text('Coupé'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
  });

  testWidgets('renames the user from the sheet', (tester) async {
    final h = Harness();
    await h.pump(tester);

    await tester.tap(find.byTooltip('Modifier le nom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Ana Ndiaye');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(h.server.me['name'], 'Ana Ndiaye');
    expect(find.text('Ana Ndiaye'), findsOneWidget);
    expect(find.text('Nom mis à jour'), findsOneWidget);
  });

  testWidgets('refuses an empty name', (tester) async {
    final h = Harness();
    await h.pump(tester);

    await tester.tap(find.text('Modifier le profil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.text('Entrez le nom que verront vos amis.'), findsOneWidget);
    expect(h.server.callsTo('PUT', '/api/users'), 0);
  });

  testWidgets('keeps the sheet open with the reason when the name is refused', (tester) async {
    final h = Harness();
    await h.pump(tester);
    h.server.postStatus = 400;

    await tester.tap(find.byTooltip('Modifier le nom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Ana Ndiaye');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();

    expect(find.textContaining('30 caractères maximum'), findsOneWidget);
    expect(find.text('Enregistrer'), findsOneWidget);
  });

  testWidgets('saves a setting', (tester) async {
    final h = Harness();
    await h.pump(tester);

    await tester.tap(find.text('Partager ma journée'));
    await tester.pumpAndSettle();

    expect(switchValue(tester, 'Partager ma journée'), isFalse);
    expect(h.server.me['share_day'], isFalse);
  });

  testWidgets('puts a setting back and says so when it is not saved', (tester) async {
    final h = Harness();
    await h.pump(tester);
    h.server.postStatus = 500;

    await tester.tap(find.text('Alertes de proximité'));
    await tester.pumpAndSettle();

    expect(switchValue(tester, 'Alertes de proximité'), isTrue);
    expect(find.text('Le réglage n\'a pas été enregistré. Réessayez.'), findsOneWidget);
  });

  testWidgets('opens the location settings', (tester) async {
    final h = Harness();
    await h.pump(tester);

    await tester.tap(find.text('Autorisations de localisation'));
    await tester.pump();

    expect(h.permissions.openedSettingsFor, [LocationAccess.granted]);
  });

  testWidgets('signs out', (tester) async {
    final h = Harness();
    await h.pump(tester);

    await tester.ensureVisible(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Se déconnecter'));

    expect(h.signOuts, 1);
  });

  testWidgets('opens the terms and the privacy policy', (tester) async {
    await Harness().pump(tester);

    for (final document in [termsOfUse, privacyPolicy]) {
      await tester.scrollUntilVisible(find.text(document.title), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text(document.title));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, document.title), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('offers to retry when the profile does not load', (tester) async {
    final h = Harness(server: FakeInvitesServer()..failWith = 500);
    await h.pump(tester);

    expect(find.text('Impossible de charger votre profil'), findsOneWidget);
    h.server.failWith = null;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Ana'), findsOneWidget);
  });
}
