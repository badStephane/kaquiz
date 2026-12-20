import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_controller.dart';
import 'features/auth/ui/sign_in_screen.dart';
import 'features/location/location_service.dart';
import 'features/onboarding/data/onboarding_controller.dart';
import 'features/onboarding/ui/onboarding_flow.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/splash/ui/splash_screen.dart';

class KaquizApp extends StatelessWidget {
  const KaquizApp({
    super.key,
    required this.auth,
    required this.onboarding,
    required this.profile,
    required this.permissions,
  });

  final AuthController auth;
  final OnboardingController onboarding;
  final ProfileRepository profile;
  final LocationPermissions permissions;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'kaquiz',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: _AuthGate(auth: auth, onboarding: onboarding, profile: profile, permissions: permissions),
    );
  }
}

/// Picks the screen from the session: the splash while it is checked or
/// until the user taps "Commencer", then the sign-in screen, then onboarding
/// once, then the app.
class _AuthGate extends StatefulWidget {
  const _AuthGate({
    required this.auth,
    required this.onboarding,
    required this.profile,
    required this.permissions,
  });

  final AuthController auth;
  final OnboardingController onboarding;
  final ProfileRepository profile;
  final LocationPermissions permissions;

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _hasStarted = false;

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_syncOnboarding);
    _syncOnboarding();
  }

  @override
  void dispose() {
    widget.auth.removeListener(_syncOnboarding);
    super.dispose();
  }

  /// Onboarding belongs to the session: read once signed in, forgotten
  /// when signed out.
  void _syncOnboarding() {
    switch (widget.auth.status) {
      case AuthStatus.signedIn when widget.onboarding.status == OnboardingStatus.unknown:
        widget.onboarding.load();
      case AuthStatus.signedOut:
        widget.onboarding.reset();
      case _:
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.auth, widget.onboarding]),
      builder: (context, _) => switch (widget.auth.status) {
        AuthStatus.signedIn => _signedIn(),
        AuthStatus.unknown => SplashScreen(isCheckingSession: true, onStart: _start),
        AuthStatus.signedOut || AuthStatus.signingIn => _hasStarted
            ? SignInScreen(controller: widget.auth)
            : SplashScreen(isCheckingSession: false, onStart: _start),
      },
    );
  }

  Widget _signedIn() => switch (widget.onboarding.status) {
        OnboardingStatus.unknown => SplashScreen(isCheckingSession: true, onStart: _start),
        OnboardingStatus.needed => OnboardingFlow(
            permissions: widget.permissions,
            profile: widget.profile,
            onDone: widget.onboarding.complete,
            onSessionExpired: widget.auth.signOut,
          ),
        OnboardingStatus.done => _SignedInPlaceholder(auth: widget.auth),
      };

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
