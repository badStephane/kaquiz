import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'config/env.dart';
import 'core/api/api_client.dart';
import 'features/auth/data/auth_controller.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/google_id_token_source.dart';
import 'features/auth/data/token_store.dart';
import 'features/friends/data/friends_repository.dart';
import 'features/pings/data/pings_repository.dart';
import 'features/invites/data/invites_repository.dart';
import 'features/location/location_repository.dart';
import 'features/location/location_service.dart';
import 'features/map/ui/map_tiles.dart';
import 'features/onboarding/data/onboarding_controller.dart';
import 'features/onboarding/data/onboarding_store.dart';
import 'features/profile/data/profile_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient(baseUrl: Env.apiBaseUrl);
  final tokens = SecureTokenStore();
  final auth = AuthController(AuthRepository(
    google: GoogleSignInIdTokenSource(serverClientId: Env.googleServerClientId),
    api: api,
    tokens: tokens,
  ));
  runApp(KaquizApp(
    services: AppServices(
      auth: auth,
      onboarding: OnboardingController(SecureOnboardingStore()),
      profile: ProfileRepository(api: api, tokens: tokens),
      permissions: const GeolocatorLocationPermissions(),
      positions: const GeolocatorPositionSource(),
      locations: LocationRepository(api: api, tokens: tokens),
      invites: InvitesRepository(api: api, tokens: tokens),
      friends: FriendsRepository(api: api, tokens: tokens),
      pings: PingsRepository(api: api, tokens: tokens),
      mapTiles: MapTiles.fromApiKey(Env.cartoApiKey),
    ),
  ));
  auth.restore();
}
