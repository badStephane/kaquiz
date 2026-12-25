import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/legal_texts.dart';
import 'legal_screen.dart';

/// The sentence under the sign-in button: signing in accepts the terms and
/// the privacy policy, each a link to its page.
class LegalNotice extends StatefulWidget {
  const LegalNotice({super.key});

  @override
  State<LegalNotice> createState() => _LegalNoticeState();
}

class _LegalNoticeState extends State<LegalNotice> {
  late final _openTerms = TapGestureRecognizer()..onTap = () => openLegalDocument(context, termsOfUse);
  late final _openPrivacy = TapGestureRecognizer()..onTap = () => openLegalDocument(context, privacyPolicy);

  @override
  void dispose() {
    _openTerms.dispose();
    _openPrivacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5);
    final link = TextStyle(
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );
    return Text.rich(
      TextSpan(
        style: muted,
        children: [
          const TextSpan(text: 'En continuant, vous acceptez les '),
          TextSpan(text: termsOfUse.linkLabel, style: link, recognizer: _openTerms),
          const TextSpan(text: ' et la '),
          TextSpan(text: privacyPolicy.linkLabel, style: link, recognizer: _openPrivacy),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
