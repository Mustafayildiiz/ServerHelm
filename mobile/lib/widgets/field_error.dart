import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// Error line below a field. Announced by screen readers when it appears.
class FieldError extends StatelessWidget {
  const FieldError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.error;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.s8,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s4 / 2),
            child: Icon(
              AppIcons.warning,
              size: AppSizes.iconSmall,
              color: color,
            ),
          ),
          Expanded(
            child: Text(
              message,
              style: AppText.footnote.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scrolls to the first [FieldError] below [context] once it is there. For a form whose
/// button can be on the screen while the wrong field is not.
void showFirstError(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    Element? first;
    void search(Element element) {
      if (first != null) return;
      if (element.widget is FieldError) {
        first = element;
      } else {
        element.visitChildElements(search);
      }
    }

    context.visitChildElements(search);
    if (first case final error?) {
      Scrollable.ensureVisible(
        error,
        alignment: 0.5,
        duration: AppMotion.of(context, AppMotion.enterDuration),
        curve: AppMotion.curve,
      ).ignore();
    }
  });
}
