import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../friends/models/friend.dart';
import '../../friends/ui/friend_status.dart';
import '../../map/ui/map_tiles.dart';
import '../../map/ui/tile_layers.dart';
import '../data/day_history_controller.dart';
import '../data/place_names.dart';
import '../models/day_history.dart';
import 'stop_times.dart';

/// A friend's day: the places they stayed in over the last 24 hours, on a
/// map and in a list, newest first. Opened from the friend's sheet.
class DayHistoryScreen extends StatefulWidget {
  const DayHistoryScreen({super.key, required this.friend, required this.fetch, this.places, this.tiles, this.now});

  final Friend friend;
  final Future<DayHistory> Function() fetch;

  /// The phone's geocoder when null.
  final PlaceNamer? places;

  /// Null in tests, which have no network: no tiles are drawn.
  final MapTiles? tiles;

  /// The clock; DateTime.now when null.
  final DateTime Function()? now;

  /// One geocoder cache for the whole session.
  static final _devicePlaces = DevicePlaceNamer();

  @override
  State<DayHistoryScreen> createState() => _DayHistoryScreenState();
}

class _DayHistoryScreenState extends State<DayHistoryScreen> {
  late final DayHistoryController _day =
      DayHistoryController(fetch: widget.fetch, places: widget.places ?? DayHistoryScreen._devicePlaces)..load();
  final _map = MapController();

  String get _name => firstNameOf(widget.friend);

  @override
  void dispose() {
    _day.dispose();
    _map.dispose();
    super.dispose();
  }

  void _show(DayStop stop) => _map.move(LatLng(stop.latitude, stop.longitude), _map.camera.zoom);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(dayTitle(_name))),
      body: ListenableBuilder(
        listenable: _day,
        builder: (context, _) => switch (_day.status) {
          DayStatus.loading => const Center(child: CircularProgressIndicator()),
          DayStatus.ready when _day.stops.isEmpty => _message(
              'Pas encore de lieu',
              'Les endroits où $_name passe au moins 5 minutes s\'affichent ici pendant 24 h.',
            ),
          DayStatus.ready => _content(context),
          DayStatus.notShared => _message(
              '$_name ne partage pas sa journée',
              'Ses lieux s\'affichent ici quand l\'option « Partager ma journée » est activée dans son profil.',
            ),
          DayStatus.gone => _message('$_name ne fait plus partie de vos amis', 'Sa journée n\'est plus visible.'),
          DayStatus.offline => _message(
              'Impossible de joindre le serveur',
              'Vérifiez votre connexion, puis réessayez.',
              canRetry: true,
            ),
          DayStatus.failed => _message('La journée n\'a pas pu être chargée', 'Réessayez dans un instant.', canRetry: true),
        },
      ),
    );
  }

  Widget _message(String title, String detail, {bool canRetry = false}) {
    return StateMessage(
      title: title,
      detail: detail,
      padding: const EdgeInsets.all(32),
      action: canRetry ? FilledButton(onPressed: _day.retry, child: const Text('Réessayer')) : null,
    );
  }

  Widget _content(BuildContext context) {
    final stops = _day.stops;
    final now = (widget.now ?? DateTime.now)();
    return Column(
      children: [
        SizedBox(height: 260, child: _DayMap(controller: _map, stops: stops, tiles: widget.tiles)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _day.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                for (final (index, stop) in stops.indexed)
                  _StopTile(
                    number: stops.length - index,
                    stop: stop,
                    name: _day.nameOf(stop),
                    isNamed: _day.isNamed(stop),
                    period: stopPeriod(stop, now),
                    onTap: () => _show(stop),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Les endroits où $_name a passé au moins 5 minutes ces dernières 24 h.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The stops on a map, numbered in the order of the day and joined by a
/// dotted line.
class _DayMap extends StatelessWidget {
  const _DayMap({required this.controller, required this.stops, required this.tiles});

  final MapController controller;

  /// Newest first.
  final List<DayStop> stops;
  final MapTiles? tiles;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final points = [for (final stop in stops.reversed) LatLng(stop.latitude, stop.longitude)];
    return Stack(
      children: [
        FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCameraFit: CameraFit.coordinates(
              coordinates: points,
              padding: const EdgeInsets.all(48),
              maxZoom: 16,
            ),
            minZoom: 2,
            maxZoom: 19,
            backgroundColor: mapBackground(isDark: isDark),
          ),
          children: [
            if (tiles case final tiles?) ...tileLayers(context, tiles, isDark: isDark),
            PolylineLayer(polylines: [
              Polyline(points: points, strokeWidth: 3, color: AppColors.blue, pattern: const StrokePattern.dotted()),
            ]),
            MarkerLayer(markers: [
              for (final (index, point) in points.indexed)
                Marker(
                  point: point,
                  width: 32,
                  height: 32,
                  child: _StopNumber(number: index + 1, isCurrent: stops[stops.length - 1 - index].isCurrent),
                ),
            ]),
          ],
        ),
        if (tiles case final tiles?)
          Positioned(right: 8, bottom: 8, child: MapAttribution(tiles.attribution)),
      ],
    );
  }
}

/// The stop's number in the day, orange where the friend is now.
class _StopNumber extends StatelessWidget {
  const _StopNumber({required this.number, required this.isCurrent});

  final int number;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isCurrent ? AppColors.orange : AppColors.blue,
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Text('$number', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// A place of the day: its name, when the friend was there and how long.
class _StopTile extends StatelessWidget {
  const _StopTile({
    required this.number,
    required this.stop,
    required this.name,
    required this.isNamed,
    required this.period,
    required this.onTap,
  });

  final int number;
  final DayStop stop;
  final String? name;
  final bool isNamed;
  final String period;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = name ?? (isNamed ? 'Lieu sans nom' : 'Recherche du lieu…');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: theme.colorScheme.surfaceContainerHigh,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        onTap: onTap,
        leading: _StopNumber(number: number, isCurrent: stop.isCurrent),
        title: Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        subtitle: Text(period),
        trailing: stop.isCurrent
            ? Text('Maintenant', style: theme.textTheme.labelMedium?.copyWith(color: AppColors.orange))
            : null,
      ),
    );
  }
}
