import 'package:material_ui/material_ui.dart';

import '../../location/location_heartbeat.dart';
import '../../location/location_repository.dart';
import '../../location/location_service.dart';
import '../../map/ui/map_screen.dart';
import '../../map/ui/map_tiles.dart';
import 'coming_soon_tab.dart';
import 'home_nav_bar.dart';

/// The signed-in app: five tabs behind a floating bar, the map first.
///
/// It owns the location heartbeat: running while the app is on screen,
/// stopped while it is in the background.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.permissions,
    required this.positions,
    required this.locations,
    required this.onSessionExpired,
    required this.onSignOut,
    this.mapTiles,
  });

  final LocationPermissions permissions;
  final PositionSource positions;
  final LocationSender locations;
  final VoidCallback onSessionExpired;
  final VoidCallback onSignOut;
  final MapTiles? mapTiles;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final LocationHeartbeat _heartbeat;
  late final AppLifecycleListener _lifecycle;
  HomeTab _tab = HomeTab.map;

  @override
  void initState() {
    super.initState();
    _heartbeat = LocationHeartbeat(
      permissions: widget.permissions,
      positions: widget.positions,
      sender: widget.locations,
      onSessionExpired: widget.onSessionExpired,
    );
    _lifecycle = AppLifecycleListener(onResume: _heartbeat.start, onHide: _heartbeat.stop);
    _heartbeat.start();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _heartbeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _tab.index,
        children: [
          const ComingSoonTab(
            title: 'Amis',
            icon: Icons.group_outlined,
            message: 'La liste de vos amis arrive bientôt.',
          ),
          const ComingSoonTab(
            title: 'Demandes',
            icon: Icons.mail_outline,
            message: 'Les demandes d\'ami arrivent bientôt.',
          ),
          MapScreen(
            heartbeat: _heartbeat,
            permissions: widget.permissions,
            tiles: widget.mapTiles,
            bottomInset: HomeNavBar.insetOf(context),
          ),
          const ComingSoonTab(
            title: 'Ajouter un ami',
            icon: Icons.person_add_alt,
            message: 'La recherche par email arrive bientôt.',
          ),
          ComingSoonTab(
            title: 'Profil',
            icon: Icons.person_outline,
            message: 'Votre profil et vos réglages arrivent bientôt.',
            action: OutlinedButton(onPressed: widget.onSignOut, child: const Text('Se déconnecter')),
          ),
        ],
      ),
      bottomNavigationBar: HomeNavBar(current: _tab, onSelect: (tab) => setState(() => _tab = tab)),
    );
  }
}
