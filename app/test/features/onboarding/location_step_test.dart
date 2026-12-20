import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/onboarding/ui/location_step.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes.dart';

Finder get primaryButton => find.byType(FilledButton);

Future<int Function()> pumpStep(WidgetTester tester, FakeLocationPermissions permissions) async {
  var nextCalls = 0;
  await tester.pumpWidget(MaterialApp(
    home: LocationStep(permissions: permissions, onNext: () => nextCalls++),
  ));
  await tester.pumpAndSettle();
  return () => nextCalls;
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String primaryLabel(WidgetTester tester) =>
    (tester.widget<Text>(find.descendant(of: primaryButton, matching: find.byType(Text))).data)!;

void main() {
  testWidgets('explains why the position is needed', (tester) async {
    await pumpStep(tester, FakeLocationPermissions());

    expect(find.text('ÉTAPE 1 SUR 2'), findsOneWidget);
    expect(find.text('Partagez votre position avec vos amis'), findsOneWidget);
    expect(find.textContaining('toutes les 5 secondes'), findsOneWidget);
    expect(primaryLabel(tester), 'Autoriser la localisation');
  });

  testWidgets('moves on once the user allows it', (tester) async {
    final permissions = FakeLocationPermissions(afterRequest: LocationAccess.granted);
    final nextCalls = await pumpStep(tester, permissions);

    await tapVisible(tester, primaryButton);

    expect(permissions.requestCalls, 1);
    expect(nextCalls(), 1);
  });

  testWidgets('is skipped when access is already granted', (tester) async {
    final nextCalls = await pumpStep(tester, FakeLocationPermissions(access: LocationAccess.granted));

    expect(nextCalls(), 1);
  });

  testWidgets('after a refusal, explains it and still lets the user go on', (tester) async {
    final nextCalls = await pumpStep(tester, FakeLocationPermissions(afterRequest: LocationAccess.denied));

    await tapVisible(tester, primaryButton);

    expect(nextCalls(), 0);
    expect(find.textContaining('vos amis ne vous verront pas'), findsOneWidget);
    await tapVisible(tester, find.text('Plus tard'));
    expect(nextCalls(), 1);
  });

  testWidgets('sends the user to the settings after a permanent refusal', (tester) async {
    final permissions = FakeLocationPermissions(access: LocationAccess.deniedForever);
    await pumpStep(tester, permissions);

    expect(primaryLabel(tester), 'Ouvrir les réglages');
    await tapVisible(tester, primaryButton);

    expect(permissions.requestCalls, 0);
    expect(permissions.openedSettingsFor, [LocationAccess.deniedForever]);
  });

  testWidgets('offers to turn the location service on', (tester) async {
    final permissions = FakeLocationPermissions(access: LocationAccess.serviceDisabled);
    await pumpStep(tester, permissions);

    expect(primaryLabel(tester), 'Activer la localisation');
    expect(find.textContaining('désactivée'), findsOneWidget);
    await tapVisible(tester, primaryButton);

    expect(permissions.openedSettingsFor, [LocationAccess.serviceDisabled]);
  });

  testWidgets('checks again on return from the settings', (tester) async {
    final permissions = FakeLocationPermissions(access: LocationAccess.deniedForever);
    final nextCalls = await pumpStep(tester, permissions);

    permissions.access = LocationAccess.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(nextCalls(), 1);
  });

  testWidgets('Plus tard moves on without asking', (tester) async {
    final permissions = FakeLocationPermissions();
    final nextCalls = await pumpStep(tester, permissions);

    await tapVisible(tester, find.text('Plus tard'));

    expect(permissions.requestCalls, 0);
    expect(nextCalls(), 1);
  });
}
