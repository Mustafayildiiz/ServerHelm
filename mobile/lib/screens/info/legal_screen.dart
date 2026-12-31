import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

/// 30. The privacy policy or the terms of use, as in docs/19.
class LegalScreen extends StatelessWidget {
  const LegalScreen({
    super.key,
    required this.title,
    required this.text,
    required this.supportEmail,
    required this.onBack,
  });

  final String title;

  /// The content of the asset.
  final String text;
  final String supportEmail;
  final VoidCallback onBack;

  static const double _maxWidth = 640;

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: GlassTopBar.detail(title: title, onBack: onBack),
    showsTabBar: false,
    builder: (context, padding) => SelectionArea(
      child: SingleChildScrollView(
        padding: padding,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, line)
                    in text
                        .split('\n')
                        .where((line) => line.isNotEmpty)
                        .indexed)
                  _line(context, index, line),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _line(BuildContext context, int index, String line) {
    final colors = context.colors;
    if (index == 0) {
      return Text(
        line,
        style: AppText.footnote.copyWith(color: colors.textSecondary),
      );
    }
    if (line.startsWith('**')) {
      return Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.s24,
          bottom: AppSpacing.s4,
        ),
        child: Semantics(
          header: true,
          child: Text(line.replaceAll('**', ''), style: AppText.headline),
        ),
      );
    }
    final isItem = line.startsWith('- ');
    final parts = (isItem ? line.substring(2) : line).split('{destek}');
    final text = Text.rich(
      TextSpan(
        children: [
          for (final (index, part) in parts.indexed) ...[
            if (index > 0)
              TextSpan(
                text: supportEmail,
                style: TextStyle(
                  color: colors.accent,
                  decoration: TextDecoration.underline,
                ),
              ),
            TextSpan(text: part),
          ],
        ],
      ),
      style: AppText.callout.copyWith(color: colors.textSecondary),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s8),
      child: isItem
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s8,
              children: [
                Text(
                  '•',
                  style: AppText.callout.copyWith(color: colors.textTertiary),
                ),
                Expanded(child: text),
              ],
            )
          : text,
    );
  }
}
