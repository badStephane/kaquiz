import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/core/theme/app_theme.dart';
import 'package:kaquiz/features/auth/data/auth_controller.dart';
import 'package:kaquiz/features/auth/data/auth_failure.dart';
import 'package:kaquiz/features/auth/data/auth_repository.dart';
import 'package:kaquiz/features/auth/ui/sign_in_screen.dart';
import 'package:kaquiz/features/legal/data/legal_texts.dart';
import 'package:kaquiz/features/legal/ui/legal_notice.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes.dart';

AuthController controllerAnswering(Future<http.Response> Function() answer) {
  return AuthController(AuthRepository(
    google: FakeGoogleIdTokenSource(),
    api: ApiClient(baseUrl: Uri.parse('http://server:8080'), httpClient: MockClient((_) => answer())),
    tokens: MemoryTokenStore(),
  ));
}

Future<void> pumpScreen(WidgetTester tester, AuthController controller) {
  return tester.pumpWidget(MaterialApp(home: SignInScreen(controller: controller)));
}

Finder get googleButton => find.widgetWithText(FilledButton, 'Continuer avec Google');

void main() {
  testWidgets('offers Google sign-in', (tester) async {
    await pumpScreen(tester, controllerAnswering(() async => http.Response('{}', 200)));

    expect(googleButton, findsOneWidget);
    expect(tester.widget<FilledButton>(googleButton).onPressed, isNotNull);
  });

  testWidgets('disables the button and shows progress while signing in', (tester) async {
    final response = Completer<http.Response>();
    await pumpScreen(tester, controllerAnswering(() => response.future));

    await tester.ensureVisible(googleButton);
    await tester.tap(googleButton);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    response.complete(http.Response('{"access_token":"server-token"}', 200));
    await tester.pumpAndSettle();
  });

  testWidgets('explains a failure in French', (tester) async {
    await pumpScreen(tester, controllerAnswering(() async => http.Response('{"error":"x"}', 409)));

    await tester.ensureVisible(googleButton);
    await tester.tap(googleButton);
    await tester.pumpAndSettle();

    expect(find.text(signInFailureMessage(AuthFailureReason.emailTaken)), findsOneWidget);
    expect(tester.widget<FilledButton>(googleButton).onPressed, isNotNull);
  });

  test('every failure reason has a message', () {
    for (final reason in AuthFailureReason.values) {
      expect(signInFailureMessage(reason), isNotEmpty, reason: '$reason');
    }
  });

  testWidgets('pitches the app as in the design', (tester) async {
    await pumpScreen(tester, controllerAnswering(() async => http.Response('{}', 200)));

    expect(find.text('Voyez où sont vos amis, en un coup d’œil.'), findsOneWidget);
    expect(find.textContaining('Seuls les amis que vous acceptez voient votre position.'), findsOneWidget);
  });

  testWidgets('opens the terms and the privacy policy', (tester) async {
    await pumpScreen(tester, controllerAnswering(() async => http.Response('{}', 200)));
    expect(find.textContaining('En continuant, vous acceptez'), findsOneWidget);

    for (final document in [termsOfUse, privacyPolicy]) {
      await tester.ensureVisible(find.byType(LegalNotice));
      await tester.pumpAndSettle();
      await tester.tapOnText(find.textRange.ofSubstring(document.linkLabel));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, document.title), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    }
  });

  testWidgets('hides the decorative map from screen readers', (tester) async {
    await pumpScreen(tester, controllerAnswering(() async => http.Response('{}', 200)));

    expect(find.bySemanticsLabel(RegExp(r'^(AD|IS|MK)$')), findsNothing);
  });

  testWidgets('fits a small phone in both themes', (tester) async {
    tester.view.physicalSize = const Size(640, 1136); // 320 x 568 pt
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: SignInScreen(controller: controllerAnswering(() async => http.Response('{}', 200))),
      ));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(googleButton, 100, scrollable: find.byType(Scrollable).first);
      expect(googleButton, findsOneWidget);
    }
  });
}
