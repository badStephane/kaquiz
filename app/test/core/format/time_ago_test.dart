import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/format/time_ago.dart';

void main() {
  final now = DateTime(2026, 12, 20, 12);
  String ago(Duration d) => shortTimeAgo(now.subtract(d), now);

  test('counts seconds, then minutes, hours and days', () {
    expect(ago(Duration.zero), '0 s');
    expect(ago(const Duration(seconds: 4)), '4 s');
    expect(ago(const Duration(seconds: 59)), '59 s');
    expect(ago(const Duration(minutes: 1)), '1 min');
    expect(ago(const Duration(minutes: 59, seconds: 59)), '59 min');
    expect(ago(const Duration(hours: 2, minutes: 30)), '2 h');
    expect(ago(const Duration(days: 3, hours: 5)), '3 j');
  });

  test('reads a moment slightly in the future as now', () {
    expect(shortTimeAgo(now.add(const Duration(seconds: 2)), now), '0 s');
  });
}
