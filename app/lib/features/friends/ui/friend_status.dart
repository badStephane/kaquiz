import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart' show DateUtils;

import '../../../core/format/distance.dart';
import '../../../core/format/time_ago.dart';
import '../../location/location_service.dart';
import '../models/friend.dart';

/// A position sent this recently counts as "En ligne": friends send one
/// every 5 seconds while the app is open. There is no presence otherwise.
const onlineWindow = Duration(minutes: 1);

const _distance = Distance();

/// Whether [friend] sent a position within [onlineWindow].
bool isOnline(Friend friend, DateTime now) {
  final location = friend.location;
  return location != null && now.difference(location.recordedAt) < onlineWindow;
}

/// How far [friend] is from [me], in metres, or null when either position
/// is unknown.
double? distanceTo(Friend friend, DevicePosition? me) {
  final location = friend.location;
  if (location == null || me == null) return null;
  return _distance.as(
    LengthUnit.Meter,
    LatLng(me.latitude, me.longitude),
    LatLng(location.latitude, location.longitude),
  );
}

/// The first word of [friend]'s name, for the labels on the map.
String firstNameOf(Friend friend) {
  final words = friend.name.trim().split(RegExp(r'\s+'));
  return words.first.isEmpty ? friend.displayName : words.first;
}

/// When a position was recorded: "19:33:12" today, "hier à 19:33", or
/// "le 12/12 à 19:33" before.
String positionTime(DateTime at, DateTime now) {
  final local = at.toLocal();
  final today = DateUtils.dateOnly(now.toLocal());
  final day = DateUtils.dateOnly(local);
  final clock = '${_two(local.hour)}:${_two(local.minute)}';
  if (day == today) return '$clock:${_two(local.second)}';
  if (day == today.subtract(const Duration(days: 1))) return 'hier à $clock';
  return 'le ${_two(local.day)}/${_two(local.month)} à $clock';
}

String _two(int n) => n.toString().padLeft(2, '0');

/// The line under a friend's name: "En ligne · 850 m", "Vue il y a 2 h ·
/// 3,4 km", "Pas encore de position". The distance needs [me].
String friendStatus(Friend friend, {required DevicePosition? me, required DateTime now}) {
  final location = friend.location;
  if (location == null) return 'Pas encore de position';
  final seen = isOnline(friend, now) ? 'En ligne' : 'Vue il y a ${shortTimeAgo(location.recordedAt, now)}';
  final meters = distanceTo(friend, me);
  return meters == null ? seen : '$seen · ${formatDistance(meters)}';
}
