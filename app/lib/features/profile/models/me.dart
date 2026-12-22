/// The signed-in user's own profile: swagger's `Me`.
class Me {
  const Me({
    required this.id,
    required this.name,
    required this.avatar,
    required this.email,
    required this.proximityAlerts,
    required this.shareDay,
  });

  /// Throws [FormatException] when a required field is missing or has the
  /// wrong type. Optional text fields default to empty, settings to on.
  factory Me.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final email = json['email'];
    if (id is! int || email is! String || email.isEmpty) {
      throw const FormatException('Me needs an integer id and an email');
    }
    return Me(
      id: id,
      name: _stringOr(json['name']),
      avatar: _stringOr(json['avatar']),
      email: email,
      proximityAlerts: _boolOr(json['proximity_alerts']),
      shareDay: _boolOr(json['share_day']),
    );
  }

  /// The most characters the server accepts in [name].
  static const maxNameLength = 30;

  final int id;
  final String name;

  /// The avatar's URL, or empty when the user has none.
  final String avatar;
  final String email;
  final bool proximityAlerts;
  final bool shareDay;

  Me copyWith({bool? proximityAlerts, bool? shareDay}) => Me(
        id: id,
        name: name,
        avatar: avatar,
        email: email,
        proximityAlerts: proximityAlerts ?? this.proximityAlerts,
        shareDay: shareDay ?? this.shareDay,
      );

  static String _stringOr(Object? value) => value is String ? value : '';
  static bool _boolOr(Object? value) => value is bool ? value : true;
}
