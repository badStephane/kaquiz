import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/map/ui/map_tiles.dart';

void main() {
  group('MapTiles.fromApiKey', () {
    test('uses CARTO when a key is set: Voyager in light, Dark Matter in dark', () {
      final tiles = MapTiles.fromApiKey('abc');

      expect(
        tiles.urlTemplate(isDark: false),
        'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png?key=abc',
      );
      expect(tiles.labelsUrlTemplate(isDark: false), isNull);
      expect(tiles.hasDarkStyle, isTrue);
    });

    test('splits the dark style so its faint labels can be drawn brighter on top', () {
      final tiles = MapTiles.fromApiKey('abc');

      expect(
        tiles.urlTemplate(isDark: true),
        'https://basemaps.cartocdn.com/rastertiles/dark_nolabels/{z}/{x}/{y}{r}.png?key=abc',
      );
      expect(
        tiles.labelsUrlTemplate(isDark: true),
        'https://basemaps.cartocdn.com/rastertiles/dark_only_labels/{z}/{x}/{y}{r}.png?key=abc',
      );
      expect(tiles.hasRetina, isTrue);
      expect(tiles.attribution, '© OpenStreetMap contributors © CARTO');
    });

    test('encodes the key in the URL', () {
      final tiles = MapTiles.fromApiKey('a b&c');

      expect(tiles.urlTemplate(isDark: false), endsWith('?key=a%20b%26c'));
    });

    test('falls back to OpenStreetMap without a key', () {
      for (final key in ['', '   ']) {
        final tiles = MapTiles.fromApiKey(key);

        expect(tiles.urlTemplate(isDark: false), 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
        expect(tiles.urlTemplate(isDark: true), 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
        expect(tiles.labelsUrlTemplate(isDark: true), isNull);
        expect(tiles.hasDarkStyle, isFalse);
        expect(tiles.hasRetina, isFalse);
        expect(tiles.attribution, '© OpenStreetMap contributors');
      }
    });
  });
}
