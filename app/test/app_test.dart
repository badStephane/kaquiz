import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/app.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/features/auth/data/auth_controller.dart';
import 'package:kaquiz/features/auth/data/auth_repository.dart';
import 'package:kaquiz/features/auth/ui/sign_in_screen.dart';
import 'package:kaquiz/features/splash/ui/splash_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

AuthController controllerWith(MemoryTokenStore tokens) => AuthController(AuthRepository(
      google: FakeGoogleIdTokenSource(),
      api: ApiClient(
        baseUrl: Uri.parse('http://server:8080'),
        httpClient: MockClient((_) async => http.Response('{"access_token":"server-token"}', 200)),
      ),
      tokens: tokens,
    ));

void main() {
  testWidgets('shows the splash while the session is checked', (tester) async {
    await tester.pumpWidget(KaquizApp(auth: controllerWith(MemoryTokenStore())));
    await tester.pumpAndSettle();

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Vérification de la session…'), findsOneWidget);
  });

  testWidgets('without a session, Commencer leads to the sign-in screen', (tester) async {
    final auth = controllerWith(MemoryTokenStore());
    await tester.pumpWidget(KaquizApp(auth: auth));
    await auth.restore();
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Commencer'));
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('with a stored session, goes straight past the splash', (tester) async {
    final auth = controllerWith(MemoryTokenStore('server-token'));
    await tester.pumpWidget(KaquizApp(auth: auth));
    await auth.restore();
    await tester.pumpAndSettle();

    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);
  });

  testWidgets('follows the system light or dark setting', (tester) async {
    await tester.pumpWidget(KaquizApp(auth: controllerWith(MemoryTokenStore())));

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.system);
    expect(app.theme?.brightness, Brightness.light);
    expect(app.darkTheme?.brightness, Brightness.dark);
  });
}
