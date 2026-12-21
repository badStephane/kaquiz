import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// The five tabs, in bar order. The map sits in the middle.
enum HomeTab {
  friends('Amis', Icons.group_outlined),
  requests('Demandes', Icons.mail_outline),
  map('Carte', Icons.location_on),
  add('Ajouter', Icons.person_add_alt),
  profile('Profil', Icons.person_outline);

  const HomeTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// The floating bar at the bottom: four icons around a raised map button.
class HomeNavBar extends StatelessWidget {
  const HomeNavBar({super.key, required this.current, required this.onSelect, this.requestCount = 0});

  /// The height it covers above the bottom safe area, so screens can keep
  /// their content clear of it.
  static const height = 72.0;
  static const _margin = 16.0;
  static const _mapButtonSize = 64.0;

  /// Space a screen under the bar should leave at the bottom.
  static double insetOf(BuildContext context) =>
      height + _margin + MediaQuery.paddingOf(context).bottom;

  final HomeTab current;
  final ValueChanged<HomeTab> onSelect;

  /// Requests waiting for an answer: an orange dot on Demandes when any.
  final int requestCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(_margin, 0, _margin, _margin),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurfaceHigh : AppColors.lightSurface,
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12), blurRadius: 24, offset: const Offset(0, 8)),
          ],
        ),
        child: Row(
          children: [
            for (final tab in HomeTab.values)
              Expanded(
                child: tab == HomeTab.map
                    ? _MapButton(isSelected: current == tab, onTap: () => onSelect(tab))
                    : _TabButton(
                        tab: tab,
                        isSelected: current == tab,
                        badge: tab == HomeTab.requests ? requestCount : 0,
                        onTap: () => onSelect(tab),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.isSelected, required this.badge, required this.onTap});

  static const _dotSize = 10.0;

  final HomeTab tab;
  final bool isSelected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final icon = Icon(tab.icon, size: 26, color: isSelected ? colors.primary : colors.onSurfaceVariant);
    return Semantics(
      button: true,
      selected: isSelected,
      label: tab.label,
      value: badge > 0 ? '$badge en attente' : null,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 28,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (badge > 0)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  icon,
                  const Positioned(
                    top: -2,
                    right: -4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                      child: SizedBox.square(dimension: _dotSize),
                    ),
                  ),
                ],
              )
            else
              icon,
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: isSelected ? 5 : 0,
              height: 5,
              decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.isSelected, required this.onTap});

  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: HomeTab.map.label,
      excludeSemantics: true,
      child: Center(
        child: Material(
          color: AppColors.blue,
          shape: const CircleBorder(),
          elevation: isSelected ? 6 : 2,
          shadowColor: AppColors.blue.withValues(alpha: 0.5),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const SizedBox.square(
              dimension: HomeNavBar._mapButtonSize,
              child: Icon(Icons.location_on, color: Colors.white, size: 30),
            ),
          ),
        ),
      ),
    );
  }
}
