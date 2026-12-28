import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'alert_row.dart';
import 'leading_circle.dart';
import 'tappable.dart';
import 'title_with_badge.dart';

/// `Row/Member`, for use inside a `ListGroup`. Without [role] it is the profile
/// row of the settings screen.
class MemberRow extends StatelessWidget {
  const MemberRow({
    super.key,
    required this.name,
    required this.detail,
    this.role,
    this.isOwner = false,
    this.isSelf = false,
    this.opens = false,
    this.onTap,
  });

  final String name;

  /// Address or summary below the name.
  final String detail;

  /// Role label, for example "Operatör".
  final String? role;

  /// Adds the shield icon to the role.
  final bool isOwner;

  /// Adds "(sen)" to the name.
  final bool isSelf;

  /// Whether [onTap] opens a page, which the caret shows.
  final bool opens;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(isSelf ? Strings.self(name) : name, style: AppText.bodyStrong),
        MemberDetail(detail),
      ],
    );
    final avatar = LeadingCircle.avatar(name);
    return TappableSurface(
      onTap: onTap,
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
            final role => Row(
              spacing: AppSpacing.s12,
              children: [
                Expanded(
                  child: TitleWithBadge(
                    leading: avatar,
                    title: title,
                    badge: RolePill(role: role, isOwner: isOwner),
                    badgeLabel: role,
                  ),
                ),
                if (opens) const RowCaret(),
              ],
            ),
          },
        ),
      ),
    );
  }
}

/// One line, because an address has no good place to break. A screen reader says all of
/// it.
class MemberDetail extends StatelessWidget {
  const MemberDetail(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppText.footnote.copyWith(color: context.colors.textSecondary),
  );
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
