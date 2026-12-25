import 'package:material_ui/material_ui.dart';

import '../models/legal_document.dart';

/// Pushes the page that reads [document].
Future<void> openLegalDocument(BuildContext context, LegalDocument document) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => LegalScreen(document: document)),
  );
}

/// A legal text, section by section.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: Text(document.title)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(
              'Mise à jour le ${document.updatedOn}',
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
            for (final section in document.sections) ...[
              const SizedBox(height: 24),
              Semantics(
                header: true,
                child: Text(section.heading, style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 8),
              Text(section.body, style: theme.textTheme.bodyLarge?.copyWith(height: 1.45)),
            ],
          ],
        ),
      ),
    );
  }
}
