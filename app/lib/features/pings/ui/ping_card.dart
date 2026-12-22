import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/distance.dart';
import '../../../core/format/invite_time.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../friends/data/friends_controller.dart';
import '../../friends/ui/friend_status.dart';
import '../../location/location_heartbeat.dart';
import '../data/pings_controller.dart';
import '../data/pings_repository.dart';
import 'wave.dart';

/// Shows the ping waiting on top, if any, and buzzes when a new one comes.
class PingOverlay extends StatefulWidget {
  const PingOverlay({super.key, required this.pings, required this.friends, required this.heartbeat});

  final PingsController pings;

  /// For how far the sender is.
  final FriendsController friends;
  final LocationHeartbeat heartbeat;

  @override
  State<PingOverlay> createState() => _PingOverlayState();
}

class _PingOverlayState extends State<PingOverlay> {
  int? _shownId;

  @override
  void initState() {
    super.initState();
    widget.pings.addListener(_buzzOnNewPing);
    _shownId = widget.pings.current?.id;
  }

  @override
  void dispose() {
    widget.pings.removeListener(_buzzOnNewPing);
    super.dispose();
  }

  void _buzzOnNewPing() {
    final id = widget.pings.current?.id;
    if (id != null && id != _shownId) HapticFeedback.mediumImpact();
    _shownId = id;
  }

  double? _distanceTo(int senderId) {
    for (final friend in widget.friends.friends) {
      if (friend.id == senderId) return distanceTo(friend, widget.heartbeat.position);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.pings, widget.friends, widget.heartbeat]),
      builder: (context, _) {
        final ping = widget.pings.current;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, -0.2), end: Offset.zero).animate(animation),
              child: child,
            ),
          ),
          child: ping == null
              ? const SizedBox.shrink()
              : PingCard(
                  key: ValueKey(ping.id),
                  ping: ping,
                  meters: _distanceTo(ping.sender.id),
                  now: widget.heartbeat.now(),
                  pings: widget.pings,
                ),
        );
      },
    );
  }
}

/// "Awa vous fait signe — À 850 m · à l'instant", with "Répondre" (wave
/// back) and "Plus tard".
class PingCard extends StatelessWidget {
  const PingCard({super.key, required this.ping, required this.meters, required this.now, required this.pings});

  final Ping ping;
  final double? meters;
  final DateTime now;
  final PingsController pings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sender = ping.sender;
    final name = sender.name.trim().isEmpty ? 'Un ami' : sender.name.trim().split(RegExp(r'\s+')).first;
    final detail = [
      if (meters case final meters?) 'À ${formatDistance(meters)}',
      whenSent(ping.createdAt, now),
    ].join(' · ');
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(28),
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.orange),
                    child: UserAvatar(name: sender.name, avatarUrl: sender.avatar, size: 50),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$name vous fait signe',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          detail,
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: WaveButton(
                    controller: pings,
                    friendId: sender.id,
                    name: name,
                    label: 'Répondre',
                    onWaved: pings.dismiss,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: pings.dismiss,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.surfaceContainerHigh,
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    child: const Text('Plus tard'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
