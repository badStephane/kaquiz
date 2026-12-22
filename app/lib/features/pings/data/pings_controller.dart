import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import 'pings_repository.dart';

/// How a wave ended.
enum WaveOutcome { sent, tooSoon, notFriend, offline, failed, sessionExpired }

/// Pings received, polled every [pollInterval] while the app is on screen
/// (between [start] and [stop]), and waves sent.
///
/// Received pings wait in line and show one at a time: [current]. Several
/// pings from the same friend show once, as the newest.
class PingsController extends ChangeNotifier {
  PingsController({required this._repository, required this._onSessionExpired});

  /// The same pace as the friend list.
  static const pollInterval = Duration(seconds: 5);

  final PingsRepository _repository;
  final VoidCallback _onSessionExpired;

  Timer? _poll;
  bool _isDisposed = false;
  bool _isFetching = false;

  /// The newest ping seen, by the server's clock: the next `since`.
  DateTime? _since;
  final Set<int> _seen = {};
  List<Ping> _waiting = const [];
  Set<int> _waving = const {};

  /// The ping to show, or null.
  Ping? get current => _waiting.firstOrNull;

  /// Whether a wave at [friendId] is on its way.
  bool isWaving(int friendId) => _waving.contains(friendId);

  /// Fetches now, then every [pollInterval] until [stop].
  void start() {
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) => refresh());
    refresh();
  }

  void stop() {
    _poll?.cancel();
    _poll = null;
  }

  /// Fetches the pings received since the last one seen. A failure waits
  /// for the next tick.
  Future<void> refresh() async {
    if (_isFetching) return;
    _isFetching = true;
    try {
      final pings = await _repository.fetch(since: _since);
      _receive(pings);
    } on ApiException catch (e) {
      if (e.statusCode == 401) _expire();
    } finally {
      _isFetching = false;
    }
  }

  void _receive(List<Ping> pings) {
    final waiting = [..._waiting];
    // The server sends the newest first; they join the line oldest first.
    for (final ping in pings.reversed) {
      final since = _since;
      if (since == null || ping.createdAt.isAfter(since)) _since = ping.createdAt;
      if (!_seen.add(ping.id)) continue;
      final index = waiting.indexWhere((p) => p.sender.id == ping.sender.id);
      if (index >= 0) {
        waiting[index] = ping;
      } else {
        waiting.add(ping);
      }
    }
    if (listEquals(waiting, _waiting)) return;
    _waiting = List.unmodifiable(waiting);
    _notify();
  }

  /// Hides the ping on screen.
  void dismiss() {
    if (_waiting.isEmpty) return;
    _waiting = List.unmodifiable(_waiting.skip(1));
    _notify();
  }

  /// Waves at [friendId].
  Future<WaveOutcome> wave(int friendId) async {
    if (isWaving(friendId)) return WaveOutcome.failed;
    _waving = {..._waving, friendId};
    _notify();
    final outcome = await _send(friendId);
    _waving = _waving.where((id) => id != friendId).toSet();
    _notify();
    if (outcome == WaveOutcome.sessionExpired) _expire();
    return outcome;
  }

  Future<WaveOutcome> _send(int friendId) async {
    try {
      await _repository.send(friendId);
      return WaveOutcome.sent;
    } on ApiException catch (e) {
      return switch (e.statusCode) {
        401 => WaveOutcome.sessionExpired,
        404 => WaveOutcome.notFriend,
        429 => WaveOutcome.tooSoon,
        null => WaveOutcome.offline,
        _ => WaveOutcome.failed,
      };
    }
  }

  void _expire() {
    stop();
    _onSessionExpired();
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
