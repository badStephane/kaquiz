/// A friend's last known position. The server sends the coordinates as
/// strings (swagger 1.0.0); they are numbers here.
class FriendLocation {
  const FriendLocation({required this.latitude, required this.longitude, required this.recordedAt});

  /// Throws [FormatException] when a field is missing, not a number or out
  /// of range.
  factory FriendLocation.fromJson(Map<String, dynamic> json) {
    final latitude = _coordinate(json['latitude'], 90);
    final longitude = _coordinate(json['longitude'], 180);
    final timestamp = json['timestamp'];
    final recordedAt = timestamp is String ? DateTime.tryParse(timestamp) : null;
    if (recordedAt == null) throw const FormatException('a location needs a timestamp');
    return FriendLocation(latitude: latitude, longitude: longitude, recordedAt: recordedAt);
  }

  final double latitude;
  final double longitude;
  final DateTime recordedAt;

  static double _coordinate(Object? value, double limit) {
    final number = switch (value) {
      String text => double.tryParse(text),
      num n => n.toDouble(),
      _ => null,
    };
    if (number == null || number.isNaN || number.abs() > limit) {
      throw FormatException('bad coordinate $value');
    }
    return number;
  }
}

/// An item of `GET /friends`.
class Friend {
  const Friend({required this.id, required this.name, required this.avatar, this.location});

  factory Friend.fromJson(Object? json) {
    if (json is! Map<String, dynamic> || json['id'] is! int) {
      throw const FormatException('a friend needs an integer id');
    }
    final location = json['location'];
    return Friend(
      id: json['id'] as int,
      name: json['name'] is String ? json['name'] as String : '',
      avatar: json['avatar'] is String ? json['avatar'] as String : '',
      location: switch (location) {
        null => null,
        Map<String, dynamic> map => FriendLocation.fromJson(map),
        _ => throw const FormatException('location must be an object or null'),
      },
    );
  }

  final int id;
  final String name;

  /// The name, or "Cet ami" when it is blank.
  String get displayName => name.isEmpty ? 'Cet ami' : name;

  /// The avatar's URL, or empty.
  final String avatar;

  /// Null until the friend sends a position.
  final FriendLocation? location;
}
