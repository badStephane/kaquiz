import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/format/distance.dart';
import 'package:kaquiz/features/friends/models/friend.dart';
import 'package:kaquiz/features/friends/ui/friend_status.dart';
import 'package:kaquiz/features/location/location_service.dart';

final now = DateTime.utc(2026, 12, 21, 10);

/// Dakar, Place de l'Indépendance.
const me = DevicePosition(latitude: 14.6680, longitude: -17.4316, accuracy: 10);

Friend friendAt(double latitude, double longitude, Duration ago) => Friend(
      id: 2,
      name: 'Awa',
      avatar: '',
      location: FriendLocation(latitude: latitude, longitude: longitude, recordedAt: now.subtract(ago)),
    );

void main() {
  test('formats distances like the mockups', () {
    expect(formatDistance(4), '< 10 m');
    expect(formatDistance(846), '850 m');
    expect(formatDistance(1234), '1,2 km');
    expect(formatDistance(9949), '9,9 km');
    expect(formatDistance(34400), '34 km');
  });

  test('a friend without a position says so', () {
    const friend = Friend(id: 5, name: 'Omar', avatar: '');

    expect(friendStatus(friend, me: me, now: now), 'Pas encore de position');
  });

  test('a recent position reads as online, with the distance', () {
    // About 850 m north of the user.
    final friend = friendAt(14.67565, -17.4316, const Duration(seconds: 5));

    expect(friendStatus(friend, me: me, now: now), 'En ligne · 850 m');
  });

  test('an older position reads as last seen', () {
    final friend = friendAt(14.6680, -17.4316, const Duration(hours: 2));

    expect(friendStatus(friend, me: me, now: now), 'Vue il y a 2 h · < 10 m');
  });

  test('without the user\'s own position, leaves the distance out', () {
    final friend = friendAt(14.7, -17.4, const Duration(minutes: 12));

    expect(friendStatus(friend, me: null, now: now), 'Vue il y a 12 min');
  });
}
