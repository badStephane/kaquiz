import 'package:material_ui/material_ui.dart';

import 'features/auth/data/auth_controller.dart';
import 'features/auth/ui/sign_in_screen.dart';

class KaquizApp extends StatelessWidget {
  const KaquizApp({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kaquiz',
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      home: ListenableBuilder(
        listenable: auth,
        builder: (context, _) => switch (auth.status) {
          AuthStatus.unknown => const Scaffold(body: Center(child: CircularProgressIndicator())),
          AuthStatus.signedIn => _SignedInPlaceholder(auth: auth),
          AuthStatus.signedOut || AuthStatus.signingIn => SignInScreen(controller: auth),
        },
      ),
    );
  }
}

/// Stands in for the map until that feature is built.
class _SignedInPlaceholder extends StatelessWidget {
  const _SignedInPlaceholder({required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kaquiz'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: auth.signOut,
          ),
        ],
      ),
      body: const Center(child: Text('Connecté')),
    );
  }
}
