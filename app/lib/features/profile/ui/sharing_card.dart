import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../location/location_heartbeat.dart';

/// A fix within this radius reads "Exacte"; a coarse one (iOS approximate
/// location, or a weak signal) reads "Approximative".
const preciseAccuracyMeters = 100.0;

/// "Partage de position": whether the position reaches friends, how often,
/// when it was last sent and how precise it is.
class SharingCard extends StatelessWidget {
  const SharingCard({super.key, required this.heartbeat});

  final LocationHeartbeat heartbeat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: heartbeat,
      builder: (context, _) {
        final sentAt = heartbeat.lastSentAt;
        final accuracy = heartbeat.position?.accuracy;
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(24)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Partage de position', style: theme.textTheme.titleMedium)),
                  _Badge(status: heartbeat.status),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _Figure(value: '${LocationHeartbeat.interval.inSeconds} s', label: 'Intervalle'),
                  ),
                  Expanded(child: _Figure(value: sentAt == null ? '—' : _clock(sentAt), label: 'Dernier envoi')),
                  Expanded(
                    child: _Figure(
                      value: switch (accuracy) {
                        null => '—',
                        <= preciseAccuracyMeters => 'Exacte',
                        _ => 'Approximative',
                      },
                      label: 'Précision',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'L\'envoi s\'arrête dès que l\'app passe en arrière-plan.',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _clock(DateTime at) {
    final local = at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }
}

/// "Actif" while the position is sent, otherwise why it is not.
class _Badge extends StatelessWidget {
  const _Badge({required this.status});

  static const _muted = Color(0xFF8A8F9C);

  final HeartbeatStatus status;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (label, color) = switch (status) {
      HeartbeatStatus.sharing => ('Actif', AppColors.blue),
      HeartbeatStatus.starting => ('Recherche…', _muted),
      HeartbeatStatus.permissionDenied || HeartbeatStatus.serviceDisabled => ('Coupé', AppColors.orange),
      HeartbeatStatus.noFix || HeartbeatStatus.offline || HeartbeatStatus.failed => ('Interrompu', _muted),
    };
    final foreground = color == AppColors.blue && isDark ? const Color(0xFFA9B8FF) : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.25 : 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: foreground, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(fontFamily: AppTheme.titleFont, fontSize: 22, fontWeight: FontWeight.w700),
          ),
        ),
        Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
