import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'status_badge.dart';

/// Square tile with one icon, used at the top of the identity screens.
class IconTile extends StatelessWidget {
  /// Brand tile of the sign-in screen: 64 dp, r16 (MASTER §5).
  const IconTile.brand({super.key})
    : icon = AppIcons.hardDrives,
      status = null,
      _brand = true;

  /// Tile of a message screen: 72 dp, r24. [status] colours it, without it the
  /// tile is neutral with an accent icon.
  const IconTile.message(this.icon, {super.key, this.status}) : _brand = false;

  final IconData icon;
  final StatusKind? status;
  final bool _brand;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = _brand ? AppSizes.brandTile : AppSizes.messageTile;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _brand
            ? colors.surface
            : status?.background(colors) ?? colors.raised,
        borderRadius: _brand ? AppRadii.r16 : AppRadii.r24,
      ),
      child: Icon(
        icon,
        size: AppSizes.iconLarge,
        color: status?.color(colors) ?? colors.accent,
      ),
    );
  }
}
