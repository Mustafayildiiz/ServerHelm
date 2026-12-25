import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'leading_circle.dart';
import 'tappable.dart';
import 'title_with_badge.dart';

/// `Row/Member`, for use inside a `ListGroup`. Without [role] it is the profile
/// row of the settings screen.
class MemberRow extends StatelessWidget {
  const MemberRow({
    super.key,
    required this.name,
    required this.email,
    this.role,
    this.isOwner = false,
    this.isSelected = false,
    this.onTap,
  });

  final String name;
  final String email;

  /// Role label, for example "Operatör".
  final String? role;

  /// Adds the shield icon to the role.
  final bool isOwner;

  /// Spoken only: the screen shows below or next to the list who is selected.
  final bool isSelected;

  /// `null` when the member cannot be edited.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: AppText.bodyStrong),
        Text(
          email,
          style: AppText.footnote.copyWith(color: colors.textSecondary),
        ),
      ],
    );
    final avatar = LeadingCircle.avatar(name);
    return TappableSurface(
      onTap: onTap,
      selected: isSelected ? true : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.memberRow),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s12,
          ),
          child: switch (role) {
            null => Row(
              spacing: AppSpacing.s12,
              children: [
                avatar,
                Expanded(child: title),
              ],
            ),
            final role => TitleWithBadge(
              leading: avatar,
              title: title,
              badge: RolePill(role: role, isOwner: isOwner),
              badgeLabel: role,
            ),
          },
        ),
      ),
    );
  }
}

/// Neutral pill with a role name.
class RolePill extends StatelessWidget {
  const RolePill({super.key, required this.role, this.isOwner = false});

  final String role;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.badge),
      padding: EdgeInsets.fromLTRB(
        isOwner ? AppSpacing.s8 : AppSpacing.s12,
        AppSpacing.s4,
        AppSpacing.s12,
        AppSpacing.s4,
      ),
      decoration: BoxDecoration(
        color: colors.raised,
        borderRadius: AppRadii.full,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.s4,
        children: [
          if (isOwner)
            Icon(
              AppIcons.shieldCheck,
              size: AppSizes.iconSmall,
              color: colors.accent,
            ),
          Flexible(child: Text(role, style: AppText.footnoteStrong)),
        ],
      ),
    );
  }
}
