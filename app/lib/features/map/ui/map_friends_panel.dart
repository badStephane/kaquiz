import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../friends/models/friend.dart';
import '../../friends/ui/friend_status.dart';
import 'friend_pin.dart';

/// The card at the bottom of the map: "Ajouter", then every friend. A tap
/// on a friend shows them on the map.
class FriendsStrip extends StatelessWidget {
  const FriendsStrip({
    super.key,
    required this.friends,
    required this.now,
    required this.onSelect,
    required this.onAddFriend,
  });

  static const height = 112.0;

  final List<Friend> friends;
  final DateTime now;
  final ValueChanged<Friend> onSelect;
  final VoidCallback onAddFriend;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: SizedBox(
        height: height,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            _StripItem(
              label: 'Ajouter',
              semanticsLabel: 'Ajouter un ami',
              onTap: onAddFriend,
              child: const _AddCircle(),
            ),
            for (final friend in friends)
              _StripItem(
                label: firstNameOf(friend),
                semanticsLabel: '${friend.displayName}, ${friendStatus(friend, me: null, now: now)}',
                onTap: () => onSelect(friend),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: pinColorFor(friend, now)),
                  child: UserAvatar(name: friend.name, avatarUrl: friend.avatar, size: 50),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StripItem extends StatelessWidget {
  const _StripItem({required this.label, required this.semanticsLabel, required this.onTap, required this.child});

  final String label;
  final String semanticsLabel;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 72,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              child,
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddCircle extends StatelessWidget {
  const _AddCircle();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 2)),
      child: Icon(Icons.add, color: Theme.of(context).colorScheme.onSurface),
    );
  }
}

/// Shown on the map while the user has no friends yet.
class NoFriendsCard extends StatelessWidget {
  const NoFriendsCard({super.key, required this.onAddFriend});

  final VoidCallback onAddFriend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ExcludeSemantics(child: _Circles()),
            const SizedBox(height: 14),
            Text('Personne ici pour l\'instant', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Ajoutez un ami avec son adresse email. Dès qu\'il accepte, vous vous voyez sur la carte.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: onAddFriend, child: const Text('Ajouter un ami')),
          ],
        ),
      ),
    );
  }
}

/// Two friends and a "+", overlapping.
class _Circles extends StatelessWidget {
  const _Circles();

  static const _size = 48.0;
  static const _step = 38.0;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget circle(Color color, {Widget? child}) => Container(
          width: _size,
          height: _size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: surface, width: 3),
          ),
          child: child,
        );
    return Center(
      child: SizedBox(
        width: _size + 2 * _step,
        height: _size,
        child: Stack(
          children: [
            circle(AppColors.orange),
            Positioned(left: _step, child: circle(AppColors.blue)),
            Positioned(
              left: 2 * _step,
              child: circle(
                isDark ? AppColors.darkSurfaceHigh : AppColors.ink,
                child: const Icon(Icons.add, color: Colors.white, size: 22),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rounded, raised card over the map.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(28),
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
