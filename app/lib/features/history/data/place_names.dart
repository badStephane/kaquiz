import 'package:geocoding/geocoding.dart';
import 'package:material_ui/material_ui.dart';

/// Names a place from its coordinates, or null when it cannot.
abstract interface class PlaceNamer {
  Future<String?> nameOf(double latitude, double longitude);
}

/// Asks the phone's own geocoder (Apple's or Google's, no API key), in
/// French. Answers are kept for the session, per point rounded to about
/// 10 m, so a stop is named once.
class DevicePlaceNamer implements PlaceNamer {
  DevicePlaceNamer();

  final Map<String, Future<String?>> _cache = {};
  Geocoding? _geocoding;

  @override
  Future<String?> nameOf(double latitude, double longitude) {
    final key = '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';
    return _cache.putIfAbsent(key, () => _lookUp(latitude, longitude));
  }

  Future<String?> _lookUp(double latitude, double longitude) async {
    try {
      _geocoding ??= Geocoding(locale: const Locale('fr', 'FR'));
      final placemarks = await _geocoding!.placemarkFromCoordinates(latitude, longitude);
      return placemarks.isEmpty ? null : describePlacemark(placemarks.first);
    } catch (_) {
      // No network, no geocoder on the device, or no answer: the screen
      // says the place has no name. Nothing to report to the user beyond that.
      return null;
    }
  }
}

/// "Rue 10, Médina": the place's own name or street, then its area.
String? describePlacemark(Placemark placemark) {
  String? clean(String? text) => (text == null || text.trim().isEmpty) ? null : text.trim();
  final here = clean(placemark.name) ?? clean(placemark.street) ?? clean(placemark.thoroughfare);
  final area = clean(placemark.subLocality) ?? clean(placemark.locality);
  final parts = {?here, ?area};
  return parts.isEmpty ? null : parts.join(', ');
}
