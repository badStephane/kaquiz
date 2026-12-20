import 'package:geolocator/geolocator.dart';

/// Whether the app may read the device's position while it is open.
enum LocationAccess {
  granted,

  /// Refused, but the system will still show its dialog again.
  denied,

  /// Refused for good: only the system settings can change it.
  deniedForever,

  /// The device's location service is off.
  serviceDisabled,
}

/// The location permission, behind an interface so screens can be tested
/// without a device.
abstract interface class LocationPermissions {
  /// The current access, without asking the user.
  Future<LocationAccess> check();

  /// Shows the system dialog when it can, and returns the resulting access.
  Future<LocationAccess> request();

  /// Opens the settings that can fix [access]: the location service's when
  /// it is off, the app's otherwise. Returns false if they could not open.
  Future<bool> openSettings(LocationAccess access);
}

class GeolocatorLocationPermissions implements LocationPermissions {
  const GeolocatorLocationPermissions();

  @override
  Future<LocationAccess> check() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceDisabled;
    return _accessFor(await Geolocator.checkPermission());
  }

  @override
  Future<LocationAccess> request() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceDisabled;
    final current = await Geolocator.checkPermission();
    // Asking again after a permanent refusal shows nothing.
    if (current != LocationPermission.denied) return _accessFor(current);
    return _accessFor(await Geolocator.requestPermission());
  }

  @override
  Future<bool> openSettings(LocationAccess access) => access == LocationAccess.serviceDisabled
      ? Geolocator.openLocationSettings()
      : Geolocator.openAppSettings();

  static LocationAccess _accessFor(LocationPermission permission) => switch (permission) {
        LocationPermission.always || LocationPermission.whileInUse => LocationAccess.granted,
        LocationPermission.deniedForever => LocationAccess.deniedForever,
        LocationPermission.denied || LocationPermission.unableToDetermine => LocationAccess.denied,
      };
}

/// A position read from the device.
class DevicePosition {
  const DevicePosition({required this.latitude, required this.longitude, required this.accuracy});

  final double latitude;
  final double longitude;

  /// The radius of uncertainty, in metres. Coarse ("approximate") positions
  /// have a large one.
  final double accuracy;
}

/// Reads the device's current position, behind an interface for tests.
abstract interface class PositionSource {
  /// Throws when no position could be read in time.
  Future<DevicePosition> current();
}

class GeolocatorPositionSource implements PositionSource {
  const GeolocatorPositionSource();

  /// Less than the heartbeat's 5 s, so a slow fix never overlaps the next.
  static const _timeLimit = Duration(seconds: 4);

  @override
  Future<DevicePosition> current() async {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: _timeLimit),
    );
    return DevicePosition(latitude: position.latitude, longitude: position.longitude, accuracy: position.accuracy);
  }
}
