import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// Meaning of a status colour. Always shown with an icon and a text.
enum StatusKind {
  success(AppIcons.checkCircle),
  warning(AppIcons.warning),
  error(AppIcons.xCircle),
  neutral(AppIcons.wifiSlash);

  const StatusKind(this.icon);

  final IconData icon;

  Color color(AppColors colors) => switch (this) {
    success => colors.success,
    warning => colors.warning,
    error => colors.error,
    neutral => colors.neutral,
  };

  Color background(AppColors colors) => switch (this) {
    success => colors.successBg,
    warning => colors.warningBg,
    error => colors.errorBg,
    neutral => colors.neutralBg,
  };
}

/// `Badge/Status`. [icon] replaces the default icon of [kind], for example
/// `stop` for a stopped service.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.kind,
    required this.label,
    this.icon,
  });

  final StatusKind kind;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = kind.color(colors);
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.badge),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s8,
        AppSpacing.s4,
        AppSpacing.s12,
        AppSpacing.s4,
      ),
      decoration: BoxDecoration(
        color: kind.background(colors),
        borderRadius: AppRadii.full,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.s4,
        children: [
          Icon(icon ?? kind.icon, size: AppSizes.iconSmall, color: color),
          Flexible(
            child: Text(
              label,
              style: AppText.footnoteStrong.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The icon of a [status] without its text, in its own colour. Where a card has no room
/// for a badge; a screen reader says the label.
class StatusIcon extends StatelessWidget {
  const StatusIcon(this.status, {super.key});

  final StatusBadge status;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: AppSizes.statusIcon,
    height: AppSizes.leading,
    child: Icon(
      status.icon ?? status.kind.icon,
      color: status.kind.color(context.colors),
      semanticLabel: status.label,
    ),
  );
}
