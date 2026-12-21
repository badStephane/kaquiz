import 'package:latlong2/latlong.dart';

import '../../../core/format/distance.dart';
import '../../../core/format/time_ago.dart';
import '../../location/location_service.dart';
import '../models/friend.dart';

/// A position sent this recently counts as "En ligne": friends send one
/// every 5 seconds while the app is open. There is no presence otherwise.
const onlineWindow = Duration(minutes: 1);

const _distance = Distance();

/// The line under a friend's name: "En ligne · 850 m", "Vue il y a 2 h ·
/// 3,4 km", "Pas encore de position". The distance needs [me].
String friendStatus(Friend friend, {required DevicePosition? me, required DateTime now}) {
  final location = friend.location;
  if (location == null) return 'Pas encore de position';
  final seen = now.difference(location.recordedAt) < onlineWindow
      ? 'En ligne'
      : 'Vue il y a ${shortTimeAgo(location.recordedAt, now)}';
  if (me == null) return seen;
  final meters = _distance.as(
    LengthUnit.Meter,
    LatLng(me.latitude, me.longitude),
    LatLng(location.latitude, location.longitude),
  );
  return '$seen · ${formatDistance(meters)}';
}
