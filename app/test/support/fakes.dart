import 'package:kaquiz/features/auth/data/google_id_token_source.dart';
import 'package:kaquiz/features/auth/data/token_store.dart';

/// Stands in for Google Sign-In: returns [idToken] (null means the user
/// cancelled), or throws [error].
class FakeGoogleIdTokenSource implements GoogleIdTokenSource {
  FakeGoogleIdTokenSource({this.idToken = 'google-id-token', this.error});

  String? idToken;
  Object? error;
  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<String?> signIn() async {
    signInCalls++;
    final error = this.error;
    if (error != null) throw error;
    return idToken;
  }

  @override
  Future<void> signOut() async => signOutCalls++;
}

/// Keeps the token in memory instead of the platform's secure storage.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);

  String? token;
  Object? readError;

  @override
  Future<String?> read() async {
    final error = readError;
    if (error != null) throw error;
    return token;
  }

  @override
  Future<void> write(String token) async => this.token = token;

  @override
  Future<void> clear() async => token = null;
}
