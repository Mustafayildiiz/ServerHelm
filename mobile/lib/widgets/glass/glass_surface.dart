import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Floating glass layer (MASTER §6): blur, translucent fill, 1 dp edge, inner
/// highlight and one soft outer shadow. Turns opaque and drops the blur when
/// [AppEffects.reducedOf] says so.
///
/// The edge takes part in layout: [child] is inset by 1 dp on every side, which
/// is how the measurements in BILESENLER add up.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    this.kind = GlassKind.bar,
    this.borderRadius = AppRadii.full,
    required this.child,
  });

  final GlassKind kind;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = GlassStyle.of(kind, colors);
    final reduced = AppEffects.reducedOf(context);

    Widget layer = Material(
      color: reduced ? style.opaqueFill : style.fill,
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.border),
        child: child,
      ),
    );
    if (!reduced) {
      layer = BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: style.blurSigma,
          sigmaY: style.blurSigma,
        ),
        child: layer,
      );
    }

    return CustomPaint(
      painter: _GlassShadowPainter(style: style, borderRadius: borderRadius),
      foregroundPainter: GlassEdgePainter(
        borderRadius: borderRadius,
        edge: reduced ? colors.separator : colors.glassEdge,
        highlight: reduced ? null : colors.glassHighlight,
        hairline: reduced ? null : colors.glassHairline,
      ),
      child: ClipRRect(borderRadius: borderRadius, child: layer),
    );
  }
}

/// Paints the outer shadow only outside the shape. A plain [BoxShadow] would
/// also show through the translucent fill and turn the glass grey.
class _GlassShadowPainter extends CustomPainter {
  const _GlassShadowPainter({required this.style, required this.borderRadius});

  final GlassStyle style;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = borderRadius.toRRect(Offset.zero & size);
    final shadow = shape.shift(style.shadowOffset);
    final reach = style.shadowBlur * 2;
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(shadow.outerRect.inflate(reach))
          ..addRRect(shape),
      )
      ..drawRRect(
        shadow,
        Paint()
          ..color = style.shadowColor
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, style.shadowSigma),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlassShadowPainter oldDelegate) =>
      style.shadowColor != oldDelegate.style.shadowColor ||
      borderRadius != oldDelegate.borderRadius;
}

/// Paints the 1 dp edge, the highlight below the top edge and, in light mode,
/// the hairline around the shape.
class GlassEdgePainter extends CustomPainter {
  const GlassEdgePainter({
    required this.borderRadius,
    required this.edge,
    this.highlight,
    this.hairline,
  });

  final BorderRadius borderRadius;
  final Color edge;
  final Color? highlight;
  final Color? hairline;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = borderRadius.toRRect(Offset.zero & size);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSizes.border;

    if (hairline case final hairline?) {
      canvas.drawRRect(
        shape.inflate(AppSizes.border / 2),
        stroke..color = hairline,
      );
    }

    canvas.drawRRect(shape.deflate(AppSizes.border / 2), stroke..color = edge);

    if (highlight case final highlight?) {
      // Inner shadow: everything outside the shifted shape, clipped to it.
      canvas
        ..save()
        ..clipRRect(shape)
        ..drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(shape.outerRect.inflate(AppSpacing.s4))
            ..addRRect(shape.shift(GlassStyle.highlightOffset)),
          Paint()
            ..color = highlight
            ..maskFilter = const MaskFilter.blur(
              BlurStyle.normal,
              GlassStyle.highlightSigma,
            ),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(GlassEdgePainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      edge != oldDelegate.edge ||
      highlight != oldDelegate.highlight ||
      hairline != oldDelegate.hairline;
}
