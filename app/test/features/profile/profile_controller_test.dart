import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/action_outcome.dart';
import 'package:kaquiz/features/profile/data/profile_controller.dart';

import '../../support/fake_invites_server.dart';

class Setup {
  Setup([FakeInvitesServer? server]) : server = server ?? FakeInvitesServer() {
    controller = ProfileController(
      repository: this.server.profileRepository(),
      onSessionExpired: () => expirations++,
    );
  }

  final FakeInvitesServer server;
  late final ProfileController controller;
  int expirations = 0;
}

void main() {
  test('loads the profile', () async {
    final s = Setup();

    await s.controller.load();

    expect(s.controller.status, ProfileStatus.ready);
    expect(s.controller.me?.name, 'Ana');
  });

  test('keeps the profile shown when a reload fails', () async {
    final s = Setup();
    await s.controller.load();

    s.server.failWith = 500;
    await s.controller.load();

    expect(s.controller.status, ProfileStatus.ready);
    expect(s.controller.me?.name, 'Ana');
  });

  test('fails when the first load fails, and retries', () async {
    final s = Setup(FakeInvitesServer()..failWith = 500);
    await s.controller.load();
    expect(s.controller.status, ProfileStatus.failed);

    s.server.failWith = null;
    await s.controller.retry();

    expect(s.controller.status, ProfileStatus.ready);
  });

  test('ends the session on a 401', () async {
    final s = Setup(FakeInvitesServer()..failWith = 401);

    await s.controller.load();

    expect(s.expirations, 1);
  });

  test('renames the user', () async {
    final s = Setup();
    await s.controller.load();

    final error = await s.controller.rename('  Ana Ndiaye ');

    expect(error, isNull);
    expect(s.controller.me?.name, 'Ana Ndiaye');
    expect(s.server.me['name'], 'Ana Ndiaye');
  });

  test('explains a refused name', () async {
    final s = Setup();
    await s.controller.load();
    s.server.postStatus = 400;

    final error = await s.controller.rename('x');

    expect(error, contains('30 caractères'));
    expect(s.controller.me?.name, 'Ana');
    expect(s.controller.isSavingName, isFalse);
  });

  test('turns a setting off at once and keeps it once saved', () async {
    final s = Setup();
    await s.controller.load();

    final saving = s.controller.setProximityAlerts(false);
    expect(s.controller.me?.proximityAlerts, isFalse);
    expect(s.controller.isSavingProximityAlerts, isTrue);

    expect(await saving, ActionOutcome.done);
    expect(s.controller.me?.proximityAlerts, isFalse);
    expect(s.server.me['proximity_alerts'], isFalse);
    expect(s.controller.isSavingProximityAlerts, isFalse);
  });

  test('puts a setting back when it is not saved', () async {
    final s = Setup();
    await s.controller.load();
    s.server.postStatus = 500;

    final outcome = await s.controller.setShareDay(false);

    expect(outcome, ActionOutcome.failed);
    expect(s.controller.me?.shareDay, isTrue);
  });

  test('saves both settings at once without losing either', () async {
    final s = Setup();
    await s.controller.load();

    await Future.wait([s.controller.setProximityAlerts(false), s.controller.setShareDay(false)]);

    expect(s.controller.me?.proximityAlerts, isFalse);
    expect(s.controller.me?.shareDay, isFalse);
  });
}
