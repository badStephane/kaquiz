import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../auth/data/token_store.dart';
import 'location_service.dart';

/// Sends the user's position to the server (`POST /locations`).
abstract interface class LocationSender {
  /// Throws [ApiException] on failure.
  Future<void> send(DevicePosition position);
}

class LocationRepository implements LocationSender {
  LocationRepository({required this._api, required this._tokens});

  final ApiClient _api;
  final TokenStore _tokens;

  @override
  Future<void> send(DevicePosition position) async {
    await _api.postJson(
      '/locations',
      {'latitude': position.latitude, 'longitude': position.longitude},
      accessToken: await requireAccessToken(_tokens),
    );
  }
}
