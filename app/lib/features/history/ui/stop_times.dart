import '../models/day_history.dart';

/// When the friend was at [stop], in local time: "08:10 – 12:30 · 4 h 20",
/// or "Depuis 14:20 · 35 min" while they are still there. A time from
/// yesterday reads "hier 22:10".
String stopPeriod(DayStop stop, DateTime now) {
  final arrived = _clock(stop.arrivedAt, now);
  final leftAt = stop.leftAt;
  if (leftAt == null) return 'Depuis $arrived · ${stayLength(now.difference(stop.arrivedAt))}';
  return '$arrived – ${_clock(leftAt, now)} · ${stayLength(leftAt.difference(stop.arrivedAt))}';
}

/// "moins d'1 min", "35 min", "2 h", "2 h 05".
String stayLength(Duration length) {
  if (length < const Duration(minutes: 1)) return 'moins d\'1 min';
  final hours = length.inHours;
  final minutes = length.inMinutes % 60;
  if (hours == 0) return '$minutes min';
  return minutes == 0 ? '$hours h' : '$hours h ${_two(minutes)}';
}

/// "La journée d'Awa", "La journée de Mariama".
String dayTitle(String firstName) {
  if (firstName.isEmpty) return 'Sa journée';
  final elides = RegExp('^[aeiouyàâäéèêëîïôöùûü]', caseSensitive: false).hasMatch(firstName);
  return elides ? 'La journée d\'$firstName' : 'La journée de $firstName';
}

String _clock(DateTime at, DateTime now) {
  final local = at.toLocal();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final time = '${_two(local.hour)}:${_two(local.minute)}';
  return day.isBefore(today) ? 'hier $time' : time;
}

String _two(int n) => n.toString().padLeft(2, '0');
