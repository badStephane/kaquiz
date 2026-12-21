/// Another user as the invite routes show them: swagger's `UserSummary`.
class InviteUser {
  const InviteUser({required this.id, required this.name, required this.avatar});

  /// Throws [FormatException] without an integer id.
  factory InviteUser.fromJson(Object? json) {
    if (json is! Map<String, dynamic> || json['id'] is! int) {
      throw const FormatException('a user needs an integer id');
    }
    return InviteUser(id: json['id'] as int, name: _stringOr(json['name']), avatar: _stringOr(json['avatar']));
  }

  final int id;
  final String name;

  /// The avatar's URL, or empty.
  final String avatar;
}

/// A request someone sent to the signed-in user.
class IncomingInvite {
  const IncomingInvite({required this.id, required this.sender, required this.createdAt});

  factory IncomingInvite.fromJson(Object? json) {
    final map = _object(json);
    return IncomingInvite(id: _id(map), sender: InviteUser.fromJson(map['sender']), createdAt: _date(map));
  }

  final int id;
  final InviteUser sender;
  final DateTime createdAt;
}

/// A request the signed-in user sent, not answered yet.
class OutgoingInvite {
  const OutgoingInvite({required this.id, required this.recipient, required this.createdAt});

  factory OutgoingInvite.fromJson(Object? json) {
    final map = _object(json);
    return OutgoingInvite(id: _id(map), recipient: InviteUser.fromJson(map['recipient']), createdAt: _date(map));
  }

  final int id;
  final InviteUser recipient;
  final DateTime createdAt;
}

/// The body of `GET /invites/{user_id}`: pending requests only.
class Invites {
  const Invites({this.incoming = const [], this.outgoing = const []});

  factory Invites.fromJson(Map<String, dynamic> json) => Invites(
        incoming: List.unmodifiable(_list(json['incoming']).map(IncomingInvite.fromJson)),
        outgoing: List.unmodifiable(_list(json['outgoing']).map(OutgoingInvite.fromJson)),
      );

  final List<IncomingInvite> incoming;
  final List<OutgoingInvite> outgoing;
}

/// How a user found by email relates to the signed-in user.
enum Relation {
  none,
  friend,
  inviteSent,
  inviteReceived;

  static Relation fromJson(Object? value) => switch (value) {
        'none' => none,
        'friend' => friend,
        'invite_sent' => inviteSent,
        'invite_received' => inviteReceived,
        _ => throw FormatException('unknown relation $value'),
      };
}

/// The body of `GET /users?email=`.
class FoundUser {
  const FoundUser({
    required this.id,
    required this.name,
    required this.avatar,
    required this.email,
    required this.relation,
  });

  factory FoundUser.fromJson(Map<String, dynamic> json) {
    final email = json['email'];
    if (email is! String || email.isEmpty) throw const FormatException('a found user needs an email');
    return FoundUser(
      id: _id(json),
      name: _stringOr(json['name']),
      avatar: _stringOr(json['avatar']),
      email: email,
      relation: Relation.fromJson(json['relation']),
    );
  }

  final int id;
  final String name;
  final String avatar;
  final String email;
  final Relation relation;

  FoundUser withRelation(Relation relation) =>
      FoundUser(id: id, name: name, avatar: avatar, email: email, relation: relation);
}

String _stringOr(Object? value) => value is String ? value : '';

Map<String, dynamic> _object(Object? json) =>
    json is Map<String, dynamic> ? json : throw const FormatException('expected an object');

List<Object?> _list(Object? json) =>
    json is List ? json : throw const FormatException('expected a list');

int _id(Map<String, dynamic> json) =>
    json['id'] is int ? json['id'] as int : throw const FormatException('expected an integer id');

DateTime _date(Map<String, dynamic> json) {
  final value = json['created_at'];
  final date = value is String ? DateTime.tryParse(value) : null;
  return date ?? (throw const FormatException('expected a created_at date'));
}
