import 'package:material_ui/material_ui.dart';

import 'user_avatar.dart';

/// An avatar, a name and a line below it.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.name, required this.avatarUrl, required this.detail, this.trailing});

  final String name;
  final String avatarUrl;
  final String detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        UserAvatar(name: name, avatarUrl: avatarUrl),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name.isEmpty ? 'Sans nom' : name, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis),
              Text(
                detail,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
