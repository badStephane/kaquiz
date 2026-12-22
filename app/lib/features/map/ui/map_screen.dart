import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../friends/data/friends_controller.dart';
import '../../friends/models/friend.dart';
import '../../location/location_heartbeat.dart';
import '../../pings/data/pings_controller.dart';
import '../../proximity/proximity_watcher.dart';
import '../../location/location_service.dart';
import 'friend_pin.dart';
import 'friend_sheet.dart';
import 'location_status_card.dart';
import 'map_friends_panel.dart';
import 'map_tiles.dart';

/// The map tab: the user's own position, whether it reaches friends, and
/// each friend's last known position from `GET /friends`.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.heartbeat,
    required this.permissions,
    required this.friends,
    required this.selection,
    required this.onAddFriend,
    this.proximity,
    this.pings,
    this.tiles,
    this.bottomInset = 0,
  });

  final LocationHeartbeat heartbeat;
  final LocationPermissions permissions;
  final FriendsController friends;

  /// The friend shown in the sheet, or null. Setting it from outside (the
  /// Amis tab) centres the map on that friend and opens the sheet.
  final ValueNotifier<int?> selection;

  final VoidCallback onAddFriend;

  /// While it shows an alert, the map draws the alert radius around the user.
  final ProximityWatcher? proximity;

  /// Offers "Faire signe" in a friend's sheet when given.
  final PingsController? pings;

  /// Null in tests, which have no network: no tiles are drawn.
  final MapTiles? tiles;

  /// The height the floating navigation bar covers at the bottom.
  final double bottomInset;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  /// Before the first fix: zoomed out, so the map does not look broken.
  /// The first fix moves the camera to the user, at street level.
  static const _worldCentre = LatLng(20, 0);
  static const _worldZoom = 2.0;
  static const _streetZoom = 15.0;
  static const _darkBackground = Color(0xFF1A1B1F);
  static const _lightBackground = Color(0xFFF2EFE9); // close to the tiles' land colour

  /// Room kept around a friend and the user when both are framed: the
  /// status card at the top, the friend's sheet at the bottom.
  static const _framePadding = EdgeInsets.fromLTRB(70, 150, 70, 380);

  /// How far up the friend is drawn when framed alone, above the sheet.
  static const _sheetOffset = Offset(0, -150);

  final _map = MapController();
  late final ValueNotifier<DateTime> _clock;
  late final Timer _ticker;
  bool _hasCentred = false;
  bool _isMapReady = false;
  bool _isSheetOpen = false;

  /// A friend to frame once the map can move.
  Friend? _pendingFocus;

  @override
  void initState() {
    super.initState();
    _clock = ValueNotifier(widget.heartbeat.now());
    // Keeps "Awa · 5 s" counting between two reloads.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _clock.value = widget.heartbeat.now());
    widget.heartbeat.addListener(_centreOnFirstFix);
    widget.selection.addListener(_showSelected);
  }

  @override
  void dispose() {
    _ticker.cancel();
    widget.heartbeat.removeListener(_centreOnFirstFix);
    widget.selection.removeListener(_showSelected);
    _clock.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onMapReady() {
    _isMapReady = true;
    if (_pendingFocus case final friend?) {
      _pendingFocus = null;
      _frame(friend);
    }
  }

  Friend? _friendWithId(int id) {
    for (final friend in widget.friends.friends) {
      if (friend.id == id) return friend;
    }
    return null;
  }

  /// Frames the selected friend and opens their sheet.
  void _showSelected() {
    final id = widget.selection.value;
    if (id == null || _isSheetOpen) return;
    final friend = _friendWithId(id);
    if (friend?.location == null) {
      widget.selection.value = null;
      return;
    }
    _frame(friend!);
    _openSheet(id);
  }

  /// Shows [friend] above the sheet, with the user too when their position
  /// is known.
  void _frame(Friend friend) {
    if (!_isMapReady) {
      _pendingFocus = friend;
      return;
    }
    final location = friend.location!;
    final point = LatLng(location.latitude, location.longitude);
    final me = widget.heartbeat.position;
    if (me == null) {
      _map.move(point, _streetZoom, offset: _sheetOffset);
      return;
    }
    _map.fitCamera(CameraFit.coordinates(
      coordinates: [point, LatLng(me.latitude, me.longitude)],
      padding: _framePadding,
      maxZoom: _streetZoom,
    ));
  }

  Future<void> _openSheet(int id) async {
    _isSheetOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        // The map stays visible: the line to the friend is drawn on it.
        barrierColor: Colors.transparent,
        builder: (context) => FriendSheet(
          friendId: id,
          controller: widget.friends,
          heartbeat: widget.heartbeat,
          clock: _clock,
          pings: widget.pings,
        ),
      );
    } finally {
      _isSheetOpen = false;
      if (mounted && widget.selection.value == id) widget.selection.value = null;
    }
  }

  void _select(Friend friend) => widget.selection.value = friend.id;

  void _centreOnFirstFix() {
    if (_hasCentred || widget.heartbeat.position == null) return;
    _hasCentred = true;
    _recentre();
  }

  void _recentre() {
    final position = widget.heartbeat.position;
    if (position == null) return;
    _map.move(LatLng(position.latitude, position.longitude), _streetZoom);
  }

  Future<void> _fixAccess() async {
    final access = widget.heartbeat.access;
    if (access == LocationAccess.deniedForever || access == LocationAccess.serviceDisabled) {
      await widget.permissions.openSettings(access!);
      return; // The heartbeat checks again when the app comes back.
    }
    await widget.permissions.request();
    widget.heartbeat.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _worldCentre,
            initialZoom: _worldZoom,
            minZoom: 2,
            maxZoom: 19,
            // Close to the tiles' own background, so loading tiles do not flash.
            backgroundColor: isDark ? _darkBackground : _lightBackground,
            onMapReady: _onMapReady,
          ),
          children: [
            if (widget.tiles case final tiles?) ...[
              _tileLayer(context, tiles, tiles.urlTemplate(isDark: isDark), isDark: isDark),
              if (tiles.labelsUrlTemplate(isDark: isDark) case final labels?)
                _tileLayer(context, tiles, labels, isDark: isDark, tileBuilder: _brightenLabels),
            ],
            if (widget.proximity case final proximity?)
              ListenableBuilder(
                listenable: proximity,
                builder: (context, _) => CircleLayer(circles: [?_alertRadius(proximity)]),
              ),
            ListenableBuilder(
              listenable: Listenable.merge([widget.heartbeat, widget.friends, widget.selection]),
              builder: (context, _) => PolylineLayer(polylines: [?_lineToSelected()]),
            ),
            ListenableBuilder(
              listenable: widget.heartbeat,
              builder: (context, _) {
                final position = widget.heartbeat.position;
                return MarkerLayer(markers: [
                  if (position != null)
                    Marker(
                      point: LatLng(position.latitude, position.longitude),
                      width: _OwnPositionDot.size,
                      height: _OwnPositionDot.size,
                      child: const _OwnPositionDot(),
                    ),
                ]);
              },
            ),
            ListenableBuilder(
              listenable: Listenable.merge([widget.friends, _clock]),
              builder: (context, _) => MarkerLayer(markers: [
                for (final friend in widget.friends.friends)
                  if (friend.location case final location?)
                    Marker(
                      key: ValueKey(friend.id),
                      point: LatLng(location.latitude, location.longitude),
                      width: FriendPin.width,
                      height: FriendPin.height,
                      child: FriendPin(friend: friend, now: _clock.value, onTap: () => _select(friend)),
                    ),
              ]),
            ),
          ],
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: LocationStatusCard(heartbeat: widget.heartbeat, onFixAccess: _fixAccess),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: widget.bottomInset + 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      // Required by the tile providers' terms.
                      child: widget.tiles == null ? null : _Attribution(widget.tiles!.attribution),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: widget.heartbeat,
                    builder: (context, _) => widget.heartbeat.position == null
                        ? const SizedBox.shrink()
                        : FloatingActionButton.small(
                            heroTag: null,
                            tooltip: 'Centrer sur ma position',
                            onPressed: _recentre,
                            child: const Icon(Icons.my_location),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: Listenable.merge([widget.friends, _clock]),
                builder: (context, _) => _friendsPanel(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The radius within which a friend raised the alert on screen.
  CircleMarker? _alertRadius(ProximityWatcher proximity) {
    final me = widget.heartbeat.position;
    if (proximity.current == null || me == null) return null;
    return CircleMarker(
      point: LatLng(me.latitude, me.longitude),
      radius: ProximityWatcher.radiusMeters,
      useRadiusInMeter: true,
      color: AppColors.blue.withValues(alpha: 0.08),
      borderColor: AppColors.blue.withValues(alpha: 0.6),
      borderStrokeWidth: 2,
    );
  }

  /// The dotted line from the user to the friend in the sheet.
  Polyline? _lineToSelected() {
    final id = widget.selection.value;
    final me = widget.heartbeat.position;
    final location = id == null ? null : _friendWithId(id)?.location;
    if (me == null || location == null) return null;
    return Polyline(
      points: [LatLng(me.latitude, me.longitude), LatLng(location.latitude, location.longitude)],
      color: AppColors.blue,
      strokeWidth: 4,
      pattern: const StrokePattern.dotted(),
    );
  }

  /// The friends strip, or an invitation to add one. Nothing while the
  /// first load is on its way or failed: the map still works without it.
  Widget _friendsPanel() {
    final friends = widget.friends.friends;
    if (friends.isNotEmpty) {
      return FriendsStrip(friends: friends, now: _clock.value, onSelect: _select, onAddFriend: widget.onAddFriend);
    }
    if (widget.friends.status == FriendsStatus.ready) return NoFriendsCard(onAddFriend: widget.onAddFriend);
    return const SizedBox.shrink();
  }

  /// OpenStreetMap's policy asks for an identifying user agent. Without a
  /// dark style, the dark theme darkens the light tiles with a filter.
  static Widget _tileLayer(
    BuildContext context,
    MapTiles tiles,
    String urlTemplate, {
    required bool isDark,
    TileBuilder? tileBuilder,
  }) {
    return TileLayer(
      urlTemplate: urlTemplate,
      userAgentPackageName: 'com.badstephane.kaquiz',
      retinaMode: tiles.hasRetina && RetinaMode.isHighDensity(context),
      tileBuilder: tileBuilder ?? (isDark && !tiles.hasDarkStyle ? darkModeTileBuilder : null),
    );
  }

  /// How much brighter the dark labels are drawn. Their dark halo stays dark,
  /// so they still stand out from the roads.
  static const _labelGain = 2.6;

  static Widget _brightenLabels(BuildContext context, Widget tile, TileImage _) {
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        _labelGain, 0, 0, 0, 0, //
        0, _labelGain, 0, 0, 0, //
        0, 0, _labelGain, 0, 0, //
        0, 0, 0, 1, 0, //
      ]),
      child: tile,
    );
  }
}

/// The user's own position: a blue dot with a white ring and a soft halo.
class _OwnPositionDot extends StatelessWidget {
  const _OwnPositionDot();

  static const size = 64.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Votre position',
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.blue.withValues(alpha: 0.18)),
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.blue,
            border: Border.all(color: Colors.white, width: 3),
          ),
        ),
      ),
    );
  }
}

/// The tiles' credit, small, on a translucent background.
class _Attribution extends StatelessWidget {
  const _Attribution(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: theme.textTheme.labelSmall),
    );
  }
}
