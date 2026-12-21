import 'api_exception.dart';

/// How an action the user asked for ended (accept, decline, remove...), for
/// the screen to word.
enum ActionOutcome {
  done,

  /// The thing acted on no longer exists (404).
  gone,

  /// The server could not be reached.
  offline,
  failed,

  /// A 401: the app must sign in again.
  sessionExpired;

  /// Runs [call] and sorts how it ended. Only [ApiException] is caught.
  static Future<ActionOutcome> of(Future<void> Function() call) async {
    try {
      await call();
      return done;
    } on ApiException catch (e) {
      return switch (e.statusCode) {
        401 => sessionExpired,
        404 => gone,
        null => offline,
        _ => failed,
      };
    }
  }
}
