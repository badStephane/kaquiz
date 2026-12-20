import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'config/env.dart';
import 'core/api/api_client.dart';
import 'features/auth/data/auth_controller.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/google_id_token_source.dart';
import 'features/auth/data/token_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final auth = AuthController(AuthRepository(
    google: GoogleSignInIdTokenSource(serverClientId: Env.googleServerClientId),
    api: ApiClient(baseUrl: Env.apiBaseUrl),
    tokens: SecureTokenStore(),
  ));
  runApp(KaquizApp(auth: auth));
  auth.restore();
}
