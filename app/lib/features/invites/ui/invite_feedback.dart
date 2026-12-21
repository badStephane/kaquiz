import '../../../core/api/action_outcome.dart';

/// What to tell the user after a failed action, or null when nothing should
/// be said (done is worded by the caller; an expired session signs out).
String? messageFor(ActionOutcome outcome) => switch (outcome) {
      ActionOutcome.gone => 'Cette demande n\'existe plus.',
      ActionOutcome.offline => 'Impossible de joindre le serveur. Vérifiez votre connexion.',
      ActionOutcome.failed => 'L\'action a échoué. Réessayez.',
      ActionOutcome.done || ActionOutcome.sessionExpired => null,
    };
