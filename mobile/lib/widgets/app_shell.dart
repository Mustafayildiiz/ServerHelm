import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'glass/glass_menu.dart';
import 'leave_guard.dart';

/// Where the main navigation floats.
enum ShellNavigation { bottom, rail }

/// Adaptive frame around the signed-in screens: bottom menu in portrait, side
/// rail in landscape. Both float above [child], which fills the screen.
///
/// Fits a router shell: pass the branch index and switch branches in
/// [onDestinationSelected] (order: `AppDestination`).
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.child,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget child;

  /// A tap on the current destination closes its pages, which may hold changes.
  Future<void> _select(int index) async {
    if (index == selectedIndex && !await LeaveGuard.allowsClosing(index)) {
      return;
    }
    onDestinationSelected(index);
  }

  /// Navigation around [context], or `null` on screens without it.
  static ShellNavigation? navigationOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppShellScope>()?.navigation;

  @override
  Widget build(BuildContext context) {
    // The keyboard changes the free space but not the orientation.
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final system = MediaQuery.viewPaddingOf(context);
    return _AppShellScope(
      navigation: landscape ? ShellNavigation.rail : ShellNavigation.bottom,
      child: Material(
        color: context.colors.canvas,
        child: Stack(
          children: [
            Positioned.fill(child: child),
            if (landscape)
              Positioned(
                left: system.left + AppSizes.railMargin,
                top: 0,
                bottom: 0,
                child: Center(
                  child: GlassNavRail(
                    selectedIndex: selectedIndex,
                    onSelected: _select,
                  ),
                ),
              )
            else
              Positioned(
                left: system.left + AppSpacing.edge,
                right: system.right + AppSpacing.edge,
                bottom: system.bottom + AppSpacing.s16,
                child: GlassTabBar(
                  selectedIndex: selectedIndex,
                  onSelected: _select,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AppShellScope extends InheritedWidget {
  const _AppShellScope({required this.navigation, required super.child});

  final ShellNavigation navigation;

  @override
  bool updateShouldNotify(_AppShellScope oldWidget) =>
      navigation != oldWidget.navigation;
}
