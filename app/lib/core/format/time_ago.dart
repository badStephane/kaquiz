/// How long ago [then] was, in a few characters: "4 s", "12 min", "3 h",
/// "2 j". A moment in the future (a clock slightly ahead) reads "0 s".
String shortTimeAgo(DateTime then, DateTime now) {
  final elapsed = now.difference(then);
  if (elapsed < const Duration(minutes: 1)) {
    return '${elapsed.isNegative ? 0 : elapsed.inSeconds} s';
  }
  if (elapsed < const Duration(hours: 1)) return '${elapsed.inMinutes} min';
  if (elapsed < const Duration(days: 1)) return '${elapsed.inHours} h';
  return '${elapsed.inDays} j';
}
