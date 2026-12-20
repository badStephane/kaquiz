import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/location/location_heartbeat.dart';
import 'package:kaquiz/features/location/location_service.dart';

import '../../support/fakes.dart';

const here = dakar;

class Harness {
  Harness({LocationAccess access = LocationAccess.granted}) : permissions = FakeLocationPermissions(access: access) {
    heartbeat = LocationHeartbeat(
      permissions: permissions,
      positions: positions,
      sender: sender,
      onSessionExpired: () => expired++,
      now: () => clock,
    );
  }

  final FakeLocationPermissions permissions;
  final positions = FakePositionSource();
  final sender = FakeLocationSender();
  late final LocationHeartbeat heartbeat;
  DateTime clock = DateTime(2026, 12, 20, 12);
  int expired = 0;

  /// Moves the fake clock and the test's timers forward together.
  Future<void> advance(WidgetTester tester, Duration by) async {
    clock = clock.add(by);
    await tester.pump(by);
  }
}

void main() {
  testWidgets('sends the position at once, then every 5 seconds', (tester) async {
    final h = Harness();

    h.heartbeat.start();
    await tester.pump();
    expect(h.sender.sent, hasLength(1));
    expect(h.heartbeat.status, HeartbeatStatus.sharing);
    expect(h.heartbeat.lastSentAt, h.clock);
    expect(h.heartbeat.position, here);

    await h.advance(tester, LocationHeartbeat.interval);
    await h.advance(tester, LocationHeartbeat.interval);
    expect(h.sender.sent, hasLength(3));

    h.heartbeat.dispose();
  });

  testWidgets('stops sending when stopped, and resumes on start', (tester) async {
    final h = Harness();
    h.heartbeat.start();
    await tester.pump();

    h.heartbeat.stop();
    await h.advance(tester, LocationHeartbeat.interval * 3);
    expect(h.sender.sent, hasLength(1));
    expect(h.heartbeat.isRunning, isFalse);

    h.heartbeat.start();
    await tester.pump();
    expect(h.sender.sent, hasLength(2));

    h.heartbeat.dispose();
  });

  testWidgets('starting twice does not double the rate', (tester) async {
    final h = Harness();

    h.heartbeat.start();
    h.heartbeat.start();
    await tester.pump();
    await h.advance(tester, LocationHeartbeat.interval);

    expect(h.sender.sent, hasLength(2));
    h.heartbeat.dispose();
  });

  testWidgets('without permission, reads nothing and sends nothing', (tester) async {
    for (final (access, status) in [
      (LocationAccess.denied, HeartbeatStatus.permissionDenied),
      (LocationAccess.deniedForever, HeartbeatStatus.permissionDenied),
      (LocationAccess.serviceDisabled, HeartbeatStatus.serviceDisabled),
    ]) {
      final h = Harness(access: access);

      h.heartbeat.start();
      await tester.pump();

      expect(h.heartbeat.status, status, reason: '$access');
      expect(h.heartbeat.access, access);
      expect(h.positions.calls, 0);
      expect(h.sender.sent, isEmpty);
      h.heartbeat.dispose();
    }
  });

  testWidgets('picks up a permission granted later', (tester) async {
    final h = Harness(access: LocationAccess.denied);
    h.heartbeat.start();
    await tester.pump();

    h.permissions.access = LocationAccess.granted;
    await h.advance(tester, LocationHeartbeat.interval);

    expect(h.heartbeat.status, HeartbeatStatus.sharing);
    expect(h.sender.sent, hasLength(1));
    h.heartbeat.dispose();
  });

  testWidgets('without a fix, says so and sends nothing', (tester) async {
    final h = Harness();
    h.positions.error = StateError('timeout');

    h.heartbeat.start();
    await tester.pump();

    expect(h.heartbeat.status, HeartbeatStatus.noFix);
    expect(h.sender.sent, isEmpty);
    h.heartbeat.dispose();
  });

  testWidgets('backs off while the server cannot be reached, then recovers', (tester) async {
    final h = Harness();
    h.sender.error = const ApiException.network();
    h.heartbeat.start();
    await tester.pump();
    expect(h.heartbeat.status, HeartbeatStatus.offline);

    // Failures 1..4 wait 5, 10, 20, 40 s: tries at 0, 5, 15 and 35 s, the
    // next one not before 75 s.
    for (var i = 0; i < 14; i++) {
      await h.advance(tester, LocationHeartbeat.interval);
    }
    expect(h.positions.calls, 4);

    h.sender.error = null;
    for (var i = 0; i < 12; i++) {
      await h.advance(tester, LocationHeartbeat.interval);
    }
    expect(h.heartbeat.status, HeartbeatStatus.sharing);
    final sent = h.sender.sent.length;
    await h.advance(tester, LocationHeartbeat.interval);
    expect(h.sender.sent.length, sent + 1, reason: 'back to every 5 s');
    h.heartbeat.dispose();
  });

  testWidgets('a server error is told apart from being offline', (tester) async {
    final h = Harness();
    h.sender.error = const ApiException(statusCode: 500, message: 'boom');

    h.heartbeat.start();
    await tester.pump();

    expect(h.heartbeat.status, HeartbeatStatus.failed);
    h.heartbeat.dispose();
  });

  testWidgets('stops and ends the session on a 401', (tester) async {
    final h = Harness();
    h.sender.error = const ApiException(statusCode: 401, message: 'unauthorized');

    h.heartbeat.start();
    await tester.pump();
    await h.advance(tester, LocationHeartbeat.interval * 2);

    expect(h.expired, 1);
    expect(h.heartbeat.isRunning, isFalse);
    expect(h.positions.calls, 1);
    h.heartbeat.dispose();
  });

  testWidgets('refresh tries at once, even during a back-off', (tester) async {
    final h = Harness(access: LocationAccess.denied);
    h.heartbeat.start();
    await tester.pump();

    h.permissions.access = LocationAccess.granted;
    h.heartbeat.refresh();
    await tester.pump();

    expect(h.sender.sent, hasLength(1));
    h.heartbeat.dispose();
  });

  testWidgets('a long outage keeps retrying once a minute', (tester) async {
    final h = Harness();
    h.sender.error = const ApiException.network();
    h.heartbeat.start();
    await tester.pump();

    // Two hours down: 120+ failures must not overflow the back-off.
    for (var i = 0; i < 2 * 60 * 12; i++) {
      await h.advance(tester, LocationHeartbeat.interval);
    }
    final before = h.positions.calls;
    for (var i = 0; i < 12; i++) {
      await h.advance(tester, LocationHeartbeat.interval);
    }

    expect(h.positions.calls - before, 1);
    h.heartbeat.dispose();
  });
}
