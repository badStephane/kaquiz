import 'package:flutter/foundation.dart';

import '../friends/data/friends_controller.dart';
import '../friends/models/friend.dart';
import '../friends/ui/friend_status.dart';
import '../location/location_heartbeat.dart';

/// A friend close to the user, with how far they are when known.
class ProximityAlert {
  const ProximityAlert({required this.friend, required this.meters});

  final Friend friend;
  final double? meters;
}

/// Watches the friend list and the user's position, and raises an alert
/// when a friend comes within [radiusMeters].
///
/// Only friends who are online count: a stale position says nothing about
/// where they are now. A coarse own position (vaguer than the radius) is
/// not trusted either. Each friend raises at most one alert per [cooldown].
/// An alert goes away by itself when the friend moves out of the radius.
class ProximityWatcher extends ChangeNotifier {
  ProximityWatcher({
    required this._friends,
    required this._heartbeat,
    required this._settings,
    required this._isEnabled,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _sources.addListener(check);
    check();
  }

  static const radiusMeters = 500.0;
  static const cooldown = Duration(hours: 1);

  final FriendsController _friends;
  final LocationHeartbeat _heartbeat;

  /// Notifies when [_isEnabled] may have changed.
  final Listenable _settings;
  final bool Function() _isEnabled;
  final DateTime Function() _now;

  late final Listenable _sources = Listenable.merge([_friends, _heartbeat, _settings]);

  /// Friends waiting to be shown, the first one on screen.
  List<int> _queue = const [];
  final Map<int, DateTime> _alertedAt = {};

  /// The alert on screen, with the friend's latest position, or null.
  ProximityAlert? get current {
    for (final id in _queue) {
      final friend = _friendWithId(id);
      if (friend != null) return ProximityAlert(friend: friend, meters: distanceTo(friend, _heartbeat.position));
    }
    return null;
  }

  /// Hides the alert on screen. That friend stays quiet for [cooldown].
  void dismiss() {
    if (_queue.isEmpty) return;
    _queue = List.unmodifiable(_queue.skip(1));
    notifyListeners();
  }

  /// Looks for friends who came close, and drops those who left. Runs on
  /// every change of the friend list, the position or the setting.
  @visibleForTesting
  void check() {
    final queue = _isEnabled() ? _nextQueue() : const <int>[];
    final isChanged = !listEquals(queue, _queue);
    _queue = List.unmodifiable(queue);
    // While an alert shows, its distance and time follow each reload.
    if (isChanged || _queue.isNotEmpty) notifyListeners();
  }

  List<int> _nextQueue() {
    final me = _heartbeat.position;
    final known = {for (final friend in _friends.friends) friend.id};
    final queue = _queue.where(known.contains).toList();
    // Without a position precise enough, nobody can be judged near or far.
    if (me == null || me.accuracy > radiusMeters) return queue;
    final now = _now();
    queue.removeWhere((id) => !_isNear(_friendWithId(id)!, now));
    for (final friend in _friends.friends) {
      if (queue.contains(friend.id) || !_isNear(friend, now)) continue;
      final last = _alertedAt[friend.id];
      if (last != null && now.difference(last) < cooldown) continue;
      _alertedAt[friend.id] = now;
      queue.add(friend.id);
    }
    return queue;
  }

  bool _isNear(Friend friend, DateTime now) {
    if (!isOnline(friend, now)) return false;
    final meters = distanceTo(friend, _heartbeat.position);
    return meters != null && meters <= radiusMeters;
  }

  Friend? _friendWithId(int id) {
    for (final friend in _friends.friends) {
      if (friend.id == id) return friend;
    }
    return null;
  }

  @override
  void dispose() {
    _sources.removeListener(check);
    super.dispose();
  }
}
