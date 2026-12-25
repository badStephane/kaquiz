import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_controller.dart';
import 'features/auth/ui/sign_in_screen.dart';
import 'features/friends/data/friends_repository.dart';
import 'features/pings/data/pings_repository.dart';
import 'features/home/ui/home_shell.dart';
import 'features/invites/data/invites_repository.dart';
import 'features/location/location_repository.dart';
import 'features/location/location_service.dart';
import 'features/map/ui/map_tiles.dart';
import 'features/onboarding/data/onboarding_controller.dart';
import 'features/onboarding/ui/onboarding_flow.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/splash/ui/splash_screen.dart';

/// Everything the screens need, built once in `main.dart` (or with fakes in
/// tests).
class AppServices {
  const AppServices({
    required this.auth,
    required this.onboarding,
    required this.profile,
    required this.permissions,
    required this.positions,
    required this.locations,
    required this.invites,
    required this.friends,
    required this.pings,
    this.mapTiles,
  });

  final AuthController auth;
  final OnboardingController onboarding;
  final ProfileRepository profile;
  final LocationPermissions permissions;
  final PositionSource positions;
  final LocationSender locations;
  final InvitesRepository invites;
  final FriendsRepository friends;
  final PingsRepository pings;

  /// Null in tests, which have no network: the map draws no tiles.
  final MapTiles? mapTiles;
}

class KaquizApp extends StatelessWidget {
  const KaquizApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'kaquiz',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      // Screens that set their own style (the dark splash) override this.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.statusBarFor(Theme.of(context).brightness),
        child: child!,
      ),
      home: _AuthGate(services: services),
    );
  }
}

/// Picks the screen from the session: the splash at every launch, until its
/// opening has played and the session is checked (or until the user taps
/// "Commencer"), then the sign-in screen, then onboarding once, then the app.
class _AuthGate extends StatefulWidget {
  const _AuthGate({required this.services});

  final AppServices services;

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _hasStarted = false;

  /// The splash's opening has played (or was cut short by "Commencer"), so a
  /// signed-in user may leave it.
  bool _isIntroDone = false;

  AuthController get _auth => widget.services.auth;
  OnboardingController get _onboarding => widget.services.onboarding;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_syncOnboarding);
    _syncOnboarding();
  }

  @override
  void dispose() {
    _auth.removeListener(_syncOnboarding);
    super.dispose();
  }

  /// Onboarding belongs to the session: read once signed in, forgotten
  /// when signed out.
  void _syncOnboarding() {
    switch (_auth.status) {
      case AuthStatus.signedIn when _onboarding.status == OnboardingStatus.unknown:
        _onboarding.load();
      case AuthStatus.signedOut:
        _onboarding.reset();
      case _:
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_auth, _onboarding]),
      builder: (context, _) => switch (_auth.status) {
        AuthStatus.signedIn => _signedIn(),
        AuthStatus.unknown => _splash(isCheckingSession: true),
        AuthStatus.signedOut || AuthStatus.signingIn =>
          _hasStarted ? SignInScreen(controller: _auth) : _splash(isCheckingSession: false),
      },
    );
  }

  Widget _signedIn() {
    final services = widget.services;
    if (!_isIntroDone) return _splash(isCheckingSession: true);
    return switch (_onboarding.status) {
      OnboardingStatus.unknown => _splash(isCheckingSession: true),
      OnboardingStatus.needed => OnboardingFlow(
          permissions: services.permissions,
          profile: services.profile,
          onDone: _onboarding.complete,
          onSessionExpired: _auth.signOut,
        ),
      OnboardingStatus.done => HomeShell(
          permissions: services.permissions,
          positions: services.positions,
          locations: services.locations,
          invites: services.invites,
          friends: services.friends,
          pings: services.pings,
          profile: services.profile,
          onSessionExpired: _auth.signOut,
          onSignOut: _auth.signOut,
          mapTiles: services.mapTiles,
        ),
    };
  }

  /// Always the same widget type in the same place, so moving between these
  /// states keeps one splash and its opening plays only once.
  Widget _splash({required bool isCheckingSession}) =>
      SplashScreen(isCheckingSession: isCheckingSession, onStart: _start, onIntroDone: _endIntro);

  void _endIntro() => setState(() => _isIntroDone = true);

  void _start() => setState(() {
        _hasStarted = true;
        _isIntroDone = true;
      });
}
