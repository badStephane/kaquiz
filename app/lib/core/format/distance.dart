/// A distance for a list: "< 10 m", "850 m", "1,2 km", "34 km".
String formatDistance(double meters) {
  if (meters < 10) return '< 10 m';
  if (meters < 1000) return '${(meters / 10).round() * 10} m';
  final km = meters / 1000;
  if (km < 10) return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  return '${km.round()} km';
}
