/// Where the map's raster tiles come from.
///
/// CARTO basemaps (Voyager, and Dark Matter for the dark theme) when the app
/// is built with a `CARTO_API_KEY`; otherwise OpenStreetMap's own tiles,
/// which need no key but have no dark style.
///
/// Dark Matter's labels are dark grey on black, hard to read on a phone, so
/// the dark theme loads the map without them and draws them on a separate
/// layer that the map brightens.
class MapTiles {
  const MapTiles._({
    required this._lightTemplate,
    required this._darkTemplate,
    this._darkLabelsTemplate,
    required this.attribution,
    required this.hasDarkStyle,
    required this.hasRetina,
  });

  factory MapTiles.fromApiKey(String cartoApiKey) {
    final key = cartoApiKey.trim();
    return key.isEmpty ? openStreetMap : MapTiles._carto(key);
  }

  factory MapTiles._carto(String key) {
    final encodedKey = Uri.encodeComponent(key);
    String template(String style) => '$_cartoBase/$style/{z}/{x}/{y}{r}.png?key=$encodedKey';
    return MapTiles._(
      lightTemplate: template('voyager'),
      darkTemplate: template('dark_nolabels'),
      darkLabelsTemplate: template('dark_only_labels'),
      attribution: '© OpenStreetMap contributors © CARTO',
      hasDarkStyle: true,
      hasRetina: true,
    );
  }

  static const openStreetMap = MapTiles._(
    lightTemplate: _osmTemplate,
    darkTemplate: _osmTemplate,
    attribution: '© OpenStreetMap contributors',
    hasDarkStyle: false,
    hasRetina: false,
  );

  static const _cartoBase = 'https://basemaps.cartocdn.com/rastertiles';
  static const _osmTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  final String _lightTemplate;
  final String _darkTemplate;
  final String? _darkLabelsTemplate;

  /// Required by both providers' terms, shown on the map.
  final String attribution;

  /// False when the dark theme has to darken light tiles itself.
  final bool hasDarkStyle;

  /// True when `{r}` in the template serves `@2x` tiles on dense screens.
  final bool hasRetina;

  /// The base map.
  String urlTemplate({required bool isDark}) => isDark ? _darkTemplate : _lightTemplate;

  /// Labels drawn above the base map, or null when the base map has them.
  String? labelsUrlTemplate({required bool isDark}) => isDark ? _darkLabelsTemplate : null;
}
