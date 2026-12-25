import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Opaque floating surface (MASTER §6): top bar buttons, floating button, snackbar and
/// context menu with an edge, sheet and dialog with the fill of a card.
///
/// The edge takes part in layout: [child] is inset by 1 dp on every side, which is how
/// the measurements in BILESENLER add up.
class FloatingSurface extends StatelessWidget {
  const FloatingSurface({
    super.key,
    this.borderRadius = AppRadii.full,
    this.color,
    this.shadow,
    required this.child,
  });

  final BorderRadius borderRadius;

  /// The opaque counterpart of the glass when `null`.
  final Color? color;

  /// The shadow of the menu when `null`.
  final BoxShadow? shadow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [shadow ?? AppShadows.bar(colors)],
      ),
      child: Material(
        color: color ?? colors.opaqueBar,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(color: colors.opaqueEdge),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.border),
          child: child,
        ),
      ),
    );
  }
}

/// The pill of the menu without its content: blur, translucent fill, edge, highlight
/// and shadow, or the opaque counterpart. The only place in the app with a blur.
class GlassPill extends StatelessWidget {
  const GlassPill({super.key, required this.glass});

  final bool glass;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CustomPaint(
      painter: _PillShadowPainter(AppShadows.bar(colors)),
      foregroundPainter: glass
          ? _PillEdgePainter(
              edge: colors.glassEdge,
              highlight: colors.glassHighlight,
              lowlight: colors.glassLowlight,
              hairline: colors.glassHairline,
            )
          : _PillEdgePainter(edge: colors.opaqueEdge),
      child: ClipRRect(
        borderRadius: AppRadii.full,
        child: glass
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: AppGlass.blurSigma,
                  sigmaY: AppGlass.blurSigma,
                ),
                child: ColoredBox(
                  color: colors.glassBar,
                  child: const SizedBox.expand(),
                ),
              )
            : ColoredBox(
                color: colors.opaqueBar,
                child: const SizedBox.expand(),
              ),
      ),
    );
  }
}

RRect _pill(Size size) => RRect.fromRectAndRadius(
  Offset.zero & size,
  Radius.circular(size.shortestSide / 2),
);

/// Paints the shadow only outside the pill. A plain [BoxShadow] would also show through
/// the translucent fill and turn the glass grey.
class _PillShadowPainter extends CustomPainter {
  const _PillShadowPainter(this.shadow);

  final BoxShadow shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final pill = _pill(size);
    final shifted = pill.shift(shadow.offset);
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(shifted.outerRect.inflate(shadow.blurRadius * 2))
          ..addRRect(pill),
      )
      ..drawRRect(shifted, shadow.toPaint())
      ..restore();
  }

  @override
  bool shouldRepaint(_PillShadowPainter oldDelegate) =>
      shadow != oldDelegate.shadow;
}

/// Paints the 1 dp edge and, for glass, the light inside the top edge, the shade inside
/// the bottom edge and the hairline around the pill.
class _PillEdgePainter extends CustomPainter {
  const _PillEdgePainter({
    required this.edge,
    this.highlight,
    this.lowlight,
    this.hairline,
  });

  final Color edge;
  final Color? highlight;
  final Color? lowlight;
  final Color? hairline;

  @override
  void paint(Canvas canvas, Size size) {
    final pill = _pill(size);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSizes.border;

    if (hairline case final hairline?) {
      canvas.drawRRect(
        pill.inflate(AppSizes.border / 2),
        stroke..color = hairline,
      );
    }
    if (lowlight case final lowlight?) {
      _innerShadow(
        canvas,
        pill,
        lowlight,
        AppGlass.lowlightOffset,
        AppGlass.lowlightSigma,
      );
    }
    canvas.drawRRect(pill.deflate(AppSizes.border / 2), stroke..color = edge);
    if (highlight case final highlight?) {
      _innerShadow(
        canvas,
        pill,
        highlight,
        AppGlass.highlightOffset,
        AppGlass.highlightSigma,
      );
    }
  }

  /// Everything outside the shifted pill, clipped to the pill.
  void _innerShadow(
    Canvas canvas,
    RRect pill,
    Color color,
    Offset offset,
    double sigma,
  ) {
    canvas
      ..save()
      ..clipRRect(pill)
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(pill.outerRect.inflate(AppSpacing.s8))
          ..addRRect(pill.shift(offset)),
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PillEdgePainter oldDelegate) =>
      edge != oldDelegate.edge ||
      highlight != oldDelegate.highlight ||
      lowlight != oldDelegate.lowlight ||
      hairline != oldDelegate.hairline;
}
