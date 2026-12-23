import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'leading_circle.dart';
import 'status_badge.dart';

/// `Row/Audit`, for use inside a `ListGroup`: who did what, when, and how it
/// ended.
class AuditRow extends StatelessWidget {
  const AuditRow({
    super.key,
    required this.actorName,
    required this.sentence,
    required this.detail,
    required this.badge,
  });

  /// `null` for an action of the system, shown with the server icon.
  final String? actorName;
  final String sentence;

  /// Time, and the server where it is not obvious.
  final String detail;
  final StatusBadge badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s16,
        vertical: AppSpacing.s12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.s12,
        children: [
          switch (actorName) {
            null => const LeadingCircle.icon(AppIcons.hardDrives),
            final name => LeadingCircle.avatar(name),
          },
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s4,
              children: [
                Text(sentence, style: AppText.body),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.s8,
                  runSpacing: AppSpacing.s4,
                  children: [
                    Text(
                      detail,
                      style: AppText.footnote.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                    badge,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
