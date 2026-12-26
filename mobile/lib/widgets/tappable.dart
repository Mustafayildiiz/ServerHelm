import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// Shared tap behaviour of the custom controls: at least 48 dp of touch area,
/// a spoken label, keyboard focus and a slightly smaller look while pressed, whatever
/// the visible size is.
class Tappable extends StatefulWidget {
  const Tappable({
    super.key,
    required this.onTap,
    this.semanticLabel,
    this.selected,
    this.inGroup = false,
    this.borderRadius = AppRadii.full,
    this.minHeight = AppSizes.touch,
    required this.child,
  });

  /// `null` disables the control.
  final VoidCallback? onTap;

  /// Replaces the texts inside [child] for screen readers.
  final String? semanticLabel;
  final bool? selected;

  /// True when only one control of the group can be selected.
  final bool inGroup;
  final BorderRadius borderRadius;
  final double minHeight;
  final Widget child;

  @override
  State<Tappable> createState() => _TappableState();
}

class _TappableState extends State<Tappable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: widget.onTap != null,
      selected: widget.selected,
      inMutuallyExclusiveGroup: widget.inGroup ? true : null,
      label: widget.semanticLabel,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
        highlightColor: Colors.transparent,
        customBorder: RoundedRectangleBorder(borderRadius: widget.borderRadius),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: AppSizes.touch,
            minHeight: widget.minHeight,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ExcludeSemantics(
              excluding: widget.semanticLabel != null,
              child: AnimatedScale(
                scale: _pressed ? AppMotion.pressedScale : 1,
                duration: AppMotion.of(
                  context,
                  _pressed ? AppMotion.press : AppMotion.release,
                ),
                curve: AppMotion.curve,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tap behaviour of cards and rows: the whole surface is highlighted while
/// pressed. The texts inside are read as one button.
class TappableSurface extends StatelessWidget {
  const TappableSurface({
    super.key,
    required this.onTap,
    this.selected,
    this.semanticLabel,
    required this.child,
  });

  /// `null` makes it a plain surface.
  final VoidCallback? onTap;
  final bool? selected;

  /// Read in addition to the texts inside. [child] leaves out what it says already.
  final String? semanticLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (onTap == null && semanticLabel == null) return child;
    return Semantics(
      container: true,
      button: onTap != null,
      selected: selected,
      label: semanticLabel,
      child: InkWell(onTap: onTap, child: child),
    );
  }
}
