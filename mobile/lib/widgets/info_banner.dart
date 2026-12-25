import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

enum BannerKind {
  info(AppIcons.info),
  warning(AppIcons.warning),
  error(AppIcons.xCircle);

  const BannerKind(this.icon);

  final IconData icon;
}

/// Info box (Banner): a message that stays on the screen.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.kind,
    required this.title,
    this.message,
    this.icon,
    this.action,
  });

  final BannerKind kind;
  final String title;
  final String? message;

  /// Replaces the default icon of [kind].
  final IconData? icon;

  /// Button below the text, for example "Ayarları aç".
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (color, background) = switch (kind) {
      BannerKind.info => (colors.accent, colors.accentSubtle),
      BannerKind.warning => (colors.warning, colors.warningBg),
      BannerKind.error => (colors.error, colors.errorBg),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.s16),
        decoration: BoxDecoration(
          color: background,
          borderRadius: AppRadii.r14,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.s12,
          children: [
            Icon(icon ?? kind.icon, color: color),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.s4,
                children: [
                  Text(title, style: AppText.bodyStrong),
                  if (message case final message?)
                    Text(
                      message,
                      style: AppText.callout.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  if (action case final action?)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.s8),
                      child: action,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
