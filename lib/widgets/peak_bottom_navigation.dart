import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/app_colors.dart';

class PeakBottomNavigation extends StatelessWidget {
  const PeakBottomNavigation({
    required this.currentIndex,
    required this.onSelected,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final iconSize = (constraints.maxWidth * (66 / 804)).clamp(26.0, 36.0);

        return Material(
          color: Colors.black,
          borderRadius: const BorderRadius.all(Radius.circular(25)),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              _NavigationButton(
                key: const ValueKey('statistics-navigation-button'),
                assetPath: 'design/assets/buttons/statistic.svg',
                selected: currentIndex == 0,
                iconSize: iconSize,
                onTap: () => onSelected(0),
              ),
              _NavigationButton(
                key: const ValueKey('home-navigation-button'),
                assetPath: 'design/assets/buttons/main.svg',
                selected: currentIndex == 1,
                iconSize: iconSize,
                onTap: () => onSelected(1),
              ),
              _NavigationButton(
                key: const ValueKey('profile-navigation-button'),
                assetPath: 'design/assets/buttons/prof.svg',
                selected: currentIndex == 2,
                iconSize: iconSize,
                onTap: () => onSelected(2),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavigationButton extends StatelessWidget {
  const _NavigationButton({
    required this.assetPath,
    required this.selected,
    required this.iconSize,
    required this.onTap,
    super.key,
  });

  final String assetPath;
  final bool selected;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected && !assetPath.endsWith('main.svg')
        ? AppColors.activeNavigationIcon
        : AppColors.navigationIcon;

    return Expanded(
      child: Semantics(
        label: assetPath.endsWith('main.svg')
            ? 'Главная'
            : assetPath.endsWith('prof.svg')
            ? 'Профиль'
            : 'Статистика',
        selected: selected,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: SvgPicture.asset(
              assetPath,
              width: iconSize,
              height: iconSize,
              fit: BoxFit.contain,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
          ),
        ),
      ),
    );
  }
}
