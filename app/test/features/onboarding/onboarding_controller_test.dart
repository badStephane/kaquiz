import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/onboarding/data/onboarding_controller.dart';

import '../../support/fakes.dart';

void main() {
  test('is unknown until loaded', () {
    expect(OnboardingController(MemoryOnboardingStore()).status, OnboardingStatus.unknown);
  });

  test('is needed for a user who never finished it', () async {
    final controller = OnboardingController(MemoryOnboardingStore());

    await controller.load();

    expect(controller.status, OnboardingStatus.needed);
  });

  test('is done once finished, and stays done after a restart', () async {
    final store = MemoryOnboardingStore();
    final controller = OnboardingController(store);
    await controller.load();

    await controller.complete();
    final restarted = OnboardingController(store);
    await restarted.load();

    expect(controller.status, OnboardingStatus.done);
    expect(restarted.status, OnboardingStatus.done);
  });

  test('reset forgets it, so the next user sees onboarding', () async {
    final store = MemoryOnboardingStore(done: true);
    final controller = OnboardingController(store);
    await controller.load();

    await controller.reset();
    await controller.load();

    expect(controller.status, OnboardingStatus.needed);
  });

  test('shows onboarding again when the flag cannot be read', () async {
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previous);
    final controller = OnboardingController(MemoryOnboardingStore(done: true)..error = StateError('keychain locked'));

    await controller.load();

    expect(controller.status, OnboardingStatus.needed);
    expect(errors, hasLength(1));
  });

  test('moves on even when the flag cannot be saved', () async {
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previous);
    final controller = OnboardingController(MemoryOnboardingStore()..error = StateError('keychain locked'));

    await controller.complete();

    expect(controller.status, OnboardingStatus.done);
    expect(errors, hasLength(1));
  });
}
