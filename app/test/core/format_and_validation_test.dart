import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/format/invite_time.dart';
import 'package:kaquiz/core/validation/email.dart';

void main() {
  group('isValidEmail', () {
    test('accepts full addresses, trimmed', () {
      for (final email in ['fatou.ndiaye@gmail.com', ' a+b@sub.example.sn ', 'A@B.CO']) {
        expect(isValidEmail(email), isTrue, reason: email);
      }
    });

    test('refuses partial or malformed addresses', () {
      for (final email in ['', 'fatou.ndiaye@', 'fatou', '@gmail.com', 'a@b', 'a b@c.com', 'a@@b.com', 'a@b..com']) {
        expect(isValidEmail(email), isFalse, reason: email);
      }
    });

    test('refuses addresses longer than SMTP allows', () {
      expect(isValidEmail('${'a' * 250}@b.co'), isFalse);
    });
  });

  group('whenSent', () {
    final now = DateTime(2026, 12, 21, 10, 0);

    test('words recent moments relative to now', () {
      expect(whenSent(now.subtract(const Duration(seconds: 20)), now), 'à l\'instant');
      expect(whenSent(now.add(const Duration(seconds: 5)), now), 'à l\'instant');
      expect(whenSent(now.subtract(const Duration(minutes: 10)), now), 'il y a 10 min');
    });

    test('gives the time for older moments', () {
      expect(whenSent(DateTime(2026, 12, 21, 7, 5), now), 'aujourd\'hui à 07:05');
      expect(whenSent(DateTime(2026, 12, 20, 18, 42), now), 'hier à 18:42');
      expect(whenSent(DateTime(2026, 12, 2, 9, 30), now), 'le 02/12 à 09:30');
    });

    test('reads UTC dates in local time', () {
      final utc = DateTime.utc(2026, 12, 20, 18, 42);
      expect(whenSent(utc, now), whenSent(utc.toLocal(), now));
    });
  });
}
