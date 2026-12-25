import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../tappable.dart';
import 'glass_route.dart';
import 'glass_surface.dart';

/// One line of a context menu; [value] is what [showGlassContextMenu] returns.
@immutable
class GlassMenuItem<T> {
  const GlassMenuItem({
    required this.value,
    required this.icon,
    required this.label,
    this.danger = false,
  });

  final T value;
  final IconData icon;
  final String label;
  final bool danger;
}

/// Opens a menu next to the widget of [anchor]: below it when there is room,
/// above it otherwise (the floating button). Returns `null` when dismissed.
Future<T?> showGlassContextMenu<T>(
  BuildContext anchor, {
  required List<GlassMenuItem<T>> items,
}) {
  final box = anchor.findRenderObject()! as RenderBox;
  final overlay = Navigator.of(
    anchor,
    rootNavigator: true,
  ).overlay!.context.findRenderObject()!;
  final target = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  final below = target.center.dy < (overlay as RenderBox).size.height / 2;
  return showGlassLayer<T>(
    anchor,
    scrim: false,
    origin: below ? Alignment.topRight : Alignment.bottomRight,
    builder: (context) => SafeArea(
      child: CustomSingleChildLayout(
        delegate: _MenuLayout(
          target: target.shift(-_safeOrigin(context)),
          below: below,
        ),
        child: GlassContextMenu<T>(
          items: items,
          onSelected: (value) => Navigator.of(context).pop(value),
        ),
      ),
    ),
  );
}

Offset _safeOrigin(BuildContext context) {
  final padding = MediaQuery.paddingOf(context);
  return Offset(padding.left, padding.top);
}

class _MenuLayout extends SingleChildLayoutDelegate {
  const _MenuLayout({required this.target, required this.below});

  final Rect target;
  final bool below;

  static const double _gap = AppSpacing.s8;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final room = below ? constraints.maxHeight - target.bottom : target.top;
    return BoxConstraints(
      maxWidth: math.max(0, constraints.maxWidth - 2 * _gap),
      maxHeight: math.max(0, room - 2 * _gap),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final right = math.max(0.0, size.width - childSize.width - _gap);
    return Offset(
      (target.right - childSize.width).clamp(math.min(_gap, right), right),
      below ? target.bottom + _gap : target.top - _gap - childSize.height,
    );
  }

  @override
  bool shouldRelayout(_MenuLayout oldDelegate) =>
      target != oldDelegate.target || below != oldDelegate.below;
}

/// `Glass/ContextMenu`: 240 dp wide, wider when a label needs it. Use
/// [showGlassContextMenu] to open it.
class GlassContextMenu<T> extends StatelessWidget {
  const GlassContextMenu({
    super.key,
    required this.items,
    required this.onSelected,
  });

  final List<GlassMenuItem<T>> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: AppSizes.menuWidth),
      child: IntrinsicWidth(
        child: FloatingSurface(
          borderRadius: AppRadii.r14,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.s8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in items)
                  ClipRRect(
                    borderRadius: AppRadii.r12,
                    child: TappableSurface(
                      onTap: () => onSelected(item.value),
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: AppSizes.menuItem,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.s12,
                        ),
                        child: Row(
                          spacing: AppSpacing.s12,
                          children: [
                            Icon(
                              item.icon,
                              color: item.danger ? colors.error : null,
                            ),
                            Expanded(
                              child: Text(
                                item.label,
                                style: AppText.body.copyWith(
                                  color: item.danger ? colors.error : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
