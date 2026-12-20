import 'package:google_sign_in/google_sign_in.dart';

import 'auth_failure.dart';

/// Gets a Google ID token for the server. Kept behind an interface so the
/// sign-in flow can be tested without the platform plugin.
abstract interface class GoogleIdTokenSource {
  /// Shows Google's sign-in UI. Returns null when the user cancels; throws
  /// [AuthFailure] otherwise.
  Future<String?> signIn();

  Future<void> signOut();
}

class GoogleSignInIdTokenSource implements GoogleIdTokenSource {
  GoogleSignInIdTokenSource({required this.serverClientId, GoogleSignIn? googleSignIn})
      : _google = googleSignIn ?? GoogleSignIn.instance;

  /// The Web client id, which becomes the token's audience.
  final String serverClientId;
  final GoogleSignIn _google;
  Future<void>? _ready;

  // google_sign_in 7 must be initialized exactly once.
  Future<void> _ensureInitialized() => _ready ??= _google.initialize(serverClientId: serverClientId);

  @override
  Future<String?> signIn() async {
    try {
      await _ensureInitialized();
      final account = await _google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(AuthFailureReason.googleMisconfigured, 'no idToken');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      return switch (e.code) {
        GoogleSignInExceptionCode.canceled || GoogleSignInExceptionCode.interrupted => null,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          throw AuthFailure(AuthFailureReason.googleMisconfigured, e),
        _ => throw AuthFailure(AuthFailureReason.unknown, e),
      };
    }
  }

  @override
  Future<void> signOut() async {
    await _ensureInitialized();
    await _google.signOut();
  }
}
