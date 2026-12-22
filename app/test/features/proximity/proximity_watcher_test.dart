import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/friends/data/friends_controller.dart';
import 'package:kaquiz/features/location/location_heartbeat.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/proximity/proximity_watcher.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_invites_server.dart';
import '../../support/fakes.dart';

/// About 310 m south of [dakar].
const nearLatitude = 14.6900;

/// About 1.1 km north of [dakar].
const farLatitude = 14.7028;

class Setup {
  Setup({DevicePosition me = dakar}) : positions = FakePositionSource(position: me) {
    heartbeat = LocationHeartbeat(
      permissions: FakeLocationPermissions(access: LocationAccess.granted),
      positions: positions,
      sender: FakeLocationSender(),
      onSessionExpired: () {},
      now: () => clock,
    );
    friends = FriendsController(repository: server.friendsRepository(), onSessionExpired: () {});
    watcher = ProximityWatcher(
      friends: friends,
      heartbeat: heartbeat,
      settings: isEnabled,
      isEnabled: () => isEnabled.value,
      now: () => clock,
    );
  }

  final server = FakeInvitesServer();
  final FakePositionSource positions;
  final isEnabled = ValueNotifier(true);
  DateTime clock = DateTime(2026, 12, 20, 12);
  late final LocationHeartbeat heartbeat;
  late final FriendsController friends;
  late final ProximityWatcher watcher;

  /// A friend who sent [latitude] (on [dakar]'s meridian) [ago].
  void friendAt(int id, String name, double latitude, {Duration ago = const Duration(seconds: 5)}) =>
      server.addFriend(id, name, latitude: latitude, longitude: dakar.longitude, at: clock.subtract(ago));

  /// Gets the user's position and the friend list, as the app does.
  Future<void> start() async {
    addTearDown(watcher.dispose);
    addTearDown(heartbeat.dispose);
    addTearDown(friends.dispose);
    heartbeat.start();
    await friends.refresh();
    await pumpEventQueue();
  }

  Future<void> reload() async {
    await friends.refresh();
    await pumpEventQueue();
  }
}

void main() {
  test('alerts when an online friend is within 500 m', () async {
    final s = Setup()..friendAt(2, 'Awa Diop', nearLatitude);
    await s.start();

    final alert = s.watcher.current;
    expect(alert?.friend.name, 'Awa Diop');
    expect(alert?.meters, closeTo(310, 10));
  });

  test('ignores a friend who is far, stale or has no position', () async {
    final s = Setup()
      ..friendAt(2, 'Awa Diop', farLatitude)
      ..friendAt(3, 'Léa Bernard', nearLatitude, ago: const Duration(minutes: 5));
    s.server.addFriend(5, 'Omar Fall');
    await s.start();

    expect(s.watcher.current, isNull);
  });

  test('stays quiet while alerts are off, and drops the one shown when turned off', () async {
    final s = Setup()..friendAt(2, 'Awa Diop', nearLatitude);
    s.isEnabled.value = false;
    await s.start();
    expect(s.watcher.current, isNull);

    s.isEnabled.value = true;
    expect(s.watcher.current?.friend.id, 2);

    s.isEnabled.value = false;
    expect(s.watcher.current, isNull);
  });

  test('does not trust a coarse own position', () async {
    final s = Setup(me: const DevicePosition(latitude: 14.6928, longitude: -17.4467, accuracy: 3000))
      ..friendAt(2, 'Awa Diop', nearLatitude);
    await s.start();

    expect(s.watcher.current, isNull);
  });

  test('shows friends one at a time', () async {
    final s = Setup()
      ..friendAt(2, 'Awa Diop', nearLatitude)
      ..friendAt(3, 'Ibrahima Sarr', nearLatitude);
    await s.start();
    expect(s.watcher.current?.friend.id, 2);

    s.watcher.dismiss();

    expect(s.watcher.current?.friend.id, 3);
  });

  test('alerts at most once an hour per friend', () async {
    final s = Setup()..friendAt(2, 'Awa Diop', nearLatitude);
    await s.start();
    s.watcher.dismiss();

    s.clock = s.clock.add(const Duration(minutes: 30));
    s.server.friends = [];
    s.friendAt(2, 'Awa Diop', nearLatitude);
    await s.reload();
    expect(s.watcher.current, isNull);

    s.clock = s.clock.add(const Duration(minutes: 31));
    s.server.friends = [];
    s.friendAt(2, 'Awa Diop', nearLatitude);
    await s.reload();
    expect(s.watcher.current?.friend.id, 2);
  });

  test('drops the alert when the friend moves away', () async {
    final s = Setup()..friendAt(2, 'Awa Diop', nearLatitude);
    await s.start();

    s.server.friends = [];
    s.friendAt(2, 'Awa Diop', farLatitude);
    await s.reload();

    expect(s.watcher.current, isNull);
  });

  test('drops the alert when the friend leaves the list', () async {
    final s = Setup()..friendAt(2, 'Awa Diop', nearLatitude);
    await s.start();

    s.server.friends = [];
    await s.reload();

    expect(s.watcher.current, isNull);
  });
}
