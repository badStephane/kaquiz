import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../location/location_heartbeat.dart';
import '../../location/location_service.dart';
import 'location_status_card.dart';
import 'map_tiles.dart';

/// The map tab: the user's own position on the map, and whether it
/// reaches friends. Friends' positions come with `GET /friends`.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.heartbeat,
    required this.permissions,
    this.tiles,
    this.bottomInset = 0,
  });

  final LocationHeartbeat heartbeat;
  final LocationPermissions permissions;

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

  final _map = MapController();
  bool _hasCentred = false;

  @override
  void initState() {
    super.initState();
    widget.heartbeat.addListener(_centreOnFirstFix);
  }

  @override
  void dispose() {
    widget.heartbeat.removeListener(_centreOnFirstFix);
    _map.dispose();
    super.dispose();
  }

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
          ),
          children: [
            if (widget.tiles case final tiles?) ...[
              _tileLayer(context, tiles, tiles.urlTemplate(isDark: isDark), isDark: isDark),
              if (tiles.labelsUrlTemplate(isDark: isDark) case final labels?)
                _tileLayer(context, tiles, labels, isDark: isDark, tileBuilder: _brightenLabels),
            ],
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
            if (widget.tiles case final tiles?)
              Padding(
                padding: EdgeInsets.only(bottom: widget.bottomInset),
                // Required by the tile providers' terms.
                child: SimpleAttributionLayer.singleLink(
                  text: tiles.attribution,
                  alignment: Alignment.bottomLeft,
                ),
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
          right: 16,
          bottom: widget.bottomInset + 16,
          child: ListenableBuilder(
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
        ),
      ],
    );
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
