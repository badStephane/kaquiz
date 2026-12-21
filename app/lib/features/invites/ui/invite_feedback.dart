import 'package:material_ui/material_ui.dart';

import '../data/invites_controller.dart';

/// What to tell the user after a failed action, or null when nothing should
/// be said (done is worded by the caller; an expired session signs out).
String? messageFor(InviteOutcome outcome) => switch (outcome) {
      InviteOutcome.gone => 'Cette demande n\'existe plus.',
      InviteOutcome.offline => 'Impossible de joindre le serveur. Vérifiez votre connexion.',
      InviteOutcome.failed => 'L\'action a échoué. Réessayez.',
      InviteOutcome.done || InviteOutcome.sessionExpired => null,
    };

/// The check mark's colour on the dark snack bar.
const _successTint = Color(0xFF8FA6FF);

/// A short message above the tab bar, with a check mark on success.
void showInviteSnack(BuildContext context, String message, {bool isSuccess = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          if (isSuccess) ...[const Icon(Icons.check, color: _successTint), const SizedBox(width: 12)],
          Expanded(child: Text(message)),
        ],
      ),
    ));
}

/// A centred title and explanation, for empty lists and errors.
class InviteMessage extends StatelessWidget {
  const InviteMessage({super.key, required this.title, required this.detail, this.action, this.padding = EdgeInsets.zero});

  final String title;
  final String detail;
  final Widget? action;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (action case final action?) ...[const SizedBox(height: 24), action],
        ],
      ),
    );
  }
}
