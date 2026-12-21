import 'package:material_ui/material_ui.dart';

import '../../../core/api/action_outcome.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/friends_controller.dart';
import '../models/friend.dart';

/// Asks before removing [friend], removes them, and says how it went.
/// Returns whether [friend] is no longer a friend.
Future<bool> confirmAndRemoveFriend(BuildContext context, FriendsController controller, Friend friend) async {
  final isConfirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _RemoveSheet(friend: friend),
  );
  if (isConfirmed != true || !context.mounted) return false;
  final outcome = await controller.remove(friend.id);
  if (!context.mounted) return false;
  final message = switch (outcome) {
    ActionOutcome.done || ActionOutcome.gone => '${friend.displayName} ne fait plus partie de vos amis',
    ActionOutcome.offline => 'Impossible de joindre le serveur. Vérifiez votre connexion.',
    ActionOutcome.failed => 'Le retrait a échoué. Réessayez.',
    ActionOutcome.sessionExpired => null,
  };
  if (message != null) showAppSnack(context, message, isSuccess: outcome == ActionOutcome.done);
  return outcome == ActionOutcome.done || outcome == ActionOutcome.gone;
}

class _RemoveSheet extends StatelessWidget {
  const _RemoveSheet({required this.friend});

  final Friend friend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: UserAvatar(name: friend.name, avatarUrl: friend.avatar, size: 64)),
            const SizedBox(height: 16),
            Text(
              'Retirer ${friend.displayName} ?',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text(
              'Vous ne verrez plus sa position, et cette personne ne verra plus la vôtre. '
              'Pour la revoir, il faudra renvoyer une demande.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              child: const Text('Retirer'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.surfaceContainerHigh,
                foregroundColor: theme.colorScheme.onSurface,
              ),
              child: const Text('Annuler'),
            ),
          ],
        ),
      ),
    );
  }
}
