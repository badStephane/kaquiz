/// The longest address SMTP allows (RFC 5321), as the server checks.
const maxEmailLength = 254;

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$');

/// Whether [value], trimmed, looks like a full address (`nom@domaine.com`).
/// Catches typos before calling the server, which has the final word.
bool isValidEmail(String value) {
  final email = value.trim();
  return email.length <= maxEmailLength && _emailPattern.hasMatch(email);
}
