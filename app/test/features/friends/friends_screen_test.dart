import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/friends/data/friends_controller.dart';
import 'package:kaquiz/features/friends/models/friend.dart';
import 'package:kaquiz/features/friends/ui/friends_screen.dart';
import 'package:kaquiz/features/location/location_heartbeat.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';
import '../../support/fakes.dart';

class Harness {
  Harness(this.server)
      : controller = FriendsController(repository: server.friendsRepository(), onSessionExpired: () {}),
        heartbeat = LocationHeartbeat(
          permissions: FakeLocationPermissions(access: LocationAccess.granted),
          positions: FakePositionSource(),
          sender: FakeLocationSender(),
          onSessionExpired: () {},
        );

  final FakeInvitesServer server;
  final FriendsController controller;
  final LocationHeartbeat heartbeat;
  final List<Friend> shownOnMap = [];
  int addTaps = 0;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FriendsScreen(
          controller: controller,
          heartbeat: heartbeat,
          onAddFriend: () => addTaps++,
          onShowOnMap: shownOnMap.add,
          bottomInset: 0,
        ),
      ),
    ));
    await controller.refresh();
    await tester.pumpAndSettle();
  }
}

Harness withFriends() => Harness(FakeInvitesServer()
  ..addFriend(2, 'Awa Diop', latitude: 14.69, longitude: -17.44)
  ..addFriend(3, 'Léa Bernard', latitude: 14.70, longitude: -17.45, at: DateTime.now().subtract(const Duration(hours: 2)))
  ..addFriend(5, 'Omar Fall'));

void main() {
  testWidgets('lists friends with how recently they were seen', (tester) async {
    await withFriends().pump(tester);

    expect(find.text('Amis'), findsOneWidget);
    expect(find.bySemanticsLabel('3 amis'), findsOneWidget);
    expect(find.text('En ligne'), findsOneWidget);
    expect(find.text('Vue il y a 2 h'), findsOneWidget);
    expect(find.text('Pas encore de position'), findsOneWidget);
    expect(find.text('Touchez un ami pour le voir sur la carte.'), findsOneWidget);
  });

  testWidgets('adds the distance once the user\'s own position is known', (tester) async {
    final harness = withFriends();
    await harness.pump(tester);

    harness.heartbeat.start();
    await tester.pumpAndSettle();

    expect(find.textContaining(RegExp(r'^En ligne · [\d,]+ k?m$')), findsOneWidget);
    harness.heartbeat.dispose();
  });

  testWidgets('filters by name, ignoring case and accents', (tester) async {
    await withFriends().pump(tester);

    await tester.enterText(find.byType(TextField), 'lea');
    await tester.pump();

    expect(find.text('Léa Bernard'), findsOneWidget);
    expect(find.text('Awa Diop'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zz');
    await tester.pump();
    expect(find.text('Aucun ami ne correspond à « zz ».'), findsOneWidget);
  });

  testWidgets('tapping a friend with a position opens the map', (tester) async {
    final harness = withFriends();
    await harness.pump(tester);

    await tester.tap(find.text('Awa Diop'));

    expect(harness.shownOnMap.single.id, 2);
  });

  testWidgets('a friend without a position stays here, with an explanation', (tester) async {
    final harness = withFriends();
    await harness.pump(tester);

    await tester.tap(find.text('Omar Fall'));
    await tester.pump();

    expect(harness.shownOnMap, isEmpty);
    expect(find.text('Omar Fall n\'a pas encore partagé sa position.'), findsOneWidget);
  });

  testWidgets('removes a friend after confirming', (tester) async {
    final harness = withFriends();
    await harness.pump(tester);

    await tester.tap(find.byTooltip('Retirer Awa Diop'));
    await tester.pumpAndSettle();
    expect(find.text('Retirer Awa Diop ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Retirer'));
    await tester.pumpAndSettle();

    expect(harness.server.callsTo('DELETE', '/api/friends/2'), 1);
    expect(find.text('Awa Diop ne fait plus partie de vos amis'), findsOneWidget);
    expect(find.byTooltip('Retirer Awa Diop'), findsNothing);
  });

  testWidgets('cancelling keeps the friend', (tester) async {
    final harness = withFriends();
    await harness.pump(tester);

    await tester.tap(find.byTooltip('Retirer Awa Diop'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Annuler'));
    await tester.pumpAndSettle();

    expect(harness.server.callsTo('DELETE', '/api/friends/2'), 0);
    expect(find.text('Awa Diop'), findsOneWidget);
  });

  testWidgets('without friends, offers to add one', (tester) async {
    final harness = Harness(FakeInvitesServer());
    await harness.pump(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter un ami'));

    expect(find.text('Pas encore d\'amis'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(harness.addTaps, 1);
  });

  testWidgets('a failed first load offers to retry', (tester) async {
    final harness = Harness(FakeInvitesServer()..failWith = 500);
    await harness.pump(tester);
    expect(find.text('Impossible de charger vos amis'), findsOneWidget);

    harness.server
      ..failWith = null
      ..addFriend(2, 'Awa Diop');
    await tester.tap(find.widgetWithText(FilledButton, 'Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Awa Diop'), findsOneWidget);
  });
}
