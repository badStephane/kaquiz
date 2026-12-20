import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/core/widgets/user_avatar.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('takes the first letters of the first two words', () {
    expect(initialsFor('Stéphane B.'), 'SB');
    expect(initialsFor('  ana   de la cruz '), 'AD');
    expect(initialsFor('Ana'), 'A');
  });

  test('falls back on the email, then on a question mark', () {
    expect(initialsFor('  ', email: 'zoe@example.com'), 'Z');
    expect(initialsFor(''), '?');
  });

  testWidgets('shows the initials when there is no avatar', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: UserAvatar(name: 'Stéphane B.', avatarUrl: '')));

    expect(find.text('SB'), findsOneWidget);
  });

  testWidgets('falls back on the initials when the picture cannot load', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: UserAvatar(name: 'Ana Diaz', avatarUrl: 'https://example.com/missing.png'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('AD'), findsOneWidget);
  });
}
