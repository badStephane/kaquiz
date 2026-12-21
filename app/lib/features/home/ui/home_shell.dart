import 'package:material_ui/material_ui.dart';

import '../../invites/data/invites_controller.dart';
import '../../invites/data/invites_repository.dart';
import '../../invites/ui/invites_screen.dart';
import '../../invites/ui/search_user_screen.dart';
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
    required this.invites,
    required this.onSessionExpired,
    required this.onSignOut,
    this.mapTiles,
  });

  final LocationPermissions permissions;
  final PositionSource positions;
  final LocationSender locations;
  final InvitesRepository invites;
  final VoidCallback onSessionExpired;
  final VoidCallback onSignOut;
  final MapTiles? mapTiles;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final LocationHeartbeat _heartbeat;
  late final AppLifecycleListener _lifecycle;
  late final InvitesController _invites;
  HomeTab _tab = HomeTab.map;

  @override
  void initState() {
    super.initState();
    _invites = InvitesController(repository: widget.invites, onSessionExpired: widget.onSessionExpired);
    _invites.refresh();
    _heartbeat = LocationHeartbeat(
      permissions: widget.permissions,
      positions: widget.positions,
      sender: widget.locations,
      onSessionExpired: widget.onSessionExpired,
    );
    _lifecycle = AppLifecycleListener(onResume: _resume, onHide: _heartbeat.stop);
    _heartbeat.start();
  }

  /// Back on screen: share the position again and pick up requests that
  /// arrived meanwhile.
  void _resume() {
    _heartbeat.start();
    _invites.refresh();
  }

  void _select(HomeTab tab) {
    if (tab == HomeTab.requests && _tab != tab) _invites.refresh();
    setState(() => _tab = tab);
  }

  @override
  void dispose() {
    _invites.dispose();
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
          InvitesScreen(
            controller: _invites,
            onAddFriend: () => _select(HomeTab.add),
            bottomInset: HomeNavBar.insetOf(context),
          ),
          MapScreen(
            heartbeat: _heartbeat,
            permissions: widget.permissions,
            tiles: widget.mapTiles,
            bottomInset: HomeNavBar.insetOf(context),
          ),
          SearchUserScreen(
            repository: widget.invites,
            controller: _invites,
            onShowMap: () => _select(HomeTab.map),
            onSessionExpired: widget.onSessionExpired,
            bottomInset: HomeNavBar.insetOf(context),
          ),
          ComingSoonTab(
            title: 'Profil',
            icon: Icons.person_outline,
            message: 'Votre profil et vos réglages arrivent bientôt.',
            action: OutlinedButton(onPressed: widget.onSignOut, child: const Text('Se déconnecter')),
          ),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: _invites,
        builder: (context, _) =>
            HomeNavBar(current: _tab, onSelect: _select, requestCount: _invites.incoming.length),
      ),
    );
  }
}
