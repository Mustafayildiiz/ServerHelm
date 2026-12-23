import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../tappable.dart';

/// The four main sections, in menu order. The index is the router branch.
enum AppDestination {
  home(Strings.navHome, AppIcons.house, AppIcons.houseFill),
  servers(Strings.navServers, AppIcons.hardDrives, AppIcons.hardDrivesFill),
  alerts(Strings.navAlerts, AppIcons.bell, AppIcons.bellFill),
  settings(Strings.navSettings, AppIcons.gear, AppIcons.gearFill);

  const AppDestination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// One destination of the tab bar or the navigation rail.
class GlassNavItem extends StatelessWidget {
  const GlassNavItem({
    super.key,
    required this.destination,
    required this.selected,
    required this.height,
    required this.borderRadius,
    required this.onTap,
  });

  final AppDestination destination;
  final bool selected;
  final double height;
  final BorderRadius borderRadius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = selected ? colors.accent : colors.textSecondary;
    return Tappable(
      onTap: onTap,
      selected: selected,
      inGroup: true,
      borderRadius: borderRadius,
      child: Container(
        height: height,
        width: double.infinity,
        decoration: selected
            ? BoxDecoration(
                color: colors.glassActive,
                borderRadius: borderRadius,
                border: Border.all(color: colors.glassActiveEdge),
              )
            : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? destination.selectedIcon : destination.icon,
              color: color,
            ),
            // The rail is 62 dp wide inside: at 1.3 the longest label shrinks
            // a little instead of being cut.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                destination.label,
                maxLines: 1,
                style: AppText.caption.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
