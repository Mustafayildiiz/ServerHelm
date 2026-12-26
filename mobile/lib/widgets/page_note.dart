import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// A short explanation between the controls of a page or a sheet.
class PageNote extends StatelessWidget {
  const PageNote(this.text, {super.key, this.textAlign, this.maxLines});

  final String text;
  final TextAlign? textAlign;

  /// Cuts what does not fit.
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: AppText.footnote.copyWith(color: context.colors.textSecondary),
  );
}
