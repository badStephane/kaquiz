import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/format/time_ago.dart';
import '../../../core/theme/app_colors.dart';
import '../../location/location_heartbeat.dart';
import '../../location/location_service.dart';

/// The card at the top of the map: whether friends can see the user, and
/// when the position was last sent. It offers a fix when location is off.
class LocationStatusCard extends StatefulWidget {
  const LocationStatusCard({super.key, required this.heartbeat, required this.onFixAccess});

  final LocationHeartbeat heartbeat;

  /// Asks for permission, or opens the settings that can turn location on.
  final VoidCallback onFixAccess;

  @override
  State<LocationStatusCard> createState() => _LocationStatusCardState();
}

class _LocationStatusCardState extends State<LocationStatusCard> {
  /// Keeps "il y a 4 s" counting between two sends.
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.heartbeat,
      builder: (context, _) {
        final content = _contentFor(widget.heartbeat, widget.heartbeat.now());
        return _Card(content: content, onAction: widget.onFixAccess);
      },
    );
  }
}

class _Content {
  const _Content(this.title, this.detail, this.dot, {this.action});

  final String title;
  final String? detail;
  final Color dot;
  final String? action;
}

_Content _contentFor(LocationHeartbeat heartbeat, DateTime now) {
  final sentAt = heartbeat.lastSentAt;
  final sentAgo = sentAt == null ? null : 'il y a ${shortTimeAgo(sentAt, now)}';
  const muted = Color(0xFF8A8F9C);
  return switch (heartbeat.status) {
    HeartbeatStatus.starting => const _Content('Recherche de votre position…', null, muted),
    HeartbeatStatus.sharing => _Content('Vous êtes sur la carte', 'Position envoyée $sentAgo', AppColors.blue),
    HeartbeatStatus.permissionDenied => _Content(
        'Vos amis ne vous voient pas',
        'La localisation est refusée pour kaquiz.',
        AppColors.orange,
        action: heartbeat.access == LocationAccess.deniedForever ? 'Réglages' : 'Autoriser',
      ),
    HeartbeatStatus.serviceDisabled => const _Content(
        'Localisation désactivée',
        'Activez-la pour apparaître sur la carte.',
        AppColors.orange,
        action: 'Activer',
      ),
    HeartbeatStatus.noFix => const _Content('Position introuvable', 'Nouvel essai dans quelques secondes.', muted),
    HeartbeatStatus.offline => _Content(
        'Hors connexion',
        sentAgo == null ? 'Votre position n\'a pas encore été envoyée.' : 'Dernier envoi $sentAgo.',
        muted,
      ),
    HeartbeatStatus.failed => const _Content('Position non envoyée', 'Le serveur ne répond pas. Nouvel essai bientôt.', muted),
  };
}

class _Card extends StatelessWidget {
  const _Card({required this.content, required this.onAction});

  final _Content content;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = content.action;
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(24),
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            _Dot(color: content.dot),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(content.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    if (content.detail case final detail?)
                      Text(
                        detail,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ),
            if (action != null) TextButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.2)),
      child: Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
    );
  }
}
