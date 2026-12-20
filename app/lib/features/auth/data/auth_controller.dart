import 'package:flutter/foundation.dart';

import 'auth_failure.dart';
import 'auth_repository.dart';

enum AuthStatus { unknown, signedOut, signingIn, signedIn }

/// The app's session state, for the UI to listen to.
class AuthController extends ChangeNotifier {
  AuthController(this._repository);

  final AuthRepository _repository;

  AuthStatus _status = AuthStatus.unknown;
  AuthFailureReason? _failure;

  AuthStatus get status => _status;

  /// Why the last sign-in failed, until the next attempt.
  AuthFailureReason? get failure => _failure;

  /// Restores a stored session at launch.
  Future<void> restore() async {
    try {
      final token = await _repository.currentToken();
      _set(token == null || token.isEmpty ? AuthStatus.signedOut : AuthStatus.signedIn);
    } catch (error, stack) {
      _report(error, stack, 'while reading the stored session');
      _set(AuthStatus.signedOut);
    }
  }

  Future<void> signIn() async {
    if (_status == AuthStatus.signingIn) return;
    _failure = null;
    _set(AuthStatus.signingIn);
    try {
      final signedIn = await _repository.signInWithGoogle();
      _set(signedIn ? AuthStatus.signedIn : AuthStatus.signedOut);
    } on AuthFailure catch (e) {
      _failure = e.reason;
      _set(AuthStatus.signedOut);
    } catch (error, stack) {
      _report(error, stack, 'while signing in');
      _failure = AuthFailureReason.unknown;
      _set(AuthStatus.signedOut);
    }
  }

  Future<void> signOut() async {
    await _repository.signOut();
    _failure = null;
    _set(AuthStatus.signedOut);
  }

  void _set(AuthStatus status) {
    _status = status;
    notifyListeners();
  }

  static void _report(Object error, StackTrace stack, String context) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'auth',
      context: ErrorDescription(context),
    ));
  }
}
