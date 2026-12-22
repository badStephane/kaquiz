import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/theme/app_colors.dart';
import 'package:kaquiz/features/friends/data/friends_controller.dart';
import 'package:kaquiz/features/friends/models/friend.dart';
import 'package:kaquiz/features/location/location_heartbeat.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/map/ui/friend_pin.dart';
import 'package:kaquiz/features/map/ui/map_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';
import '../../support/fakes.dart';

class Harness {
  Harness(this.server) {
    heartbeat = LocationHeartbeat(
      permissions: FakeLocationPermissions(access: LocationAccess.granted),
      positions: FakePositionSource(),
      sender: FakeLocationSender(),
      onSessionExpired: () {},
      now: () => clock,
    );
    friends = FriendsController(repository: server.friendsRepository(), onSessionExpired: () {});
  }

  static final start = DateTime(2026, 12, 20, 12);

  final FakeInvitesServer server;
  DateTime clock = start;
  late final LocationHeartbeat heartbeat;
  late final FriendsController friends;
  final selection = ValueNotifier<int?>(null);
  int addTaps = 0;
  final places = FakePlaceNamer({'14.68515,-17.4467': 'Rue 10, Médina'});

  Future<void> pump(WidgetTester tester) async {
    addTearDown(heartbeat.dispose);
    addTearDown(friends.dispose);
    // A phone-sized screen, tall enough for the friend's sheet.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MapScreen(
          heartbeat: heartbeat,
          permissions: FakeLocationPermissions(access: LocationAccess.granted),
          friends: friends,
          selection: selection,
          onAddFriend: () => addTaps++,
          places: places,
        ),
      ),
    ));
    heartbeat.start();
    await friends.refresh();
    await tester.pump();
    await tester.pump();
  }
}

/// Awa sent a position 5 s ago, 850 m from [dakar]; Léa two hours ago;
/// Omar never.
Harness withFriends() => Harness(FakeInvitesServer()
  ..addFriend(2, 'Awa Diop',
      latitude: 14.68515, longitude: -17.4467, at: Harness.start.subtract(const Duration(seconds: 5)))
  ..addFriend(3, 'Léa Bernard', latitude: 14.70, longitude: -17.45, at: Harness.start.subtract(const Duration(hours: 2)))
  ..addFriend(5, 'Omar Fall'));

List<Polyline> polylines(WidgetTester tester) =>
    tester.widgetList<PolylineLayer>(find.byType(PolylineLayer)).expand((layer) => layer.polylines).toList();

void main() {
  testWidgets('pins each friend who sent a position, with how long ago', (tester) async {
    await withFriends().pump(tester);

    expect(find.text('Awa · 5 s'), findsOneWidget);
    expect(find.text('Léa · 2 h'), findsOneWidget);
    expect(find.textContaining('Omar ·'), findsNothing);
  });

  testWidgets('keeps the pins\' times counting between reloads', (tester) async {
    final h = withFriends();
    await h.pump(tester);

    h.clock = h.clock.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Awa · 8 s'), findsOneWidget);
  });

  testWidgets('lists every friend in the strip, those without a position too', (tester) async {
    await withFriends().pump(tester);

    expect(find.text('Ajouter'), findsOneWidget);
    expect(find.text('Awa'), findsOneWidget);
    expect(find.text('Léa'), findsOneWidget);
    expect(find.text('Omar'), findsOneWidget);
  });

  testWidgets('opens a friend\'s sheet from their pin', (tester) async {
    final h = withFriends();
    await h.pump(tester);

    await tester.tap(find.text('Awa · 5 s'));
    await tester.pumpAndSettle();

    expect(h.selection.value, 2);
    expect(find.text('Awa Diop'), findsOneWidget);
    expect(find.text('En ligne · position reçue il y a 5 s'), findsOneWidget);
    expect(find.text('850 m'), findsOneWidget);
    expect(find.text('11:59:55'), findsOneWidget);
    expect(polylines(tester), hasLength(1));
  });

  testWidgets('opens a friend\'s day from their sheet', (tester) async {
    final now = DateTime.now();
    final h = withFriends();
    h.server
      ..addStop(2, latitude: 14.68515, longitude: -17.4467, arrived: now.subtract(const Duration(minutes: 40)))
      ..addStop(2,
          latitude: 14.70,
          longitude: -17.45,
          arrived: now.subtract(const Duration(hours: 3)),
          left: now.subtract(const Duration(hours: 1)));
    await h.pump(tester);
    await tester.tap(find.text('Awa · 5 s'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Voir sa journée'));
    await tester.pumpAndSettle();

    expect(find.text('La journée d\'Awa'), findsOneWidget);
    expect(find.text('Rue 10, Médina'), findsOneWidget);
    expect(find.text('Maintenant'), findsOneWidget);
    expect(find.textContaining('· 40 min'), findsOneWidget);
    expect(find.text('Lieu sans nom'), findsOneWidget);
    expect(find.textContaining('· 2 h'), findsOneWidget);
    expect(h.server.callsTo('GET', '/api/friends/2/history'), 1);
  });

  testWidgets('opens a friend\'s sheet from the strip', (tester) async {
    final h = withFriends();
    await h.pump(tester);

    await tester.tap(find.text('Léa'));
    await tester.pumpAndSettle();

    expect(h.selection.value, 3);
    expect(find.text('Hors ligne · position reçue il y a 2 h'), findsOneWidget);
  });

  testWidgets('opens the sheet when the Amis tab picks a friend', (tester) async {
    final h = withFriends();
    await h.pump(tester);

    h.selection.value = 2;
    await tester.pumpAndSettle();

    expect(find.text('Retirer des amis'), findsOneWidget);
  });

  testWidgets('ignores a friend who has no position yet', (tester) async {
    final h = withFriends();
    await h.pump(tester);

    await tester.tap(find.text('Omar'));
    await tester.pumpAndSettle();

    expect(find.text('Retirer des amis'), findsNothing);
    expect(h.selection.value, isNull);
  });

  testWidgets('clears the selection and the line when the sheet closes', (tester) async {
    final h = withFriends();
    await h.pump(tester);
    h.selection.value = 2;
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(200, 200));
    await tester.pumpAndSettle();

    expect(find.text('Retirer des amis'), findsNothing);
    expect(h.selection.value, isNull);
    expect(polylines(tester), isEmpty);
  });

  testWidgets('removes a friend from the sheet after confirmation', (tester) async {
    final h = withFriends();
    await h.pump(tester);
    h.selection.value = 2;
    await tester.pumpAndSettle();

    await tester.tap(find.text('Retirer des amis'));
    await tester.pumpAndSettle();
    expect(find.text('Retirer Awa Diop ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Retirer'));
    await tester.pumpAndSettle();

    expect(h.server.friends.map((f) => f['id']), isNot(contains(2)));
    expect(find.text('Awa Diop ne fait plus partie de vos amis'), findsOneWidget);
    expect(find.text('Retirer des amis'), findsNothing);
    expect(find.text('Awa · 5 s'), findsNothing);
  });

  testWidgets('closes the sheet when the friend leaves the list', (tester) async {
    final h = withFriends();
    await h.pump(tester);
    h.selection.value = 2;
    await tester.pumpAndSettle();

    h.server.friends = h.server.friends.where((f) => f['id'] != 2).toList();
    await h.friends.refresh();
    await tester.pumpAndSettle();

    expect(find.text('Retirer des amis'), findsNothing);
    expect(h.selection.value, isNull);
  });

  testWidgets('invites to add a friend when there is none', (tester) async {
    final h = Harness(FakeInvitesServer());
    await h.pump(tester);

    expect(find.text('Personne ici pour l\'instant'), findsOneWidget);
    await tester.tap(find.text('Ajouter un ami'));

    expect(h.addTaps, 1);
  });

  testWidgets('shows no panel while the first load fails', (tester) async {
    final h = Harness(FakeInvitesServer()..failWith = 500);
    await h.pump(tester);

    expect(find.text('Personne ici pour l\'instant'), findsNothing);
    expect(find.text('Ajouter'), findsNothing);
  });

  group('pinColorFor', () {
    final now = DateTime(2026, 12, 20, 12);
    Friend friend(int id, {Duration? ago}) => Friend(
          id: id,
          name: 'X',
          avatar: '',
          location: ago == null ? null : FriendLocation(latitude: 0, longitude: 0, recordedAt: now.subtract(ago)),
        );

    test('alternates orange and blue while online', () {
      expect(pinColorFor(friend(2, ago: const Duration(seconds: 5)), now), AppColors.orange);
      expect(pinColorFor(friend(3, ago: const Duration(seconds: 5)), now), AppColors.blue);
    });

    test('greys out a stale or missing position', () {
      expect(pinColorFor(friend(2, ago: const Duration(minutes: 2)), now), stalePinColor);
      expect(pinColorFor(friend(2), now), stalePinColor);
    });
  });
}
