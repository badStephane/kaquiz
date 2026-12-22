import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import 'map_tiles.dart';

/// The map's background, close to the tiles' own, so loading tiles do not
/// flash.
Color mapBackground({required bool isDark}) => isDark ? const Color(0xFF1A1B1F) : const Color(0xFFF2EFE9);

/// The base tiles, then the dark labels on their own layer when the style
/// has them.
List<Widget> tileLayers(BuildContext context, MapTiles tiles, {required bool isDark}) => [
      _tileLayer(context, tiles, tiles.urlTemplate(isDark: isDark), isDark: isDark),
      if (tiles.labelsUrlTemplate(isDark: isDark) case final labels?)
        _tileLayer(context, tiles, labels, isDark: isDark, tileBuilder: _brightenLabels),
    ];

/// OpenStreetMap's policy asks for an identifying user agent. Without a
/// dark style, the dark theme darkens the light tiles with a filter.
Widget _tileLayer(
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
const _labelGain = 2.6;

Widget _brightenLabels(BuildContext context, Widget tile, TileImage _) {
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

/// The tiles' credit, small, on a translucent background.
class MapAttribution extends StatelessWidget {
  const MapAttribution(this.text, {super.key});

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
