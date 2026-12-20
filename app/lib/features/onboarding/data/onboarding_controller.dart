import 'package:flutter/foundation.dart';

import 'onboarding_store.dart';

enum OnboardingStatus { unknown, needed, done }

/// Whether the signed-in user still has to go through onboarding.
class OnboardingController extends ChangeNotifier {
  OnboardingController(this._store);

  final OnboardingStore _store;

  OnboardingStatus _status = OnboardingStatus.unknown;

  OnboardingStatus get status => _status;

  /// Reads the stored flag. If it cannot be read, onboarding is shown again:
  /// that is harmless, unlike skipping it.
  Future<void> load() async {
    try {
      _set(await _store.isDone() ? OnboardingStatus.done : OnboardingStatus.needed);
    } catch (error, stack) {
      _report(error, stack, 'while reading the onboarding flag');
      _set(OnboardingStatus.needed);
    }
  }

  /// Ends onboarding. The screen moves on even if the flag cannot be saved;
  /// the user would only see onboarding again at the next launch.
  Future<void> complete() async {
    _set(OnboardingStatus.done);
    try {
      await _store.markDone();
    } catch (error, stack) {
      _report(error, stack, 'while saving the onboarding flag');
    }
  }

  /// Forgets onboarding when the session ends, so the next user sees it.
  Future<void> reset() async {
    _status = OnboardingStatus.unknown;
    try {
      await _store.clear();
    } catch (error, stack) {
      _report(error, stack, 'while clearing the onboarding flag');
    }
  }

  void _set(OnboardingStatus status) {
    _status = status;
    notifyListeners();
  }

  static void _report(Object error, StackTrace stack, String context) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'onboarding',
      context: ErrorDescription(context),
    ));
  }
}
