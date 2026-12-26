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
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.child,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget child;

  /// Navigation around [context], or `null` on screens without it.
  static ShellNavigation? navigationOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppShellScope>()?.navigation;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// Pages that are shown without the bottom menu, see [WithoutTabBar]. Not disposed:
  /// a page that closes together with the shell reports back afterwards.
  final _withoutTabBar = ValueNotifier(0);

  /// A tap on the current destination closes its pages, which may hold changes.
  Future<void> _select(int index) async {
    if (index == widget.selectedIndex &&
        !await LeaveGuard.allowsClosing(index)) {
      return;
    }
    widget.onDestinationSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    // The keyboard changes the free space but not the orientation.
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final system = MediaQuery.viewPaddingOf(context);
    return _AppShellScope(
      navigation: landscape ? ShellNavigation.rail : ShellNavigation.bottom,
      withoutTabBar: _withoutTabBar,
      child: Material(
        color: context.colors.canvas,
        child: Stack(
          children: [
            Positioned.fill(child: widget.child),
            if (landscape)
              Positioned(
                left: system.left + AppSizes.railMargin,
                top: 0,
                bottom: 0,
                child: Center(
                  child: GlassNavRail(
                    selectedIndex: widget.selectedIndex,
                    onSelected: _select,
                  ),
                ),
              )
            else
              Positioned(
                left: system.left + AppSpacing.edge,
                right: system.right + AppSpacing.edge,
                bottom: system.bottom + AppSpacing.s16,
                child: ValueListenableBuilder(
                  valueListenable: _withoutTabBar,
                  builder: (_, pages, child) =>
                      _TabBarSlot(isOpen: pages == 0, child: child!),
                  child: GlassTabBar(
                    selectedIndex: widget.selectedIndex,
                    onSelected: _select,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AppShellScope extends InheritedWidget {
  const _AppShellScope({
    required this.navigation,
    required this.withoutTabBar,
    required super.child,
  });

  final ShellNavigation navigation;
  final ValueNotifier<int> withoutTabBar;

  @override
  bool updateShouldNotify(_AppShellScope oldWidget) =>
      navigation != oldWidget.navigation;
}

/// Slides the bottom menu out of the screen while [isOpen] is false.
class _TabBarSlot extends StatefulWidget {
  const _TabBarSlot({required this.isOpen, required this.child});

  final bool isOpen;
  final Widget child;

  @override
  State<_TabBarSlot> createState() => _TabBarSlotState();
}

class _TabBarSlotState extends State<_TabBarSlot> {
  /// Its own height, the gap below it and the system bar.
  static const _outside = Offset(0, 2.5);

  /// Out of sight. The menu is not drawn then, because its blur would still cost time.
  late bool _isGone = !widget.isOpen;

  @override
  void didUpdateWidget(_TabBarSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen) _isGone = false;
  }

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: _isGone,
    child: ExcludeSemantics(
      excluding: !widget.isOpen,
      child: IgnorePointer(
        ignoring: !widget.isOpen,
        child: AnimatedSlide(
          offset: widget.isOpen ? Offset.zero : _outside,
          duration: AppMotion.of(context, AppMotion.sheetExit),
          curve: AppMotion.curve,
          onEnd: () {
            if (!widget.isOpen) setState(() => _isGone = true);
          },
          child: widget.child,
        ),
      ),
    ),
  );
}

/// Keeps the bottom menu away while the page around it is the visible one. In landscape
/// the side menu stays.
class WithoutTabBar extends StatefulWidget {
  const WithoutTabBar({super.key, required this.child});

  final Widget child;

  @override
  State<WithoutTabBar> createState() => _WithoutTabBarState();
}

class _WithoutTabBarState extends State<WithoutTabBar> {
  ValueNotifier<int>? _pages;
  bool _isCounted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pages = context
        .dependOnInheritedWidgetOfExactType<_AppShellScope>()
        ?.withoutTabBar;
    // Off below another page and for destinations that are not selected.
    _count(
      (ModalRoute.isCurrentOf(context) ?? true) &&
          TickerMode.valuesOf(context).enabled,
    );
  }

  @override
  void dispose() {
    _count(false);
    super.dispose();
  }

  void _count(bool isCounted) {
    final pages = _pages;
    if (pages == null || isCounted == _isCounted) return;
    _isCounted = isCounted;
    // The menu is above this page and cannot change while the page is built.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => pages.value += isCounted ? 1 : -1)
      ..scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
