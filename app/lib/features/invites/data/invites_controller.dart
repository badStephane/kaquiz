import 'package:flutter/foundation.dart';

import '../../../core/api/action_outcome.dart';
import '../../../core/api/api_exception.dart';
import '../models/invite.dart';
import 'invites_repository.dart';

enum InvitesStatus { loading, ready, failed }

/// The pending requests, shared by the Demandes and Ajouter tabs and the
/// tab bar's badge.
class InvitesController extends ChangeNotifier {
  InvitesController({required this._repository, required this._onSessionExpired});

  final InvitesRepository _repository;
  final VoidCallback _onSessionExpired;

  InvitesStatus _status = InvitesStatus.loading;
  Invites _invites = const Invites();
  Set<int> _busy = const {};
  bool _isDisposed = false;

  InvitesStatus get status => _status;
  List<IncomingInvite> get incoming => _invites.incoming;
  List<OutgoingInvite> get outgoing => _invites.outgoing;

  /// Whether an answer to [senderId]'s request is on its way.
  bool isBusy(int senderId) => _busy.contains(senderId);

  /// Reloads the lists. A failure keeps the last lists on screen, and shows
  /// the error only when there is nothing to show.
  Future<void> refresh() async {
    try {
      _invites = await _repository.fetchInvites();
      _status = InvitesStatus.ready;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        _expire();
        return;
      }
      if (_status != InvitesStatus.ready) _status = InvitesStatus.failed;
    }
    _notify();
  }

  /// Shows the error state's spinner again, then reloads.
  Future<void> retry() {
    _status = InvitesStatus.loading;
    _notify();
    return refresh();
  }

  Future<ActionOutcome> accept(int senderId) => _answer(senderId, _repository.accept);

  Future<ActionOutcome> decline(int senderId) => _answer(senderId, _repository.decline);

  /// Sends a request to [userId]. Errors are left to the caller, whose
  /// wording depends on the screen.
  Future<void> send(int userId) async {
    await _repository.send(userId);
    await refresh();
  }

  Future<ActionOutcome> _answer(int senderId, Future<void> Function(int) call) async {
    if (isBusy(senderId)) return ActionOutcome.failed;
    _setBusy(senderId, true);
    final outcome = await _run(() => call(senderId));
    _setBusy(senderId, false);
    if (outcome == ActionOutcome.done || outcome == ActionOutcome.gone) {
      _invites = Invites(
        incoming: List.unmodifiable(incoming.where((invite) => invite.sender.id != senderId)),
        outgoing: outgoing,
      );
      _notify();
      await refresh();
    }
    return outcome;
  }

  Future<ActionOutcome> _run(Future<void> Function() call) async {
    final outcome = await ActionOutcome.of(call);
    if (outcome == ActionOutcome.sessionExpired) _expire();
    return outcome;
  }

  ActionOutcome _expire() {
    _onSessionExpired();
    return ActionOutcome.sessionExpired;
  }

  void _setBusy(int senderId, bool isBusy) {
    _busy = isBusy ? {..._busy, senderId} : (_busy.toSet()..remove(senderId));
    _notify();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
