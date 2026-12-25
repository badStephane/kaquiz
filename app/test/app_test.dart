import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/app.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/features/auth/data/auth_controller.dart';
import 'package:kaquiz/features/auth/data/auth_repository.dart';
import 'package:kaquiz/features/auth/ui/sign_in_screen.dart';
import 'package:kaquiz/features/friends/data/friends_repository.dart';
import 'package:kaquiz/features/pings/data/pings_repository.dart';
import 'package:kaquiz/features/home/ui/home_shell.dart';
import 'package:kaquiz/features/invites/data/invites_repository.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/onboarding/data/onboarding_controller.dart';
import 'package:kaquiz/features/onboarding/ui/location_step.dart';
import 'package:kaquiz/features/onboarding/ui/profile_step.dart';
import 'package:kaquiz/features/profile/data/profile_repository.dart';
import 'package:kaquiz/features/splash/ui/splash_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

/// The whole app on fakes: the server answers sign-in and the profile.
class TestApp {
  TestApp({String? token, bool onboarded = false, LocationAccess access = LocationAccess.denied})
      : tokens = MemoryTokenStore(token),
        onboardingStore = MemoryOnboardingStore(done: onboarded),
        permissions = FakeLocationPermissions(access: access) {
    final api = ApiClient(baseUrl: Uri.parse('http://server:8080'), httpClient: MockClient(_server));
    auth = AuthController(AuthRepository(google: FakeGoogleIdTokenSource(), api: api, tokens: tokens));
    onboarding = OnboardingController(onboardingStore);
    profile = ProfileRepository(api: api, tokens: tokens);
    invites = InvitesRepository(api: api, tokens: tokens);
    friends = FriendsRepository(api: api, tokens: tokens);
    pings = PingsRepository(api: api, tokens: tokens);
  }

  final MemoryTokenStore tokens;
  final MemoryOnboardingStore onboardingStore;
  final FakeLocationPermissions permissions;
  late final AuthController auth;
  late final OnboardingController onboarding;
  late final ProfileRepository profile;
  late final InvitesRepository invites;
  late final FriendsRepository friends;
  late final PingsRepository pings;
  final positions = FakePositionSource();
  final locations = FakeLocationSender();

  static Future<http.Response> _server(http.Request request) async {
    final Object body = switch (request.url.path) {
      '/api/auth' => {'access_token': 'server-token'},
      '/api/invites/7' => {'incoming': [], 'outgoing': []},
      '/api/friends' || '/api/pings' => [],
      _ => {'id': 7, 'name': 'Ana Diaz', 'avatar': '', 'email': 'ana@example.com'},
    };
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
  }

  Widget get widget => KaquizApp(
        services: AppServices(
          auth: auth,
          onboarding: onboarding,
          profile: profile,
          permissions: permissions,
          positions: positions,
          locations: locations,
          invites: invites,
          friends: friends,
          pings: pings,
        ),
      );

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(widget);
    await auth.restore();
    await tester.pumpAndSettle();
  }
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the splash while the session is checked', (tester) async {
    await tester.pumpWidget(TestApp().widget);
    await tester.pumpAndSettle();

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Vérification de la session…'), findsOneWidget);
  });

  testWidgets('without a session, Commencer leads to the sign-in screen', (tester) async {
    await TestApp().launch(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Commencer'));
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('the light sign-in screen gets dark status bar icons', (tester) async {
    await TestApp().launch(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Commencer'));
    await tester.pumpAndSettle();

    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.ancestor(of: find.byType(SignInScreen), matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>)).first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.dark);
    expect(region.value.statusBarBrightness, Brightness.light);
  });

  testWidgets('a first sign-in goes through onboarding, then to the app', (tester) async {
    final app = TestApp();
    await app.launch(tester);
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Commencer'));

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Continuer avec Google'));
    expect(find.byType(LocationStep), findsOneWidget);

    await tapVisible(tester, find.text('Plus tard'));
    expect(find.byType(ProfileStep), findsOneWidget);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Terminer'));
    expect(find.byType(HomeShell), findsOneWidget);
    expect(app.onboardingStore.done, isTrue);
  });

  testWidgets('a returning user sees the opening, then goes straight to the app', (tester) async {
    final app = TestApp(token: 'server-token', onboarded: true);
    await tester.pumpWidget(app.widget);
    await app.auth.restore();
    await tester.pump();

    expect(find.byType(SplashScreen), findsOneWidget, reason: 'the opening plays even with a session');
    expect(find.byType(HomeShell), findsNothing);

    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(HomeShell), findsOneWidget);
  });

  testWidgets('starting before the opening ends does not replay it after sign-in', (tester) async {
    final app = TestApp(onboarded: true);
    await tester.pumpWidget(app.widget);
    await app.auth.restore();
    await tester.pump(const Duration(milliseconds: 1900));

    await tester.tap(find.widgetWithText(FilledButton, 'Commencer'), warnIfMissed: false);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Continuer avec Google'));

    expect(find.byType(SplashScreen), findsNothing);
  });

  testWidgets('a stored session without onboarding resumes it', (tester) async {
    await TestApp(token: 'server-token').launch(tester);

    expect(find.byType(LocationStep), findsOneWidget);
  });

  testWidgets('signing out forgets onboarding for the next user', (tester) async {
    final app = TestApp(token: 'server-token', onboarded: true);
    await app.launch(tester);

    await tester.tap(find.bySemanticsLabel('Profil'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();

    expect(app.tokens.token, isNull);
    expect(app.onboardingStore.done, isFalse);
  });

  testWidgets('once signed in, shares the position every 5 seconds', (tester) async {
    final app = TestApp(token: 'server-token', onboarded: true, access: LocationAccess.granted);
    await app.launch(tester);

    expect(app.locations.sent, hasLength(1));
    await tester.pump(const Duration(seconds: 5));
    expect(app.locations.sent, hasLength(2));
  });

  testWidgets('stops sharing in the background and resumes in the foreground', (tester) async {
    final app = TestApp(token: 'server-token', onboarded: true, access: LocationAccess.granted);
    await app.launch(tester);

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(seconds: 20));
    expect(app.locations.sent, hasLength(1));

    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(app.locations.sent, hasLength(2));
  });

  testWidgets('follows the system light or dark setting', (tester) async {
    await tester.pumpWidget(TestApp().widget);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.system);
    expect(app.theme?.brightness, Brightness.light);
    expect(app.darkTheme?.brightness, Brightness.dark);
  });
}
