import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:kaquiz/features/history/data/place_names.dart';
import 'package:kaquiz/features/history/models/day_history.dart';
import 'package:kaquiz/features/history/ui/stop_times.dart';

Map<String, Object?> stopJson({Object? leftAt = '', Object? latitude = 14.69, Object? arrivedAt}) => {
      'latitude': latitude,
      'longitude': -17.44,
      'place': '',
      'arrived_at': arrivedAt ?? '2026-12-22T08:10:00Z',
      'left_at': leftAt,
    };

void main() {
  group('DayHistory.fromJson', () {
    test('reads the stops, an empty left_at being the current one', () {
      final day = DayHistory.fromJson({
        'shared': true,
        'stops': [stopJson(), stopJson(leftAt: '2026-12-22T12:30:00Z')],
      });

      expect(day.isShared, isTrue);
      expect(day.stops.first.isCurrent, isTrue);
      expect(day.stops.last.leftAt, DateTime.utc(2026, 12, 22, 12, 30));
      expect(day.stops.last.arrivedAt, DateTime.utc(2026, 12, 22, 8, 10));
    });

    test('reads a day that is not shared', () {
      final day = DayHistory.fromJson({'shared': false, 'stops': <Object?>[]});

      expect(day.isShared, isFalse);
      expect(day.stops, isEmpty);
    });

    test('refuses malformed answers', () {
      for (final json in [
        <String, Object?>{'stops': <Object?>[]},
        <String, Object?>{'shared': true},
        {'shared': true, 'stops': [stopJson(latitude: 91)]},
        {'shared': true, 'stops': [stopJson(latitude: '14.69')]},
        {'shared': true, 'stops': [stopJson(arrivedAt: 'yesterday')]},
        {'shared': true, 'stops': [stopJson(leftAt: 'soon')]},
        {'shared': true, 'stops': ['home']},
      ]) {
        expect(() => DayHistory.fromJson(json), throwsFormatException, reason: '$json');
      }
    });
  });

  group('stop times', () {
    final now = DateTime(2026, 12, 22, 18);

    test('words a stop the friend left', () {
      final stop = DayStop(
        latitude: 0,
        longitude: 0,
        place: '',
        arrivedAt: DateTime(2026, 12, 22, 8, 10),
        leftAt: DateTime(2026, 12, 22, 12, 30),
      );

      expect(stopPeriod(stop, now), '08:10 – 12:30 · 4 h 20');
    });

    test('words where the friend is now, from yesterday', () {
      final stop = DayStop(latitude: 0, longitude: 0, place: '', arrivedAt: DateTime(2026, 12, 21, 22, 5));

      expect(stopPeriod(stop, now), 'Depuis hier 22:05 · 19 h 55');
    });

    test('words how long a stay was', () {
      expect(stayLength(const Duration(seconds: 30)), 'moins d\'1 min');
      expect(stayLength(const Duration(minutes: 35)), '35 min');
      expect(stayLength(const Duration(hours: 2)), '2 h');
      expect(stayLength(const Duration(hours: 2, minutes: 5)), '2 h 05');
    });

    test('elides the title before a vowel', () {
      expect(dayTitle('Awa'), 'La journée d\'Awa');
      expect(dayTitle('Ibrahima'), 'La journée d\'Ibrahima');
      expect(dayTitle('Mariama'), 'La journée de Mariama');
      expect(dayTitle(''), 'Sa journée');
    });
  });

  test('names a placemark by its place, then its area', () {
    expect(describePlacemark(const Placemark(name: 'Rue 10', subLocality: 'Médina', locality: 'Dakar')), 'Rue 10, Médina');
    expect(describePlacemark(const Placemark(street: 'Rue 10', locality: 'Dakar')), 'Rue 10, Dakar');
    expect(describePlacemark(const Placemark(name: 'Dakar', locality: 'Dakar')), 'Dakar');
    expect(describePlacemark(const Placemark(name: ' ', country: 'Sénégal')), isNull);
  });
}
