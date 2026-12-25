import 'dart:math' as math;
import 'dart:ui' as ui show lerpDouble;

import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import 'glass_surface.dart';
import 'layer_scope.dart';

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

/// `Glass/TabBar`: the floating menu at the bottom in portrait.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSizes.tabBar,
    child: _GlassMenu(
      axis: Axis.horizontal,
      selectedIndex: selectedIndex,
      onSelected: onSelected,
    ),
  );
}

/// `Glass/NavRail`: the same menu on the left side in landscape.
class GlassNavRail extends StatelessWidget {
  const GlassNavRail({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: AppSizes.railWidth,
    height: AppSizes.railHeight,
    child: _GlassMenu(
      axis: Axis.vertical,
      selectedIndex: selectedIndex,
      onSelected: onSelected,
    ),
  );
}

/// The glass pill and three layers on it:
///
/// 1. the pill itself, which changes between glass and opaque but never moves,
/// 2. lens, icons and names, moved by one controller and drawn into their own layer,
/// 3. the touch areas, which are at the new place at once. A quick second tap
///    therefore never misses a tab that is still moving.
class _GlassMenu extends StatelessWidget {
  const _GlassMenu({
    required this.axis,
    required this.selectedIndex,
    required this.onSelected,
  });

  final Axis axis;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          GlassPill(
            glass:
                AppEffects.glassOf(context) && !LayerScope.coveredOf(context),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSizes.menuInset),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final geometry = _MenuGeometry(
                  axis,
                  axis == Axis.horizontal
                      ? constraints.maxWidth
                      : constraints.maxHeight,
                );
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      child: ExcludeSemantics(
                        child: RepaintBoundary(
                          child: _MenuTabs(
                            geometry: geometry,
                            selectedIndex: selectedIndex,
                          ),
                        ),
                      ),
                    ),
                    _TouchAreas(
                      geometry: geometry,
                      selectedIndex: selectedIndex,
                      onSelected: onSelected,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

const int _count = 4;

/// Turns the state of the animation into places along the menu.
@immutable
class _MenuGeometry {
  const _MenuGeometry(this.axis, this.length);

  final Axis axis;

  /// Inner length of the menu.
  final double length;

  double get _selected =>
      axis == Axis.horizontal ? AppSizes.tabSelected : AppSizes.railSelected;

  double get _other => (length - _selected) / (_count - 1);

  /// Length of a tab that is [open] between 0 and 1.
  double extent(double open) => _other + (_selected - _other) * open;

  /// Start of tab [index] when tab [selected] is open and nothing moves.
  double start(int index, int selected) =>
      index * _other + (index > selected ? _selected - _other : 0);

  /// Start and end of the lens at rest, as parts of the length, so that they stay
  /// valid when the phone is turned.
  (double, double) lens(int selected) {
    final start = selected * _other / length;
    return (start, start + _selected / length);
  }

  /// A tab or the lens from [start], [extent] long.
  Widget place(double start, double extent, Widget child) =>
      axis == Axis.horizontal
      ? Positioned(left: start, width: extent, top: 0, bottom: 0, child: child)
      : Positioned(top: start, height: extent, left: 0, right: 0, child: child);

  @override
  bool operator ==(Object other) =>
      other is _MenuGeometry && other.axis == axis && other.length == length;

  @override
  int get hashCode => Object.hash(axis, length);
}

/// Everything that moves, at one moment.
@immutable
class _MenuFrame {
  const _MenuFrame({
    required this.lens,
    required this.open,
    required this.name,
  });

  /// The menu at rest.
  _MenuFrame.rest(_MenuGeometry geometry, int selected)
    : lens = geometry.lens(selected),
      open = _only(selected),
      name = _only(selected);

  /// Between [from] and [to], [time] after the start.
  factory _MenuFrame.between(_MenuFrame from, _MenuFrame to, Duration time) {
    double progress(Duration duration, [Curve curve = AppMotion.emphasized]) =>
        curve.transform(
          (time.inMicroseconds / duration.inMicroseconds).clamp(0, 1),
        );

    // The edge that goes ahead is quick, the other one follows: the lens stretches like
    // a drop and pulls itself together again.
    final lead = progress(AppMotion.lensLead);
    final trail = progress(AppMotion.lensTrail);
    final (fromStart, fromEnd) = from.lens;
    final (toStart, toEnd) = to.lens;
    final forward = toStart + toEnd > fromStart + fromEnd;

    final open = progress(AppMotion.tabResize);
    final name = progress(AppMotion.tabName, Curves.easeOut);
    return _MenuFrame(
      lens: (
        ui.lerpDouble(fromStart, toStart, forward ? trail : lead)!,
        ui.lerpDouble(fromEnd, toEnd, forward ? lead : trail)!,
      ),
      open: [
        for (var i = 0; i < _count; i++)
          ui.lerpDouble(from.open[i], to.open[i], open)!,
      ],
      name: [
        for (var i = 0; i < _count; i++)
          ui.lerpDouble(from.name[i], to.name[i], name)!,
      ],
    );
  }

  /// Start and end, see [_MenuGeometry.lens].
  final (double, double) lens;

  /// How far each tab is open. They always add up to 1, so the tabs fill the menu.
  final List<double> open;

  /// How visible each name is, and how much of the selected colour its icon has.
  final List<double> name;

  static List<double> _only(int selected) => [
    for (var i = 0; i < _count; i++) i == selected ? 1 : 0,
  ];
}

class _MenuTabs extends StatefulWidget {
  const _MenuTabs({required this.geometry, required this.selectedIndex});

  final _MenuGeometry geometry;
  final int selectedIndex;

  @override
  State<_MenuTabs> createState() => _MenuTabsState();
}

class _MenuTabsState extends State<_MenuTabs>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.lensTrail,
    value: 1,
  );

  /// Where the current movement started. A new selection in the middle of a movement
  /// starts from what is on the screen, not from a tab.
  late _MenuFrame _from = _target;

  _MenuFrame get _target =>
      _MenuFrame.rest(widget.geometry, widget.selectedIndex);

  _MenuFrame _frame(_MenuFrame target) => _controller.isCompleted
      ? target
      : _MenuFrame.between(
          _from,
          target,
          AppMotion.lensTrail * _controller.value,
        );

  @override
  void didUpdateWidget(_MenuTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    if (!AppMotion.enabledOf(context)) {
      _controller.value = 1;
      return;
    }
    _from = _frame(
      _MenuFrame.rest(oldWidget.geometry, oldWidget.selectedIndex),
    );
    _controller.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.enabledOf(context)) _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final geometry = widget.geometry;
    final colors = context.colors;
    final opaque =
        !AppEffects.glassOf(context) || LayerScope.coveredOf(context);
    final lens = DecoratedBox(
      decoration: BoxDecoration(
        color: opaque ? colors.opaqueActive : colors.glassActive,
        borderRadius: AppRadii.full,
        border: opaque ? null : Border.all(color: colors.glassActiveEdge),
      ),
    );
    final target = _target;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final frame = _frame(target);
        final (lensStart, lensEnd) = frame.lens;
        var start = 0.0;
        return Stack(
          children: [
            geometry.place(
              lensStart * geometry.length,
              (lensEnd - lensStart) * geometry.length,
              lens,
            ),
            for (final destination in AppDestination.values)
              () {
                final open = frame.open[destination.index];
                final extent = geometry.extent(open);
                final tab = geometry.place(
                  start,
                  extent,
                  _Tab(
                    destination: destination,
                    axis: geometry.axis,
                    open: open,
                    visibility: frame.name[destination.index],
                  ),
                );
                start += extent;
                return tab;
              }(),
          ],
        );
      },
    );
  }
}

/// Icon and name of one destination. Colours fade instead of layers, because fading a
/// layer needs an extra drawing pass.
class _Tab extends StatelessWidget {
  const _Tab({
    required this.destination,
    required this.axis,
    required this.open,
    required this.visibility,
  });

  final AppDestination destination;
  final Axis axis;
  final double open;
  final double visibility;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final horizontal = axis == Axis.horizontal;
    final gap = horizontal ? AppSpacing.s8 : AppSpacing.s4;
    // The curve ends slowly. The name is complete a little before the tab, so that its
    // last letter is not cut for long.
    final shown = math.min(1.0, open * 1.2);
    // Space for the longest name at the largest text scale. A longer one shrinks.
    final nameWidth = horizontal
        ? AppSizes.tabSelected - AppSizes.icon - gap - 2 * AppSpacing.s8
        : AppSizes.railWidth - 2 * AppSizes.menuInset - AppSpacing.s4;

    return Center(
      child: Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              if (visibility < 1)
                Icon(
                  destination.icon,
                  color: colors.textSecondary.withValues(alpha: 1 - visibility),
                ),
              if (visibility > 0)
                Icon(
                  destination.selectedIcon,
                  color: colors.accentBar.withValues(alpha: visibility),
                ),
            ],
          ),
          if (open > 0)
            ClipRect(
              child: Align(
                alignment: horizontal
                    ? AlignmentDirectional.centerStart
                    : Alignment.topCenter,
                widthFactor: horizontal ? shown : null,
                heightFactor: horizontal ? null : shown,
                child: Padding(
                  padding: horizontal
                      ? EdgeInsets.only(left: gap)
                      : EdgeInsets.only(top: gap),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: nameWidth),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        destination.label,
                        maxLines: 1,
                        softWrap: false,
                        style: (horizontal ? AppText.tab : AppText.caption)
                            .copyWith(
                              color: colors.accentBar.withValues(
                                alpha: visibility,
                              ),
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What a finger and a screen reader meet. Laid out for the selected tab at rest.
class _TouchAreas extends StatelessWidget {
  const _TouchAreas({
    required this.geometry,
    required this.selectedIndex,
    required this.onSelected,
  });

  final _MenuGeometry geometry;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          for (final destination in AppDestination.values)
            geometry.place(
              geometry.start(destination.index, selectedIndex),
              geometry.extent(destination.index == selectedIndex ? 1 : 0),
              Semantics(
                container: true,
                button: true,
                inMutuallyExclusiveGroup: true,
                selected: destination.index == selectedIndex,
                label: Strings.tab(
                  destination.label,
                  destination.index + 1,
                  _count,
                ),
                child: InkWell(
                  key: ValueKey(destination),
                  onTap: () => onSelected(destination.index),
                  customBorder: const StadiumBorder(),
                  highlightColor: Colors.transparent,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
