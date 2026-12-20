/// Why a sign-in did not succeed, for the screen to explain.
enum AuthFailureReason {
  /// The server could not be reached.
  network,

  /// The server refused the Google token (400).
  invalidGoogleToken,

  /// The Google email already belongs to another account (409).
  emailTaken,

  /// The server could not reach Google (503); trying again later helps.
  googleUnavailable,

  /// Google Sign-In is not set up for this build (client ids, SHA-1).
  googleMisconfigured,

  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.reason, [this.cause]);

  final AuthFailureReason reason;
  final Object? cause;

  @override
  String toString() => 'AuthFailure(${reason.name}${cause == null ? '' : ': $cause'})';
}
