import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// A short explanation between the controls of a page or a sheet.
class PageNote extends StatelessWidget {
  const PageNote(this.text, {super.key, this.textAlign});

  final String text;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: textAlign,
    style: AppText.footnote.copyWith(color: context.colors.textSecondary),
  );
}
