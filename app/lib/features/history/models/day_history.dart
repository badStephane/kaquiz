/// A place where a friend stayed today, from `GET /friends/{id}/history`.
class DayStop {
  const DayStop({
    required this.latitude,
    required this.longitude,
    required this.place,
    required this.arrivedAt,
    this.leftAt,
  });

  /// Throws [FormatException] when a field is missing or out of range.
  factory DayStop.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) throw const FormatException('a stop must be an object');
    final latitude = _coordinate(json['latitude'], 90);
    final longitude = _coordinate(json['longitude'], 180);
    final arrivedAt = _date(json['arrived_at']);
    if (arrivedAt == null) throw const FormatException('a stop needs arrived_at');
    final rawLeftAt = json['left_at'];
    final leftAt = rawLeftAt == null || rawLeftAt == '' ? null : _date(rawLeftAt);
    if (leftAt == null && rawLeftAt != null && rawLeftAt != '') throw FormatException('bad left_at $rawLeftAt');
    return DayStop(
      latitude: latitude,
      longitude: longitude,
      place: json['place'] is String ? (json['place'] as String).trim() : '',
      arrivedAt: arrivedAt,
      leftAt: leftAt,
    );
  }

  final double latitude;
  final double longitude;

  /// The server's name for the place, or empty: the app then asks the
  /// phone's geocoder.
  final String place;
  final DateTime arrivedAt;

  /// Null while the friend is still there.
  final DateTime? leftAt;

  bool get isCurrent => leftAt == null;

  static double _coordinate(Object? value, double limit) {
    if (value is! num || value.isNaN || value.abs() > limit) throw FormatException('bad coordinate $value');
    return value.toDouble();
  }

  static DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;
}

/// A friend's day: the stops, newest first, or [isShared] false when the
/// friend keeps it to themselves.
class DayHistory {
  const DayHistory({required this.isShared, required this.stops});

  factory DayHistory.fromJson(Map<String, dynamic> json) {
    final shared = json['shared'];
    final stops = json['stops'];
    if (shared is! bool) throw const FormatException('shared must be a boolean');
    if (stops is! List<Object?>) throw const FormatException('stops must be a list');
    return DayHistory(isShared: shared, stops: List.unmodifiable(stops.map(DayStop.fromJson)));
  }

  final bool isShared;
  final List<DayStop> stops;
}
