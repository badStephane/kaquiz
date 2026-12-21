import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/friends/data/friends_controller.dart';
import 'package:kaquiz/features/location/location_heartbeat.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/map/ui/map_screen.dart';
import 'package:kaquiz/features/map/ui/map_tiles.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';
import '../../support/fakes.dart';

class MapHarness {
  MapHarness({LocationAccess access = LocationAccess.granted}) : permissions = FakeLocationPermissions(access: access) {
    heartbeat = LocationHeartbeat(
      permissions: permissions,
      positions: positions,
      sender: sender,
      onSessionExpired: () {},
      now: () => clock,
    );
  }

  DateTime clock = DateTime(2026, 12, 20, 12);

  final FakeLocationPermissions permissions;
  final positions = FakePositionSource();
  final sender = FakeLocationSender();
  late final LocationHeartbeat heartbeat;
  final friends = FriendsController(repository: FakeInvitesServer().friendsRepository(), onSessionExpired: () {});
  final selection = ValueNotifier<int?>(null);

  Future<void> pump(WidgetTester tester, {MapTiles? tiles, ThemeMode themeMode = ThemeMode.light}) async {
    addTearDown(heartbeat.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: themeMode,
      home: Scaffold(
        body: MapScreen(
          heartbeat: heartbeat,
          permissions: permissions,
          friends: friends,
          selection: selection,
          onAddFriend: () {},
          tiles: tiles,
        ),
      ),
    ));
    heartbeat.start();
    await tester.pump();
    await tester.pump();
  }
}

/// flutter_map keeps its layers out of the semantics tree, so the marker is
/// found by its widget.
Finder get ownPosition =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Votre position');

void main() {
  testWidgets('shows the user on the map once the position is sent', (tester) async {
    final h = MapHarness();
    await h.pump(tester);

    expect(find.text('Vous êtes sur la carte'), findsOneWidget);
    expect(find.text('Position envoyée il y a 0 s'), findsOneWidget);
    expect(ownPosition, findsOneWidget);
    expect(find.byTooltip('Centrer sur ma position'), findsOneWidget);
  });

  testWidgets('counts the seconds since the last send', (tester) async {
    final h = MapHarness();
    await h.pump(tester);
    h.heartbeat.stop();

    h.clock = h.clock.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));

    expect(find.textContaining('il y a 3 s'), findsOneWidget);
  });

  testWidgets('asks for permission from the card when it was refused', (tester) async {
    final h = MapHarness(access: LocationAccess.denied)..permissions.afterRequest = LocationAccess.granted;
    await h.pump(tester);

    expect(find.text('Vos amis ne vous voient pas'), findsOneWidget);
    expect(ownPosition, findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Autoriser'));
    await tester.pump();
    await tester.pump();

    expect(h.permissions.requestCalls, 1);
    expect(find.text('Vous êtes sur la carte'), findsOneWidget);
  });

  testWidgets('sends the user to the settings after a permanent refusal', (tester) async {
    final h = MapHarness(access: LocationAccess.deniedForever);
    await h.pump(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Réglages'));
    await tester.pump();

    expect(h.permissions.openedSettingsFor, [LocationAccess.deniedForever]);
  });

  testWidgets('offers to turn the location service on', (tester) async {
    final h = MapHarness(access: LocationAccess.serviceDisabled);
    await h.pump(tester);

    expect(find.text('Localisation désactivée'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Activer'));
    await tester.pump();

    expect(h.permissions.openedSettingsFor, [LocationAccess.serviceDisabled]);
  });

  testWidgets('says when the server cannot be reached', (tester) async {
    final h = MapHarness();
    h.sender.error = const ApiException.network();
    await h.pump(tester);

    expect(find.text('Hors connexion'), findsOneWidget);
    expect(find.textContaining('pas encore été envoyée'), findsOneWidget);
  });

  testWidgets('says when there is no fix', (tester) async {
    final h = MapHarness();
    h.positions.error = StateError('timeout');
    await h.pump(tester);

    expect(find.text('Position introuvable'), findsOneWidget);
  });

  testWidgets('draws CARTO tiles and credits them', (tester) async {
    await MapHarness().pump(tester, tiles: MapTiles.fromApiKey('test-key'));

    final layer = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(layer.urlTemplate, contains('basemaps.cartocdn.com/rastertiles/voyager/'));
    expect(find.text('© OpenStreetMap contributors © CARTO'), findsOneWidget);
  });

  testWidgets('draws the dark labels on their own layer, above the base map', (tester) async {
    await MapHarness().pump(tester, tiles: MapTiles.fromApiKey('test-key'), themeMode: ThemeMode.dark);

    final layers = tester.widgetList<TileLayer>(find.byType(TileLayer)).map((l) => l.urlTemplate).toList();
    expect(layers, hasLength(2));
    expect(layers.first, contains('/dark_nolabels/'));
    expect(layers.last, contains('/dark_only_labels/'));
  });

  testWidgets('draws no tiles and no attribution without a tile source', (tester) async {
    final h = MapHarness();
    await h.pump(tester);

    expect(find.byType(TileLayer), findsNothing);
    expect(find.textContaining('OpenStreetMap'), findsNothing);
  });
}
