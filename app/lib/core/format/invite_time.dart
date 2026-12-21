/// When something happened, for a list: "à l'instant", "il y a 10 min",
/// "aujourd'hui à 18:42", "hier à 18:42", "le 12/12 à 18:42", in local time.
String whenSent(DateTime at, DateTime now) {
  final local = at.toLocal();
  final elapsed = now.difference(local);
  if (elapsed < const Duration(minutes: 1)) return 'à l\'instant';
  if (elapsed < const Duration(hours: 1)) return 'il y a ${elapsed.inMinutes} min';

  final time = '${_two(local.hour)}:${_two(local.minute)}';
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(local.year, local.month, local.day)).inDays;
  return switch (days) {
    0 => 'aujourd\'hui à $time',
    1 => 'hier à $time',
    _ => 'le ${_two(local.day)}/${_two(local.month)} à $time',
  };
}

String _two(int n) => n.toString().padLeft(2, '0');
