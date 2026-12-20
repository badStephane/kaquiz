import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/theme/app_theme.dart';
import 'package:kaquiz/features/splash/ui/splash_screen.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpSplash(WidgetTester tester, {required bool isCheckingSession, VoidCallback? onStart}) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark,
    home: SplashScreen(isCheckingSession: isCheckingSession, onStart: onStart ?? () {}),
  ));
  await tester.pumpAndSettle();
}

Finder get startButton => find.widgetWithText(FilledButton, 'Commencer');

void main() {
  testWidgets('shows the brand and the tagline', (tester) async {
    await pumpSplash(tester, isCheckingSession: false);

    expect(find.bySemanticsLabel('kaquiz'), findsOneWidget);
    expect(find.text('Vos amis, sur la carte.'), findsOneWidget);
  });

  testWidgets('waits while the stored session is being checked', (tester) async {
    await pumpSplash(tester, isCheckingSession: true);

    expect(find.text('Vérification de la session…'), findsOneWidget);
    expect(tester.widget<FilledButton>(startButton).onPressed, isNull);
  });

  testWidgets('lets the user start once there is no session', (tester) async {
    var started = 0;
    await pumpSplash(tester, isCheckingSession: false, onStart: () => started++);

    expect(find.text('Vérification de la session…'), findsNothing);
    await tester.tap(startButton);

    expect(started, 1);
  });

  testWidgets('always uses the dark background, whatever the system theme', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: SplashScreen(isCheckingSession: false, onStart: () {}),
    ));
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppTheme.dark.scaffoldBackgroundColor);
  });
}
