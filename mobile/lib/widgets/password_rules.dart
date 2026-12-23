import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';

/// Rules below a new password and its repetition, with their current state (docs/17,
/// 20).
class PasswordRules extends StatelessWidget {
  const PasswordRules({
    super.key,
    required this.longEnough,
    required this.matching,
  });

  final bool longEnough;
  final bool matching;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s8,
      children: [
        _rule(context, Strings.ruleLength, longEnough),
        _rule(context, Strings.ruleMatch, matching),
      ],
    );
  }

  Widget _rule(BuildContext context, String text, bool met) {
    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        checked: met,
        child: Row(
          spacing: AppSpacing.s8,
          children: [
            Icon(
              met ? AppIcons.checkCircle : AppIcons.xCircle,
              size: AppSizes.iconCaret,
              color: met ? colors.success : colors.error,
            ),
            Expanded(
              child: Text(
                text,
                style: AppText.callout.copyWith(color: colors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
