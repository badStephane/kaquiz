import 'package:flutter_test/flutter_test.dart';
import 'package:kaquiz/features/legal/data/legal_texts.dart';
import 'package:kaquiz/features/legal/models/legal_document.dart';
import 'package:kaquiz/features/legal/ui/legal_screen.dart';
import 'package:material_ui/material_ui.dart';

String fullText(LegalDocument document) =>
    document.sections.map((s) => '${s.heading}\n${s.body}').join('\n');

void main() {
  for (final document in [termsOfUse, privacyPolicy]) {
    testWidgets('shows "${document.title}" with its date and every section', (tester) async {
      await tester.pumpWidget(MaterialApp(home: LegalScreen(document: document)));

      expect(find.text(document.title), findsOneWidget);
      expect(find.text('Mise à jour le ${document.updatedOn}'), findsOneWidget);
      for (final section in document.sections) {
        await tester.scrollUntilVisible(find.text(section.heading), 200);
        expect(find.text(section.heading), findsOneWidget);
      }
    });
  }

  test('the privacy policy says what is sent, when, and for how long', () {
    final text = fullText(privacyPolicy);

    expect(text, contains('toutes les 5 secondes'));
    expect(text, contains('jamais votre position en arrière-plan'));
    expect(text, contains('dernière position'));
    expect(text, contains('24 h'));
    expect(text, contains('adresse e-mail exacte'));
    expect(text, contains('CARTO'));
    expect(text, contains('suppression du compte n\'est pas encore disponible'));
  });

  test('the terms forbid tracking someone without their consent', () {
    final text = fullText(termsOfUse);

    expect(text, contains('à son insu'));
    expect(text, contains('urgence'));
  });
}
