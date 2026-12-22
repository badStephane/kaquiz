import 'package:flutter/foundation.dart';

import '../../../core/api/action_outcome.dart';
import '../../../core/api/api_exception.dart';
import '../models/me.dart';
import 'profile_repository.dart';

enum ProfileStatus { loading, ready, failed }

/// The signed-in user's profile and settings, for the Profil tab.
class ProfileController extends ChangeNotifier {
  ProfileController({required this._repository, required this._onSessionExpired});

  final ProfileRepository _repository;
  final VoidCallback _onSessionExpired;

  ProfileStatus _status = ProfileStatus.loading;
  Me? _me;
  bool _isSavingName = false;
  Set<_Setting> _savingSettings = const {};
  bool _isDisposed = false;

  ProfileStatus get status => _status;
  Me? get me => _me;
  bool get isSavingName => _isSavingName;
  bool get isSavingProximityAlerts => _savingSettings.contains(_Setting.proximityAlerts);
  bool get isSavingShareDay => _savingSettings.contains(_Setting.shareDay);

  /// Loads the profile. A failure keeps the profile already shown.
  Future<void> load() async {
    try {
      _me = await _repository.fetchMe();
      _status = ProfileStatus.ready;
    } on ApiException catch (e) {
      if (e.statusCode == 401) return _onSessionExpired();
      if (_me == null) _status = ProfileStatus.failed;
    }
    _notify();
  }

  /// Shows the spinner again, then loads.
  Future<void> retry() {
    _status = ProfileStatus.loading;
    _notify();
    return load();
  }

  /// Saves [name]. Returns null when it is saved (or the session ended),
  /// otherwise what went wrong, for the user.
  Future<String?> rename(String name) async {
    if (_isSavingName) return null;
    _isSavingName = true;
    _notify();
    try {
      _me = await _repository.updateName(name);
      return null;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        _onSessionExpired();
        return null;
      }
      return switch (e.statusCode) {
        null => 'Impossible de joindre le serveur. Vérifiez votre connexion et réessayez.',
        400 => 'Ce nom n\'est pas accepté. ${Me.maxNameLength} caractères maximum.',
        _ => 'L\'enregistrement a échoué. Réessayez.',
      };
    } finally {
      _isSavingName = false;
      _notify();
    }
  }

  /// Turns proximity alerts on or off. The switch moves at once and goes
  /// back if the change is not saved.
  Future<ActionOutcome> setProximityAlerts(bool isOn) => _saveSetting(_Setting.proximityAlerts, isOn);

  /// Shares the day's places with friends, or stops.
  Future<ActionOutcome> setShareDay(bool isOn) => _saveSetting(_Setting.shareDay, isOn);

  Future<ActionOutcome> _saveSetting(_Setting setting, bool isOn) async {
    final me = _me;
    if (me == null || _savingSettings.contains(setting)) return ActionOutcome.failed;
    _me = setting.apply(me, isOn);
    _savingSettings = {..._savingSettings, setting};
    _notify();
    Me? saved;
    final outcome = await ActionOutcome.of(() async {
      saved = await switch (setting) {
        _Setting.proximityAlerts => _repository.updateSettings(proximityAlerts: isOn),
        _Setting.shareDay => _repository.updateSettings(shareDay: isOn),
      };
    });
    _savingSettings = _savingSettings.where((s) => s != setting).toSet();
    final current = _me;
    switch (outcome) {
      // Keeps the other setting as shown: it may be on its way too.
      case ActionOutcome.done when current != null:
        _me = saved!.copyWith(
          proximityAlerts: setting == _Setting.proximityAlerts ? null : current.proximityAlerts,
          shareDay: setting == _Setting.shareDay ? null : current.shareDay,
        );
      case ActionOutcome.sessionExpired:
        _onSessionExpired();
      case _ when current != null:
        _me = setting.apply(current, !isOn);
      case _:
    }
    _notify();
    return outcome;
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

enum _Setting {
  proximityAlerts,
  shareDay;

  Me apply(Me me, bool isOn) => switch (this) {
        proximityAlerts => me.copyWith(proximityAlerts: isOn),
        shareDay => me.copyWith(shareDay: isOn),
      };
}
