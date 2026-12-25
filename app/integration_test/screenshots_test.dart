// Walks through every screen on demo data and saves a screenshot of each,
// for the README. Run it on a simulator, from app/:
//
//   flutter drive --driver=test_driver/screenshots.dart \
//     --target=integration_test/screenshots_test.dart \
//     --dart-define-from-file=config/secrets.json -d <simulator>
//
// The images land in docs/screenshots/; halve them before committing:
//   sips --resampleWidth 585 ../docs/screenshots/*.png
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kaquiz/app.dart';
import 'package:kaquiz/config/env.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/features/auth/data/auth_controller.dart';
import 'package:kaquiz/features/auth/data/auth_repository.dart';
import 'package:kaquiz/features/friends/data/friends_repository.dart';
import 'package:kaquiz/features/invites/data/invites_repository.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/map/ui/friend_sheet.dart';
import 'package:kaquiz/features/map/ui/map_tiles.dart';
import 'package:kaquiz/features/onboarding/data/onboarding_controller.dart';
import 'package:kaquiz/features/pings/data/pings_repository.dart';
import 'package:kaquiz/features/pings/ui/ping_card.dart';
import 'package:kaquiz/features/profile/data/profile_repository.dart';
import 'package:kaquiz/features/proximity/ui/proximity_alert_card.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/fakes.dart';
import 'demo_backend.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('screenshots', (tester) async {
    final backend = DemoBackend();
    final api = ApiClient(baseUrl: Uri.parse('http://demo:8080'), httpClient: MockClient(backend.handle));
    final tokens = MemoryTokenStore();
    final auth = AuthController(AuthRepository(google: FakeGoogleIdTokenSource(), api: api, tokens: tokens));

    await tester.pumpWidget(KaquizApp(
      services: AppServices(
        auth: auth,
        onboarding: OnboardingController(MemoryOnboardingStore()),
        profile: ProfileRepository(api: api, tokens: tokens),
        permissions: FakeLocationPermissions(afterRequest: LocationAccess.granted),
        positions: FakePositionSource(
          position: const DevicePosition(
            latitude: DemoBackend.myLatitude,
            longitude: DemoBackend.myLongitude,
            accuracy: 8,
          ),
        ),
        locations: FakeLocationSender(),
        invites: InvitesRepository(api: api, tokens: tokens),
        friends: FriendsRepository(api: api, tokens: tokens),
        pings: PingsRepository(api: api, tokens: tokens),
        mapTiles: MapTiles.fromApiKey(Env.cartoApiKey),
      ),
    ));
    await auth.restore();

    Future<void> shoot(String name) async {
      await tester.pump();
      await binding.takeScreenshot(name);
    }

    await wait(tester, const Duration(seconds: 3));
    await shoot('01-splash');

    await tapText(tester, 'Commencer');
    await shoot('02-sign-in');

    await tapText(tester, 'Continuer avec Google');
    await waitFor(tester, find.text('Autoriser la localisation'));
    await shoot('03-onboarding-location');

    await tapText(tester, 'Autoriser la localisation');
    await waitFor(tester, find.text('Terminer'));
    await shoot('04-onboarding-name');

    await tapText(tester, 'Terminer');
    await waitFor(tester, find.bySemanticsLabel(RegExp(r'^Awa Diop, ')));
    await wait(tester, const Duration(seconds: 4)); // map tiles
    await shoot('05-map');

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Awa Diop, ')).last);
    await waitFor(tester, find.text('Voir sa journée'));
    await wait(tester, const Duration(seconds: 3));
    await shoot('06-friend-sheet');

    await tapText(tester, 'Voir sa journée');
    await wait(tester, const Duration(seconds: 5)); // tiles and place names
    await shoot('07-day-history');
    await tester.pageBack();
    await wait(tester, const Duration(seconds: 1));
    Navigator.of(tester.element(find.byType(FriendSheet))).pop();
    await wait(tester, const Duration(seconds: 1));

    await openTab(tester, 'Amis');
    await shoot('08-friends');

    await openTab(tester, 'Demandes');
    await shoot('09-requests');

    await openTab(tester, 'Ajouter');
    await tester.enterText(find.byType(TextField), 'binta@example.com');
    await tester.tap(find.byTooltip('Rechercher'));
    await waitFor(tester, find.text('Envoyer une demande'));
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(tester, const Duration(seconds: 1));
    await shoot('10-add-friend');

    await openTab(tester, 'Profil');
    await shoot('11-profile');

    final privacy = find.text('Politique de confidentialité');
    await tester.scrollUntilVisible(privacy, 200, scrollable: find.byType(Scrollable).first);
    await wait(tester, const Duration(seconds: 2)); // a tap during the fling would only stop it
    await tapText(tester, 'Politique de confidentialité');
    await shoot('12-privacy');
    await tester.pageBack();
    await wait(tester, const Duration(seconds: 1));

    await openTab(tester, 'Carte');
    backend.isWaving = true;
    await waitFor(tester, find.byType(PingCard), timeout: const Duration(seconds: 15));
    await wait(tester, const Duration(seconds: 2));
    await shoot('13-wave');
    await tapText(tester, 'Plus tard');

    backend.isMoussaNearby = true;
    await waitFor(tester, find.byType(ProximityAlertCard), timeout: const Duration(seconds: 15));
    await wait(tester, const Duration(seconds: 2));
    await shoot('14-proximity');
    await tapText(tester, 'Ignorer');

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await wait(tester, const Duration(seconds: 4));
    await shoot('15-map-dark');
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// Lets [duration] of real time pass, drawing frames all along: the map,
/// the network and the timers run for real here.
Future<void> wait(WidgetTester tester, Duration duration) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 10)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) throw TestFailure('Timed out waiting for $finder');
    await tester.pump(const Duration(milliseconds: 100));
  }
  // Let entrance animations finish.
  await wait(tester, const Duration(milliseconds: 900));
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await wait(tester, const Duration(milliseconds: 1200));
}

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label).last);
  await wait(tester, const Duration(seconds: 2));
}
