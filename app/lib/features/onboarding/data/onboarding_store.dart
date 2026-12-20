import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Remembers, between launches, that the user went through onboarding.
abstract interface class OnboardingStore {
  Future<bool> isDone();
  Future<void> markDone();
  Future<void> clear();
}

/// Kept next to the access token, so both live and go together.
class SecureOnboardingStore implements OnboardingStore {
  SecureOnboardingStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'onboarding_done';
  static const _done = 'true';
  final FlutterSecureStorage _storage;

  @override
  Future<bool> isDone() async => await _storage.read(key: _key) == _done;

  @override
  Future<void> markDone() => _storage.write(key: _key, value: _done);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
