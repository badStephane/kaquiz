import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/api/api_exception.dart';
import 'location_repository.dart';
import 'location_service.dart';

enum HeartbeatStatus {
  /// Started, nothing sent yet.
  starting,

  /// The last position reached the server.
  sharing,

  /// The user refused location; see [LocationHeartbeat.access].
  permissionDenied,

  /// The device's location service is off.
  serviceDisabled,

  /// The device could not tell where it is.
  noFix,

  /// The server could not be reached.
  offline,

  /// The server answered with an error.
  failed,
}

/// Sends the position every [interval] while the app is in the foreground:
/// the owner calls [start] when the app shows and [stop] when it hides.
///
/// It never asks for permission (onboarding and the map do), sends nothing
/// without a fix, and waits longer after each failed send, up to
/// [maxBackoff], so a server outage is not hammered.
class LocationHeartbeat extends ChangeNotifier {
  LocationHeartbeat({
    required this._permissions,
    required this._positions,
    required this._sender,
    required this._onSessionExpired,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const interval = Duration(seconds: 5);
  static const maxBackoff = Duration(seconds: 60);

  /// 5 s doubled 4 times passes [maxBackoff] already.
  static const _maxDoublings = 4;

  final LocationPermissions _permissions;
  final PositionSource _positions;
  final LocationSender _sender;
  final VoidCallback _onSessionExpired;
  final DateTime Function() _now;

  Timer? _timer;
  bool _isInFlight = false;
  bool _isDisposed = false;
  int _failures = 0;
  DateTime? _retryAt;

  HeartbeatStatus _status = HeartbeatStatus.starting;
  LocationAccess? _access;
  DevicePosition? _position;
  DateTime? _lastSentAt;

  HeartbeatStatus get status => _status;

  /// The last permission state read, null before the first tick.
  LocationAccess? get access => _access;

  /// The last position read from the device, sent or not.
  DevicePosition? get position => _position;

  /// When a position last reached the server.
  DateTime? get lastSentAt => _lastSentAt;

  bool get isRunning => _timer != null;

  /// The heartbeat's clock, so "sent 4 s ago" is measured on the same one.
  DateTime now() => _now();

  void start() {
    if (_isDisposed || isRunning) return;
    _timer = Timer.periodic(interval, (_) => _tick());
    _tick();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Tries now, without waiting for the back-off: after the user granted
  /// permission, for instance.
  void refresh() {
    _retryAt = null;
    _tick();
  }

  Future<void> _tick() async {
    if (_isInFlight || !isRunning) return;
    final retryAt = _retryAt;
    if (retryAt != null && _now().isBefore(retryAt)) return;

    _isInFlight = true;
    try {
      await _beat();
    } catch (error, stack) {
      // _beat handles every expected failure; this is a bug, not an outage.
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'location'));
      _set(HeartbeatStatus.failed);
    } finally {
      _isInFlight = false;
    }
  }

  Future<void> _beat() async {
    final access = await _permissions.check();
    _access = access;
    if (access != LocationAccess.granted) {
      _set(access == LocationAccess.serviceDisabled ? HeartbeatStatus.serviceDisabled : HeartbeatStatus.permissionDenied);
      return;
    }

    final DevicePosition position;
    try {
      position = await _positions.current();
    } catch (_) {
      // Timeouts and "no fix" are routine indoors; the next tick retries.
      _set(HeartbeatStatus.noFix);
      return;
    }
    _position = position;

    try {
      await _sender.send(position);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        stop();
        _onSessionExpired();
        return;
      }
      _backOff();
      _set(e.isNetworkError ? HeartbeatStatus.offline : HeartbeatStatus.failed);
      return;
    }
    _failures = 0;
    _retryAt = null;
    _lastSentAt = _now();
    _set(HeartbeatStatus.sharing);
  }

  /// After the n-th failure in a row, waits interval × 2^(n-1), capped.
  void _backOff() {
    _failures++;
    // Capping the exponent keeps a long outage from overflowing Duration.
    final wait = interval * math.pow(2, math.min(_failures - 1, _maxDoublings)).toInt();
    _retryAt = _now().add(wait > maxBackoff ? maxBackoff : wait);
  }

  void _set(HeartbeatStatus status) {
    if (_isDisposed) return;
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    stop();
    super.dispose();
  }
}
