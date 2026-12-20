import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import 'auth_failure.dart';
import 'google_id_token_source.dart';
import 'token_store.dart';

/// Signs in with Google, exchanges the ID token for the server's access
/// token (`POST /auth`) and keeps it.
class AuthRepository {
  AuthRepository({
    required this._google,
    required this._api,
    required this._tokens,
  });

  final GoogleIdTokenSource _google;
  final ApiClient _api;
  final TokenStore _tokens;

  Future<String?> currentToken() => _tokens.read();

  /// Returns false when the user cancelled; throws [AuthFailure] on error.
  Future<bool> signInWithGoogle() async {
    final idToken = await _google.signIn();
    if (idToken == null) return false;

    final accessToken = await _exchange(idToken);
    await _tokens.write(accessToken);
    return true;
  }

  Future<String> _exchange(String idToken) async {
    final Map<String, dynamic> body;
    try {
      body = await _api.postJson('/auth', {'id_token': idToken});
    } on ApiException catch (e) {
      throw AuthFailure(_reasonFor(e), e);
    }
    final accessToken = body['access_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw const AuthFailure(AuthFailureReason.unknown, 'no access_token in response');
    }
    return accessToken;
  }

  static AuthFailureReason _reasonFor(ApiException e) => switch (e.statusCode) {
        null => AuthFailureReason.network,
        400 => AuthFailureReason.invalidGoogleToken,
        409 => AuthFailureReason.emailTaken,
        503 => AuthFailureReason.googleUnavailable,
        _ => AuthFailureReason.unknown,
      };

  /// Forgets the token first, so a failing Google sign-out cannot leave the
  /// user signed in.
  Future<void> signOut() async {
    await _tokens.clear();
    try {
      await _google.signOut();
    } catch (_) {
      // The server token is gone; Google's own session does not matter.
    }
  }
}
