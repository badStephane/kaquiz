import 'package:kaquiz/features/auth/data/google_id_token_source.dart';
import 'package:kaquiz/features/auth/data/token_store.dart';
import 'package:kaquiz/core/api/api_exception.dart';
import 'package:kaquiz/features/history/data/place_names.dart';
import 'package:kaquiz/features/location/location_repository.dart';
import 'package:kaquiz/features/location/location_service.dart';
import 'package:kaquiz/features/onboarding/data/onboarding_store.dart';

/// Stands in for Google Sign-In: returns [idToken] (null means the user
/// cancelled), or throws [error].
class FakeGoogleIdTokenSource implements GoogleIdTokenSource {
  FakeGoogleIdTokenSource({this.idToken = 'google-id-token', this.error});

  String? idToken;
  Object? error;
  int signInCalls = 0;
  int signOutCalls = 0;

  @override
  Future<String?> signIn() async {
    signInCalls++;
    final error = this.error;
    if (error != null) throw error;
    return idToken;
  }

  @override
  Future<void> signOut() async => signOutCalls++;
}

/// Keeps the token in memory instead of the platform's secure storage.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);

  String? token;
  Object? readError;

  @override
  Future<String?> read() async {
    final error = readError;
    if (error != null) throw error;
    return token;
  }

  @override
  Future<void> write(String token) async => this.token = token;

  @override
  Future<void> clear() async => token = null;
}

/// Keeps the onboarding flag in memory.
class MemoryOnboardingStore implements OnboardingStore {
  MemoryOnboardingStore({this.done = false});

  bool done;
  Object? error;

  @override
  Future<bool> isDone() async {
    final error = this.error;
    if (error != null) throw error;
    return done;
  }

  @override
  Future<void> markDone() async {
    final error = this.error;
    if (error != null) throw error;
    done = true;
  }

  @override
  Future<void> clear() async => done = false;
}

/// Answers [access] to check, and [afterRequest] (default: [access]) once
/// the user has been asked.
class FakeLocationPermissions implements LocationPermissions {
  FakeLocationPermissions({this.access = LocationAccess.denied, this.afterRequest});

  LocationAccess access;
  LocationAccess? afterRequest;
  int requestCalls = 0;
  final List<LocationAccess> openedSettingsFor = [];

  @override
  Future<LocationAccess> check() async => access;

  @override
  Future<LocationAccess> request() async {
    requestCalls++;
    access = afterRequest ?? access;
    return access;
  }

  @override
  Future<bool> openSettings(LocationAccess access) async {
    openedSettingsFor.add(access);
    return true;
  }
}

const dakar = DevicePosition(latitude: 14.6928, longitude: -17.4467, accuracy: 12);

/// Answers [position], or throws [error].
class FakePositionSource implements PositionSource {
  FakePositionSource({this.position = dakar});

  DevicePosition position;
  Object? error;
  int calls = 0;

  @override
  Future<DevicePosition> current() async {
    calls++;
    final error = this.error;
    if (error != null) throw error;
    return position;
  }
}

/// Records what would be sent to POST /locations, or throws [error].
class FakeLocationSender implements LocationSender {
  final List<DevicePosition> sent = [];
  ApiException? error;

  @override
  Future<void> send(DevicePosition position) async {
    final error = this.error;
    if (error != null) throw error;
    sent.add(position);
  }
}

/// Names places from [names], keyed by "latitude,longitude"; null for the
/// others. [lookUps] counts the calls.
class FakePlaceNamer implements PlaceNamer {
  FakePlaceNamer([this.names = const {}]);

  final Map<String, String> names;
  int lookUps = 0;

  @override
  Future<String?> nameOf(double latitude, double longitude) async {
    lookUps++;
    return names['$latitude,$longitude'];
  }
}
