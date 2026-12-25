/// A legal page bundled with the app: the terms of use or the privacy
/// policy. Kept in the app rather than on a website, so it reads offline
/// and needs no hosting.
class LegalDocument {
  const LegalDocument({
    required this.title,
    required this.linkLabel,
    required this.updatedOn,
    required this.sections,
  });

  final String title;

  /// The words of the link that opens it, inside the sentence under the
  /// sign-in button: "conditions d'utilisation".
  final String linkLabel;

  /// When the text last changed, as shown: "24 décembre 2026".
  final String updatedOn;

  final List<LegalSection> sections;
}

class LegalSection {
  const LegalSection(this.heading, this.body);

  final String heading;
  final String body;
}
