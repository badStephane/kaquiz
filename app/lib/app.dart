import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_controller.dart';
import 'features/auth/ui/sign_in_screen.dart';
import 'features/splash/ui/splash_screen.dart';

class KaquizApp extends StatelessWidget {
  const KaquizApp({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'kaquiz',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: _AuthGate(auth: auth),
    );
  }
}

/// Picks the screen from the session: the splash while it is checked or
/// until the user taps "Commencer", then the sign-in screen, then the app.
class _AuthGate extends StatefulWidget {
  const _AuthGate({required this.auth});

  final AuthController auth;

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _hasStarted = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) => switch (widget.auth.status) {
        AuthStatus.signedIn => _SignedInPlaceholder(auth: widget.auth),
        AuthStatus.unknown => SplashScreen(isCheckingSession: true, onStart: _start),
        AuthStatus.signedOut || AuthStatus.signingIn => _hasStarted
            ? SignInScreen(controller: widget.auth)
            : SplashScreen(isCheckingSession: false, onStart: _start),
      },
    );
  }

  void _start() => setState(() => _hasStarted = true);
}

/// Stands in for the map until that feature is built.
class _SignedInPlaceholder extends StatelessWidget {
  const _SignedInPlaceholder({required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('kaquiz'),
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
