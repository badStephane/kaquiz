import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/distance.dart';
import '../../../core/format/time_ago.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../friends/models/friend.dart';
import '../../friends/ui/friend_status.dart';
import '../../map/ui/friend_pin.dart';
import '../../pings/data/pings_controller.dart';
import '../../pings/ui/wave.dart';
import '../proximity_watcher.dart';

/// Shows the current proximity alert, if any, and buzzes when a new one
/// appears.
class ProximityAlertOverlay extends StatefulWidget {
  const ProximityAlertOverlay({
    super.key,
    required this.watcher,
    required this.pings,
    required this.now,
    required this.onShow,
  });

  final ProximityWatcher watcher;
  final PingsController pings;
  final DateTime Function() now;

  /// Shows the friend on the map.
  final ValueChanged<Friend> onShow;

  @override
  State<ProximityAlertOverlay> createState() => _ProximityAlertOverlayState();
}

class _ProximityAlertOverlayState extends State<ProximityAlertOverlay> {
  int? _shownId;

  @override
  void initState() {
    super.initState();
    widget.watcher.addListener(_buzzOnNewAlert);
    _shownId = widget.watcher.current?.friend.id;
  }

  @override
  void dispose() {
    widget.watcher.removeListener(_buzzOnNewAlert);
    super.dispose();
  }

  void _buzzOnNewAlert() {
    final id = widget.watcher.current?.friend.id;
    if (id != null && id != _shownId) HapticFeedback.mediumImpact();
    _shownId = id;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.watcher,
      builder: (context, _) {
        final alert = widget.watcher.current;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.2), end: Offset.zero).animate(animation),
              child: child,
            ),
          ),
          child: alert == null
              ? const SizedBox.shrink()
              : ProximityAlertCard(
                  key: ValueKey(alert.friend.id),
                  alert: alert,
                  now: widget.now(),
                  onShow: () {
                    widget.watcher.dismiss();
                    widget.onShow(alert.friend);
                  },
                  onIgnore: widget.watcher.dismiss,
                  wave: WaveButton(
                    controller: widget.pings,
                    friendId: alert.friend.id,
                    name: firstNameOf(alert.friend),
                    onWaved: widget.watcher.dismiss,
                  ),
                ),
        );
      },
    );
  }
}

/// "Ibrahima est tout près — À 350 m de vous · il y a 12 s".
class ProximityAlertCard extends StatelessWidget {
  const ProximityAlertCard({
    super.key,
    required this.alert,
    required this.now,
    required this.onShow,
    required this.onIgnore,
    required this.wave,
  });

  final ProximityAlert alert;
  final DateTime now;
  final VoidCallback onShow;
  final VoidCallback onIgnore;

  /// "Faire signe".
  final Widget wave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final friend = alert.friend;
    final location = friend.location;
    final meters = alert.meters;
    final detail = [
      if (meters != null) 'À ${formatDistance(meters)} de vous',
      if (location != null) 'il y a ${shortTimeAgo(location.recordedAt, now)}',
    ].join(' · ');
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(28),
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              hint: 'Voir sur la carte',
              child: InkWell(
                onTap: onShow,
                borderRadius: BorderRadius.circular(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(shape: BoxShape.circle, color: pinColorFor(friend, now)),
                      child: UserAvatar(name: friend.name, avatarUrl: friend.avatar, size: 50),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${firstNameOf(friend)} est tout près',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (detail.isNotEmpty)
                            Text(
                              detail,
                              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: wave),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: onIgnore,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.surfaceContainerHigh,
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    child: const Text('Ignorer'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Une alerte par ami toutes les heures au plus.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
