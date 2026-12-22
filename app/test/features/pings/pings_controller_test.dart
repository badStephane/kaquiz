import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/pings/data/pings_controller.dart';

import '../../support/fake_invites_server.dart';

class Setup {
  Setup() {
    controller = PingsController(repository: server.pingsRepository(), onSessionExpired: () => expirations++);
    addTearDown(controller.dispose);
  }

  final server = FakeInvitesServer();
  late final PingsController controller;
  int expirations = 0;

  /// The query of each `GET /pings` call.
  List<String> get fetches =>
      [for (final r in server.requests) if (r.method == 'GET' && r.url.path == '/api/pings') r.url.query];
}

void main() {
  final t0 = DateTime.utc(2026, 12, 22, 10);

  test('shows a received ping', () async {
    final s = Setup();
    s.server.pingFrom(2, 'Awa Diop', at: t0);

    await s.controller.refresh();

    expect(s.controller.current?.sender.name, 'Awa Diop');
  });

  test("asks only for pings newer than the last one seen, by the server's clock", () async {
    final s = Setup();
    s.server.pingFrom(2, 'Awa Diop', at: t0);
    await s.controller.refresh();

    await s.controller.refresh();

    expect(s.fetches.first, isEmpty);
    expect(Uri.splitQueryString(s.fetches.last)['since'], t0.toIso8601String());
  });

  test('shows pings one at a time, oldest first', () async {
    final s = Setup();
    s.server
      ..pingFrom(2, 'Awa Diop', at: t0)
      ..pingFrom(3, 'Ibrahima Sarr', at: t0.add(const Duration(seconds: 10)));
    await s.controller.refresh();
    expect(s.controller.current?.sender.id, 2);

    s.controller.dismiss();
    expect(s.controller.current?.sender.id, 3);

    s.controller.dismiss();
    expect(s.controller.current, isNull);
  });

  test('shows several pings from one friend once, as the newest', () async {
    final s = Setup();
    s.server
      ..pingFrom(2, 'Awa Diop', at: t0)
      ..pingFrom(2, 'Awa Diop', at: t0.add(const Duration(minutes: 1)));
    await s.controller.refresh();

    expect(s.controller.current?.createdAt, t0.add(const Duration(minutes: 1)));
    s.controller.dismiss();
    expect(s.controller.current, isNull);
  });

  test('a later ping from a friend already waiting does not add a second card', () async {
    final s = Setup();
    s.server.pingFrom(2, 'Awa Diop', at: t0);
    await s.controller.refresh();

    s.server.pingFrom(2, 'Awa Diop', at: t0.add(const Duration(seconds: 30)));
    await s.controller.refresh();
    s.controller.dismiss();

    expect(s.controller.current, isNull);
  });

  test('keeps waiting pings when a fetch fails', () async {
    final s = Setup();
    s.server.pingFrom(2, 'Awa Diop', at: t0);
    await s.controller.refresh();

    s.server.failWith = 500;
    await s.controller.refresh();

    expect(s.controller.current?.sender.id, 2);
    expect(s.expirations, 0);
  });

  test('ends the session on a 401', () async {
    final s = Setup();
    s.server.failWith = 401;

    await s.controller.refresh();

    expect(s.expirations, 1);
  });

  test('waves at a friend', () async {
    final s = Setup();

    final waving = s.controller.wave(2);
    expect(s.controller.isWaving(2), isTrue);

    expect(await waving, WaveOutcome.sent);
    expect(s.server.waves, [2]);
    expect(s.controller.isWaving(2), isFalse);
  });

  test('tells why a wave did not go', () async {
    final s = Setup();

    for (final (status, outcome) in [
      (429, WaveOutcome.tooSoon),
      (404, WaveOutcome.notFriend),
      (500, WaveOutcome.failed),
    ]) {
      s.server.waveStatus = status;
      expect(await s.controller.wave(2), outcome, reason: '$status');
    }
    expect(s.server.waves, isEmpty);
    expect(s.expirations, 0);
  });

  test('a wave refused with 401 ends the session', () async {
    final s = Setup();
    s.server.waveStatus = 401;

    expect(await s.controller.wave(2), WaveOutcome.sessionExpired);
    expect(s.expirations, 1);
  });

  test('a wave without network is offline', () async {
    final s = Setup();
    s.server.isOffline = true;

    expect(await s.controller.wave(2), WaveOutcome.offline);
  });
}
