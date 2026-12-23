import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'glass_nav_item.dart';
import 'glass_surface.dart';

/// `Glass/NavRail`: floating side menu in landscape.
class GlassNavRail extends StatelessWidget {
  const GlassNavRail({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppSizes.railWidth,
      child: GlassSurface(
        borderRadius: AppRadii.r24,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.s4,
            children: [
              for (final destination in AppDestination.values)
                GlassNavItem(
                  destination: destination,
                  selected: destination.index == selectedIndex,
                  height: AppSizes.railItem,
                  borderRadius: AppRadii.r24,
                  onTap: () => onSelected(destination.index),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
