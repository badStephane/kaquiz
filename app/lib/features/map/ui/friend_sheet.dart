import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/distance.dart';
import '../../../core/format/time_ago.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../friends/data/friends_controller.dart';
import '../../friends/models/friend.dart';
import '../../friends/ui/friend_status.dart';
import '../../friends/ui/remove_friend.dart';
import '../../location/location_heartbeat.dart';
import '../../pings/data/pings_controller.dart';
import '../../pings/ui/wave.dart';

/// The sheet that opens on a friend from the map: whether they are online,
/// how far they are, when their position was sent, a way to wave at them,
/// to see their day and to remove them.
///
/// It follows the friend list as it reloads, and closes itself when the
/// friend is no longer in it.
class FriendSheet extends StatefulWidget {
  const FriendSheet({
    super.key,
    required this.friendId,
    required this.controller,
    required this.heartbeat,
    required this.clock,
    this.pings,
    this.onShowDay,
  });

  final int friendId;
  final FriendsController controller;

  /// The user's own position, for the distance.
  final LocationHeartbeat heartbeat;

  /// Ticks every second, so "il y a 5 s" keeps counting.
  final ValueListenable<DateTime> clock;

  /// Offers "Faire signe" when given.
  final PingsController? pings;

  /// Offers "Voir sa journée" when given.
  final ValueChanged<Friend>? onShowDay;

  @override
  State<FriendSheet> createState() => _FriendSheetState();
}

class _FriendSheetState extends State<FriendSheet> {
  bool _isClosing = false;

  Friend? get _friend {
    for (final friend in widget.controller.friends) {
      if (friend.id == widget.friendId) return friend;
    }
    return null;
  }

  void _closeLater() {
    if (_isClosing) return;
    _isClosing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.heartbeat, widget.clock]),
      builder: (context, _) {
        final friend = _friend;
        if (friend == null) {
          _closeLater();
          return const SizedBox.shrink();
        }
        return _Content(
          friend: friend,
          now: widget.clock.value,
          meters: distanceTo(friend, widget.heartbeat.position),
          isRemoving: widget.controller.isRemoving(friend.id),
          pings: widget.pings,
          onShowDay: widget.onShowDay == null ? null : () => widget.onShowDay!(friend),
          onRemove: () => confirmAndRemoveFriend(context, widget.controller, friend),
        );
      },
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.friend,
    required this.now,
    required this.meters,
    required this.isRemoving,
    required this.onRemove,
    required this.pings,
    required this.onShowDay,
  });

  final Friend friend;
  final DateTime now;
  final double? meters;
  final bool isRemoving;
  final VoidCallback onRemove;
  final PingsController? pings;
  final VoidCallback? onShowDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final location = friend.location;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                UserAvatar(name: friend.name, avatarUrl: friend.avatar, size: 60),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    friend.displayName,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Presence(friend: friend, now: now),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _Figure(
                    label: 'Distance',
                    value: meters == null ? '—' : formatDistance(meters!),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Figure(
                    label: 'Dernière position',
                    value: location == null ? '—' : positionTime(location.recordedAt, now),
                  ),
                ),
              ],
            ),
            if (pings case final pings?) ...[
              const SizedBox(height: 12),
              WaveButton(controller: pings, friendId: friend.id, name: firstNameOf(friend)),
            ],
            if (onShowDay case final onShowDay?) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onShowDay,
                icon: const Icon(Icons.route_outlined),
                label: const Text('Voir sa journée'),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: isRemoving ? null : onRemove,
              style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
              child: const Text('Retirer des amis'),
            ),
          ],
        ),
      ),
    );
  }
}

/// "En ligne · position reçue il y a 5 s", on blue while online.
class _Presence extends StatelessWidget {
  const _Presence({required this.friend, required this.now});

  final Friend friend;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final location = friend.location;
    final isActive = isOnline(friend, now);
    final text = switch (location) {
      null => 'Pas encore de position',
      final location => '${isActive ? 'En ligne' : 'Hors ligne'} · position reçue il y a '
          '${shortTimeAgo(location.recordedAt, now)}',
    };
    final foreground = isActive
        ? (isDark ? const Color(0xFFA9B8FF) : AppColors.blue)
        : theme.colorScheme.onSurfaceVariant;
    final background = isActive
        ? AppColors.blue.withValues(alpha: isDark ? 0.25 : 0.1)
        : theme.colorScheme.surfaceContainerHigh;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(shape: BoxShape.circle, color: isActive ? AppColors.blue : foreground),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.titleSmall?.copyWith(color: foreground, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A label and a large value, in a tile.
class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontFamily: AppTheme.titleFont, fontSize: 24, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
