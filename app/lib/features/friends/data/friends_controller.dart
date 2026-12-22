import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/action_outcome.dart';
import '../../../core/api/api_exception.dart';
import '../../history/models/day_history.dart';
import '../models/friend.dart';
import 'friends_repository.dart';

enum FriendsStatus { loading, ready, failed }

/// The friend list, reloaded every [pollInterval] while the app is on
/// screen (between [start] and [stop]), so positions stay current.
class FriendsController extends ChangeNotifier {
  FriendsController({required this._repository, required this._onSessionExpired});

  /// As often as friends send their position.
  static const pollInterval = Duration(seconds: 5);

  final FriendsRepository _repository;
  final VoidCallback _onSessionExpired;

  FriendsStatus _status = FriendsStatus.loading;
  List<Friend> _friends = const [];
  Set<int> _removing = const {};
  Timer? _poll;
  bool _isDisposed = false;

  /// Bumped by each removal: a reload started before it is out of date.
  int _generation = 0;

  FriendsStatus get status => _status;
  List<Friend> get friends => _friends;

  /// Whether removing [friendId] is on its way.
  bool isRemoving(int friendId) => _removing.contains(friendId);

  /// Loads now, then every [pollInterval] until [stop].
  void start() {
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) => refresh());
    refresh();
  }

  void stop() {
    _poll?.cancel();
    _poll = null;
  }

  /// Reloads the list. A failure keeps the last list, and shows the error
  /// only when there is nothing to show.
  Future<void> refresh() async {
    final generation = _generation;
    try {
      final friends = await _repository.fetchFriends();
      if (generation != _generation) return;
      _friends = friends;
      _status = FriendsStatus.ready;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        _expire();
        return;
      }
      if (_status != FriendsStatus.ready) _status = FriendsStatus.failed;
    }
    _notify();
  }

  /// Shows the spinner again, then reloads.
  Future<void> retry() {
    _status = FriendsStatus.loading;
    _notify();
    return refresh();
  }

  /// Removes [friendId] from the friends, for both users. A friend already
  /// gone (404) leaves the list too.
  Future<ActionOutcome> remove(int friendId) async {
    if (isRemoving(friendId)) return ActionOutcome.failed;
    _setRemoving(friendId, true);
    final outcome = await ActionOutcome.of(() => _repository.remove(friendId));
    _setRemoving(friendId, false);
    switch (outcome) {
      case ActionOutcome.done || ActionOutcome.gone:
        _generation++;
        _friends = List.unmodifiable(_friends.where((friend) => friend.id != friendId));
        _notify();
      case ActionOutcome.sessionExpired:
        _expire();
      case _:
    }
    return outcome;
  }

  /// [friendId]'s day, for the history screen. A 401 ends the session; every
  /// [ApiException] is rethrown for the screen to word.
  Future<DayHistory> fetchDay(int friendId) async {
    try {
      return await _repository.fetchDay(friendId);
    } on ApiException catch (e) {
      if (e.statusCode == 401) _expire();
      rethrow;
    }
  }

  void _expire() {
    stop();
    _onSessionExpired();
  }

  void _setRemoving(int friendId, bool isRemoving) {
    _removing = isRemoving ? {..._removing, friendId} : (_removing.toSet()..remove(friendId));
    _notify();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    stop();
    super.dispose();
  }
}
