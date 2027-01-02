import 'package:flutter/widgets.dart';

import '../core/theme/theme.dart';

/// One line of a list in a text, in `AppText.callout`.
class BulletItem extends StatelessWidget {
  const BulletItem({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.s8,
    children: [
      Text(
        '•',
        style: AppText.callout.copyWith(color: context.colors.textTertiary),
      ),
      Expanded(child: child),
    ],
  );
}
