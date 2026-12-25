import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'list_group.dart';

/// One notification on screen 11: title, text and time, with a dot while it is unread.
class NotificationRow extends StatelessWidget {
  const NotificationRow({
    super.key,
    required this.title,
    required this.body,
    required this.time,
    required this.isUnread,
    this.onTap,
  });

  final String title;
  final String body;

  /// How long ago, for example "4 dk önce".
  final String time;
  final bool isUnread;

  /// `null` when there is nothing left to open or to mark.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final quiet = AppText.footnote.copyWith(color: colors.textSecondary);
    return SurfaceCard(
      onTap: onTap,
      child: Row(
        spacing: AppSpacing.s12,
        children: [
          // Keeps its place, so that all titles start at the same line.
          Semantics(
            label: isUnread ? Strings.unread : null,
            child: Container(
              width: AppSizes.unreadDot,
              height: AppSizes.unreadDot,
              decoration: BoxDecoration(
                color: isUnread ? colors.accent : null,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The time moves below a title that leaves no room for it.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.s12,
                  children: [
                    Text(title, style: AppText.bodyStrong),
                    Text(time, style: quiet),
                  ],
                ),
                Text(body, style: quiet),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
