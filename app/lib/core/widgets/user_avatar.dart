import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Up to two initials from [name], or the first letter of [email] when the
/// name is blank.
String initialsFor(String name, {String email = ''}) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) {
    return email.isEmpty ? '?' : email.characters.first.toUpperCase();
  }
  return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
}

/// A user's picture: the avatar URL when there is one and it loads,
/// otherwise their initials. Screen readers read the name, not the image.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    required this.avatarUrl,
    this.email = '',
    this.size = 52,
  });

  static const _lightBackground = Color(0xFFFDE0D0);
  static const _darkBackground = Color(0xFF5C3B28);

  final String name;
  final String avatarUrl;
  final String email;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final initials = Center(
      child: Text(
        initialsFor(name, email: email),
        style: TextStyle(
          fontFamily: AppTheme.titleFont,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
          color: isDark ? Colors.white : AppColors.ink,
        ),
      ),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark ? _darkBackground : _lightBackground,
          ),
          child: ClipOval(
            child: avatarUrl.isEmpty
                ? initials
                : Image.network(
                    avatarUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => initials,
                    loadingBuilder: (_, child, progress) => progress == null ? child : initials,
                  ),
          ),
        ),
      ),
    );
  }
}
