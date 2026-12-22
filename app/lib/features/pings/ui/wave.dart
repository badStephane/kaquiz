import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_feedback.dart';
import '../data/pings_controller.dart';

/// Waves at a friend and says how it went.
Future<void> waveAt(
  BuildContext context,
  PingsController controller, {
  required int friendId,
  required String name,
}) async {
  final outcome = await controller.wave(friendId);
  if (!context.mounted) return;
  final message = switch (outcome) {
    WaveOutcome.sent => 'Vous avez fait signe à $name',
    WaveOutcome.tooSoon => 'Vous avez déjà fait signe à $name il y a moins d\'une minute.',
    WaveOutcome.notFriend => '$name ne fait plus partie de vos amis.',
    WaveOutcome.offline => 'Impossible de joindre le serveur. Vérifiez votre connexion.',
    WaveOutcome.failed => 'Le signe n\'est pas parti. Réessayez.',
    WaveOutcome.sessionExpired => null,
  };
  if (message != null) showAppSnack(context, message, isSuccess: outcome == WaveOutcome.sent);
}

/// The "Faire signe" button, busy while the wave is on its way.
class WaveButton extends StatelessWidget {
  const WaveButton({
    super.key,
    required this.controller,
    required this.friendId,
    required this.name,
    this.label = 'Faire signe',
    this.onWaved,
  });

  final PingsController controller;
  final int friendId;
  final String name;
  final String label;

  /// Called once the wave has ended, whatever the outcome.
  final VoidCallback? onWaved;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isWaving = controller.isWaving(friendId);
        return FilledButton.icon(
          onPressed: isWaving
              ? null
              : () async {
                  await waveAt(context, controller, friendId: friendId, name: name);
                  onWaved?.call();
                },
          icon: isWaving
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.waving_hand_outlined),
          label: Text(label),
        );
      },
    );
  }
}
