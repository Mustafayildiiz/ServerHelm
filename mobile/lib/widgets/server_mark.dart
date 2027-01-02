import 'package:flutter/material.dart';

import '../core/customization.dart';
import '../core/theme/theme.dart';
import 'leading_circle.dart';
import 'status_badge.dart';

/// `Server/Mark`: the icon that the user picked for a server, with its [status] at the
/// edge. Decorative, the text next to it carries the meaning.
class ServerMark extends StatelessWidget {
  const ServerMark(this.look, {super.key, this.status});

  final ServerLook look;
  final StatusBadge? status;

  static const _opacity = 0.16;
  static const double _overhang = 4;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = AppColors.of(Theme.brightnessOf(context), look.tint).accent;
    final circle = LeadingCircle.icon(
      look.icon.data,
      color: tint,
      background: tint.withValues(alpha: _opacity),
    );
    final status = this.status;
    if (status == null) return circle;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        circle,
        Positioned(
          right: -_overhang,
          bottom: -_overhang,
          child: Container(
            padding: const EdgeInsets.all(AppSizes.border),
            decoration: BoxDecoration(
              color: colors.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              status.icon ?? status.kind.icon,
              size: AppSizes.iconCaret,
              color: status.kind.color(colors),
              semanticLabel: status.label,
            ),
          ),
        ),
      ],
    );
  }
}
