import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'glass_nav_item.dart';
import 'glass_surface.dart';

/// `Glass/TabBar`: floating bottom menu in portrait.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSizes.tabBar,
      child: GlassSurface(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s4),
          child: Row(
            children: [
              for (final destination in AppDestination.values)
                Expanded(
                  child: GlassNavItem(
                    destination: destination,
                    selected: destination.index == selectedIndex,
                    height: AppSizes.tabItem,
                    borderRadius: AppRadii.full,
                    onTap: () => onSelected(destination.index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
