import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/friends/models/friend.dart';
import 'package:kaquiz/features/history/models/day_history.dart';
import 'package:kaquiz/features/history/ui/day_history_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes.dart';

const awa = Friend(id: 2, name: 'Awa Diop', avatar: '');
final now = DateTime(2026, 12, 22, 18);

DayStop stopAt(double latitude, {required int arrivedHour, int? leftHour, String place = ''}) => DayStop(
      latitude: latitude,
      longitude: -17.44,
      place: place,
      arrivedAt: DateTime(2026, 12, 22, arrivedHour),
      leftAt: leftHour == null ? null : DateTime(2026, 12, 22, leftHour),
    );

/// Answers each fetch with the next of [answers], the last one again once
/// they run out: a [DayHistory], or an [ApiException] to throw.
class Days {
  Days(this.answers);

  final List<Object> answers;
  int calls = 0;

  Future<DayHistory> fetch() async {
    final answer = answers[calls < answers.length ? calls : answers.length - 1];
    calls++;
    if (answer is ApiException) throw answer;
    return answer as DayHistory;
  }
}

Future<void> pumpDay(WidgetTester tester, Days days, {FakePlaceNamer? places}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: DayHistoryScreen(friend: awa, fetch: days.fetch, places: places ?? FakePlaceNamer(), now: () => now),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the day, newest first, named by the server or the phone', (tester) async {
    final places = FakePlaceNamer({'14.69,-17.44': 'Rue 10, Médina'});
    await pumpDay(
      tester,
      Days([
        DayHistory(isShared: true, stops: [
          stopAt(14.69, arrivedHour: 16),
          stopAt(14.70, arrivedHour: 9, leftHour: 12, place: 'Marché Kermel'),
          stopAt(14.71, arrivedHour: 7, leftHour: 8),
        ]),
      ]),
      places: places,
    );

    expect(find.text('La journée d\'Awa'), findsOneWidget);
    expect(find.text('Rue 10, Médina'), findsOneWidget);
    expect(find.text('Depuis 16:00 · 2 h'), findsOneWidget);
    expect(find.text('Maintenant'), findsOneWidget);
    expect(find.text('Marché Kermel'), findsOneWidget);
    expect(find.text('09:00 – 12:00 · 3 h'), findsOneWidget);
    expect(find.text('Lieu sans nom'), findsOneWidget);
    expect(places.lookUps, 2, reason: 'the server already named the market');
    // Numbered in the order of the day, on the map and in the list.
    expect(find.text('3'), findsNWidgets(2));
    expect(find.text('1'), findsNWidgets(2));
  });

  testWidgets('says the place is being looked up until the phone answers', (tester) async {
    final answer = Completer<String?>();
    await tester.pumpWidget(MaterialApp(
      home: DayHistoryScreen(
        friend: awa,
        fetch: Days([DayHistory(isShared: true, stops: [stopAt(14.69, arrivedHour: 16)])]).fetch,
        places: _SlowPlaces(answer.future),
        now: () => now,
      ),
    ));
    await tester.pump();

    expect(find.text('Recherche du lieu…'), findsOneWidget);

    answer.complete('Rue 10, Médina');
    await tester.pump();
    expect(find.text('Rue 10, Médina'), findsOneWidget);
  });

  testWidgets('says when the friend does not share their day', (tester) async {
    await pumpDay(tester, Days([const DayHistory(isShared: false, stops: [])]));

    expect(find.text('Awa ne partage pas sa journée'), findsOneWidget);
  });

  testWidgets('says when there is no place yet', (tester) async {
    await pumpDay(tester, Days([const DayHistory(isShared: true, stops: [])]));

    expect(find.text('Pas encore de lieu'), findsOneWidget);
  });

  testWidgets('says when the friend is no longer a friend', (tester) async {
    await pumpDay(tester, Days([const ApiException(statusCode: 404, message: 'friend not found')]));

    expect(find.text('Awa ne fait plus partie de vos amis'), findsOneWidget);
    expect(find.text('Réessayer'), findsNothing);
  });

  testWidgets('offers to retry after a failure', (tester) async {
    final days = Days([
      const ApiException(statusCode: null, message: 'offline'),
      DayHistory(isShared: true, stops: [stopAt(14.69, arrivedHour: 16)]),
    ]);
    await pumpDay(tester, days);
    expect(find.text('Impossible de joindre le serveur'), findsOneWidget);

    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Maintenant'), findsOneWidget);
    expect(days.calls, 2);
  });

  testWidgets('keeps the day shown when a refresh fails', (tester) async {
    final days = Days([
      DayHistory(isShared: true, stops: [stopAt(14.69, arrivedHour: 16)]),
      const ApiException(statusCode: 500, message: 'boom'),
    ]);
    await pumpDay(tester, days);

    await tester.fling(find.text('Maintenant'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(days.calls, 2);
    expect(find.text('Maintenant'), findsOneWidget);
    expect(find.text('La journée n\'a pas pu être chargée'), findsNothing);
  });
}

class _SlowPlaces extends FakePlaceNamer {
  _SlowPlaces(this.answer);

  final Future<String?> answer;

  @override
  Future<String?> nameOf(double latitude, double longitude) => answer;
}
