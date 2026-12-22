import 'package:material_ui/material_ui.dart';

import '../../friends/data/friends_controller.dart';
import '../../friends/data/friends_repository.dart';
import '../../friends/models/friend.dart';
import '../../friends/ui/friends_screen.dart';
import '../../invites/data/invites_controller.dart';
import '../../invites/data/invites_repository.dart';
import '../../invites/ui/invites_screen.dart';
import '../../invites/ui/search_user_screen.dart';
import '../../location/location_heartbeat.dart';
import '../../location/location_repository.dart';
import '../../location/location_service.dart';
import '../../map/ui/map_screen.dart';
import '../../map/ui/map_tiles.dart';
import '../../profile/data/profile_controller.dart';
import '../../profile/data/profile_repository.dart';
import '../../pings/data/pings_controller.dart';
import '../../pings/data/pings_repository.dart';
import '../../pings/ui/ping_card.dart';
import '../../profile/ui/profile_screen.dart';
import '../../proximity/proximity_watcher.dart';
import '../../proximity/ui/proximity_alert_card.dart';
import 'home_nav_bar.dart';

/// The signed-in app: five tabs behind a floating bar, the map first.
///
/// It owns what runs while the app is on screen and stops in the
/// background: the location heartbeat and the friend list's reloads.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.permissions,
    required this.positions,
    required this.locations,
    required this.invites,
    required this.friends,
    required this.pings,
    required this.profile,
    required this.onSessionExpired,
    required this.onSignOut,
    this.mapTiles,
  });

  final LocationPermissions permissions;
  final PositionSource positions;
  final LocationSender locations;
  final InvitesRepository invites;
  final FriendsRepository friends;
  final PingsRepository pings;
  final ProfileRepository profile;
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
  late final FriendsController _friends;
  late final ProfileController _profile;
  late final ProximityWatcher _proximity;
  late final PingsController _pings;

  /// The friend shown on the map, chosen there or from the Amis tab.
  final _mapSelection = ValueNotifier<int?>(null);
  HomeTab _tab = HomeTab.map;

  @override
  void initState() {
    super.initState();
    _invites = InvitesController(repository: widget.invites, onSessionExpired: widget.onSessionExpired);
    _invites.refresh();
    _friends = FriendsController(repository: widget.friends, onSessionExpired: widget.onSessionExpired)..start();
    _pings = PingsController(repository: widget.pings, onSessionExpired: widget.onSessionExpired)..start();
    _profile = ProfileController(repository: widget.profile, onSessionExpired: widget.onSessionExpired)..load();
    _heartbeat = LocationHeartbeat(
      permissions: widget.permissions,
      positions: widget.positions,
      sender: widget.locations,
      onSessionExpired: widget.onSessionExpired,
    );
    _proximity = ProximityWatcher(
      friends: _friends,
      heartbeat: _heartbeat,
      settings: _profile,
      isEnabled: () => _profile.me?.proximityAlerts ?? false,
      now: _heartbeat.now,
    );
    _lifecycle = AppLifecycleListener(onResume: _resume, onHide: _hide);
    _heartbeat.start();
  }

  /// Back on screen: share the position again and pick up friends and
  /// requests that changed meanwhile.
  void _resume() {
    _heartbeat.start();
    _friends.start();
    _pings.start();
    _invites.refresh();
  }

  void _hide() {
    _heartbeat.stop();
    _friends.stop();
    _pings.stop();
  }

  void _select(HomeTab tab) {
    if (_tab != tab) {
      if (tab == HomeTab.requests) _invites.refresh();
      if (tab == HomeTab.friends) _friends.refresh();
      if (tab == HomeTab.profile) _profile.load();
    }
    setState(() => _tab = tab);
  }

  void _showOnMap(Friend friend) {
    _select(HomeTab.map);
    _mapSelection.value = friend.id;
  }

  @override
  void dispose() {
    _proximity.dispose();
    _pings.dispose();
    _invites.dispose();
    _friends.dispose();
    _profile.dispose();
    _mapSelection.dispose();
    _lifecycle.dispose();
    _heartbeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          IndexedStack(
            index: _tab.index,
            children: [
              FriendsScreen(
                controller: _friends,
                heartbeat: _heartbeat,
                onAddFriend: () => _select(HomeTab.add),
                onShowOnMap: _showOnMap,
                bottomInset: HomeNavBar.insetOf(context),
              ),
              InvitesScreen(
                controller: _invites,
                onAddFriend: () => _select(HomeTab.add),
                bottomInset: HomeNavBar.insetOf(context),
              ),
              MapScreen(
                heartbeat: _heartbeat,
                permissions: widget.permissions,
                friends: _friends,
                selection: _mapSelection,
                onAddFriend: () => _select(HomeTab.add),
                proximity: _proximity,
                pings: _pings,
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
              ProfileScreen(
                controller: _profile,
                heartbeat: _heartbeat,
                permissions: widget.permissions,
                onSignOut: widget.onSignOut,
                bottomInset: HomeNavBar.insetOf(context),
              ),
            ],
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: HomeNavBar.insetOf(context) + 12,
            child: ProximityAlertOverlay(
              watcher: _proximity,
              pings: _pings,
              now: _heartbeat.now,
              onShow: _showOnMap,
            ),
          ),
          Positioned(
            top: 0,
            left: 16,
            right: 16,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: PingOverlay(pings: _pings, friends: _friends, heartbeat: _heartbeat),
              ),
            ),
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
