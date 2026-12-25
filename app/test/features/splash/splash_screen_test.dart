import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/theme/app_theme.dart';
import 'package:kaquiz/features/splash/ui/splash_intro.dart';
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

  double opacityOf(WidgetTester tester, String text) {
    final opacity = tester.widget<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first);
    return opacity.opacity;
  }

  testWidgets('opens with the radar, then the logo lands, then the text appears', (tester) async {
    await tester.pumpWidget(MaterialApp(home: SplashScreen(isCheckingSession: false, onStart: () {})));

    await tester.pump(const Duration(milliseconds: 300));
    expect(opacityOf(tester, 'Vos amis, sur la carte.'), 0, reason: 'the radar plays first');

    await tester.pump(SplashTimeline.duration);
    expect(opacityOf(tester, 'Vos amis, sur la carte.'), 1);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is RadarPainter), findsOneWidget);
  });

  testWidgets('skips the opening when the system asks for less motion', (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: SplashScreen(isCheckingSession: false, onStart: () {})),
    ));
    await tester.pump();

    expect(opacityOf(tester, 'Vos amis, sur la carte.'), 1);
  });

  testWidgets('plays the opening once, not again when the session check ends', (tester) async {
    Widget splash(bool checking) => MaterialApp(home: SplashScreen(isCheckingSession: checking, onStart: () {}));
    await tester.pumpWidget(splash(true));
    await tester.pumpAndSettle();

    await tester.pumpWidget(splash(false));
    await tester.pump();

    expect(opacityOf(tester, 'Vos amis, sur la carte.'), 1);
  });

  testWidgets('says when the opening has played to the end', (tester) async {
    var done = 0;
    await tester.pumpWidget(MaterialApp(
      home: SplashScreen(isCheckingSession: true, onStart: () {}, onIntroDone: () => done++),
    ));

    await tester.pump(SplashTimeline.duration ~/ 2);
    expect(done, 0);

    await tester.pumpAndSettle();
    expect(done, 1);
  });

  testWidgets('says the opening is done at once when the system asks for less motion', (tester) async {
    var done = 0;
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: SplashScreen(isCheckingSession: true, onStart: () {}, onIntroDone: () => done++)),
    ));
    await tester.pump();

    expect(done, 1);
  });
}
