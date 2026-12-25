import 'package:material_ui/material_ui.dart';

import '../../../core/api/action_outcome.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../legal/data/legal_texts.dart';
import '../../legal/ui/legal_screen.dart';
import '../../location/location_heartbeat.dart';
import '../../location/location_service.dart';
import '../data/profile_controller.dart';
import '../models/me.dart';
import 'edit_name_sheet.dart';
import 'sharing_card.dart';

/// The Profil tab: who friends see, whether the position reaches them, the
/// settings, and signing out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.controller,
    required this.heartbeat,
    required this.permissions,
    required this.onSignOut,
    required this.bottomInset,
  });

  final ProfileController controller;
  final LocationHeartbeat heartbeat;
  final LocationPermissions permissions;
  final VoidCallback onSignOut;
  final double bottomInset;

  /// The settings screen that can change the location access: the system's
  /// location switch when it is off, the app's own page otherwise.
  Future<void> _openLocationSettings() async {
    await permissions.openSettings(heartbeat.access ?? LocationAccess.granted);
  }

  Future<void> _toggle(BuildContext context, Future<ActionOutcome> Function() save) async {
    final outcome = await save();
    if (!context.mounted) return;
    final message = switch (outcome) {
      ActionOutcome.done || ActionOutcome.sessionExpired => null,
      ActionOutcome.offline => 'Impossible de joindre le serveur. Vérifiez votre connexion.',
      ActionOutcome.gone || ActionOutcome.failed => 'Le réglage n\'a pas été enregistré. Réessayez.',
    };
    if (message != null) showAppSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final me = controller.me;
          return RefreshIndicator(
            onRefresh: controller.load,
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 16),
              children: [
                Text('Profil', style: theme.textTheme.headlineLarge),
                const SizedBox(height: 20),
                switch (controller.status) {
                  ProfileStatus.ready when me != null => _IdentityCard(
                      me: me,
                      onEdit: () => showEditNameSheet(context, controller),
                    ),
                  ProfileStatus.failed => _Group(
                      children: [
                        StateMessage(
                          title: 'Impossible de charger votre profil',
                          detail: 'Vérifiez votre connexion.',
                          padding: const EdgeInsets.all(20),
                          action: OutlinedButton(onPressed: controller.retry, child: const Text('Réessayer')),
                        ),
                      ],
                    ),
                  _ => const _Group(
                      children: [
                        Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement du profil')),
                        ),
                      ],
                    ),
                },
                const SizedBox(height: 16),
                SharingCard(heartbeat: heartbeat),
                const SizedBox(height: 16),
                _Group(
                  children: [
                    _NavigationRow(
                      icon: Icons.edit_outlined,
                      label: 'Modifier le profil',
                      onTap: me == null ? null : () => showEditNameSheet(context, controller),
                    ),
                    _NavigationRow(
                      icon: Icons.location_on_outlined,
                      label: 'Autorisations de localisation',
                      onTap: _openLocationSettings,
                    ),
                    SwitchListTile(
                      title: const Text('Alertes de proximité'),
                      subtitle: const Text('Quand un ami passe à moins de 500 m'),
                      value: me?.proximityAlerts ?? false,
                      onChanged: me == null || controller.isSavingProximityAlerts
                          ? null
                          : (isOn) => _toggle(context, () => controller.setProximityAlerts(isOn)),
                    ),
                    SwitchListTile(
                      title: const Text('Partager ma journée'),
                      subtitle: const Text('Mes lieux du jour, gardés 24 h'),
                      value: me?.shareDay ?? false,
                      onChanged: me == null || controller.isSavingShareDay
                          ? null
                          : (isOn) => _toggle(context, () => controller.setShareDay(isOn)),
                    ),
                    _NavigationRow(
                      icon: Icons.logout,
                      label: 'Se déconnecter',
                      color: theme.colorScheme.error,
                      onTap: onSignOut,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Group(
                  children: [
                    for (final (icon, document) in [
                      (Icons.description_outlined, termsOfUse),
                      (Icons.privacy_tip_outlined, privacyPolicy),
                    ])
                      _NavigationRow(
                        icon: icon,
                        label: document.title,
                        onTap: () => openLegalDocument(context, document),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The avatar, name and email, with a pencil to edit the name.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.me, required this.onEdit});

  final Me me;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Group(
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              UserAvatar(name: me.name, avatarUrl: me.avatar, email: me.email, size: 68),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me.name.isEmpty ? 'Sans nom' : me.name,
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      me.email,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Modifier le nom',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NavigationRow extends StatelessWidget {
  const _NavigationRow({required this.icon, required this.label, required this.onTap, this.color});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// A rounded card; rows inside are separated by thin lines.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) Divider(height: 1, color: theme.colorScheme.outlineVariant),
            child,
          ],
        ],
      ),
    );
  }
}
