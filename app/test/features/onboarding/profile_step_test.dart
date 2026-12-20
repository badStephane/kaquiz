import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaquiz/core/api/api_client.dart';
import 'package:kaquiz/features/onboarding/ui/profile_step.dart';
import 'package:kaquiz/features/profile/data/profile_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes.dart';

const json = {'content-type': 'application/json'};
const me = {'id': 7, 'name': 'Stéphane B.', 'avatar': '', 'email': 's@example.com'};

class ProfileServer {
  ProfileServer({this.getStatus = 200, this.putStatus = 200, this.putError = ''});

  int getStatus;
  int putStatus;
  String putError;
  final List<http.Request> puts = [];

  Future<http.Response> handle(http.Request request) async {
    if (request.method == 'PUT') {
      puts.add(request);
      if (putStatus != 200) return http.Response(jsonEncode({'error': putError}), putStatus, headers: json);
      return http.Response.bytes(utf8.encode(jsonEncode({...me, ...jsonDecode(request.body)})), 200, headers: json);
    }
    if (getStatus != 200) return http.Response('{"error":"nope"}', getStatus, headers: json);
    return http.Response.bytes(utf8.encode(jsonEncode(me)), 200, headers: json);
  }
}

class Outcome {
  int done = 0;
  int expired = 0;
}

Future<Outcome> pumpStep(WidgetTester tester, ProfileServer server) async {
  final outcome = Outcome();
  await tester.pumpWidget(MaterialApp(
    home: ProfileStep(
      profile: ProfileRepository(
        api: ApiClient(baseUrl: Uri.parse('http://server:8080'), httpClient: MockClient(server.handle)),
        tokens: MemoryTokenStore('server-token'),
      ),
      onDone: () => outcome.done++,
      onSessionExpired: () => outcome.expired++,
    ),
  ));
  await settleRequests(tester);
  return outcome;
}

Finder get nameField => find.byType(TextFormField).first;
Finder get finishButton => find.widgetWithText(FilledButton, 'Terminer');

/// Lets the fake server answer. Not pumpAndSettle: a spinner that stays up
/// (the gate removes the step in the app) would never settle.
Future<void> settleRequests(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapFinish(WidgetTester tester) async {
  await tester.ensureVisible(finishButton);
  await tester.tap(finishButton);
  await settleRequests(tester);
}

void main() {
  testWidgets('fills the form from the profile', (tester) async {
    await pumpStep(tester, ProfileServer());

    expect(find.text('ÉTAPE 2 SUR 2'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Stéphane B.'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 's@example.com'), findsOneWidget);
    expect(find.text('SB'), findsOneWidget);
  });

  testWidgets('finishes without a request when the name is unchanged', (tester) async {
    final server = ProfileServer();
    final outcome = await pumpStep(tester, server);

    await tapFinish(tester);

    expect(server.puts, isEmpty);
    expect(outcome.done, 1);
  });

  testWidgets('saves a new name, then finishes', (tester) async {
    final server = ProfileServer();
    final outcome = await pumpStep(tester, server);

    await tester.enterText(nameField, ' Steph ');
    await tapFinish(tester);

    expect(server.puts, hasLength(1));
    expect(jsonDecode(server.puts.single.body), {'name': 'Steph'});
    expect(outcome.done, 1);
  });

  testWidgets('updates the initials as the name is typed', (tester) async {
    await pumpStep(tester, ProfileServer());

    await tester.enterText(nameField, 'Ana Diaz');
    await tester.pump();

    expect(find.text('AD'), findsOneWidget);
  });

  testWidgets('refuses a blank name', (tester) async {
    final server = ProfileServer();
    final outcome = await pumpStep(tester, server);

    await tester.enterText(nameField, '   ');
    await tapFinish(tester);

    expect(find.text('Entrez le nom que verront vos amis.'), findsOneWidget);
    expect(server.puts, isEmpty);
    expect(outcome.done, 0);
  });

  testWidgets('stops typing at 30 characters', (tester) async {
    await pumpStep(tester, ProfileServer());

    await tester.enterText(nameField, 'a' * 40);

    expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, 'a' * 30);
  });

  testWidgets('explains a refused name and stays', (tester) async {
    final server = ProfileServer(putStatus: 400, putError: 'name must be at most 30 characters');
    final outcome = await pumpStep(tester, server);

    await tester.enterText(nameField, 'Steph');
    await tapFinish(tester);

    expect(find.textContaining('Ce nom n\'est pas accepté'), findsOneWidget);
    expect(outcome.done, 0);
  });

  testWidgets('offers to retry when the profile cannot load', (tester) async {
    final server = ProfileServer(getStatus: 500);
    await pumpStep(tester, server);

    expect(find.textContaining('Impossible de charger votre profil'), findsOneWidget);
    expect(tester.widget<FilledButton>(finishButton).onPressed, isNull);

    server.getStatus = 200;
    await tester.ensureVisible(find.text('Réessayer'));
    await tester.tap(find.text('Réessayer'));
    await settleRequests(tester);

    expect(find.widgetWithText(TextFormField, 'Stéphane B.'), findsOneWidget);
  });

  testWidgets('ends the session on a 401', (tester) async {
    final outcome = await pumpStep(tester, ProfileServer(getStatus: 401));

    expect(outcome.expired, 1);
  });
}
