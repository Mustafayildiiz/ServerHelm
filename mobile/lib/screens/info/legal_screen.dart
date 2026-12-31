import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/info_providers.dart';
import '../../widgets/widgets.dart';
import 'open_outside.dart';

/// 30. The privacy policy or the terms of use, word for word as in docs/19.
class LegalScreen extends ConsumerStatefulWidget {
  const LegalScreen.privacy({super.key})
    : title = Strings.titlePrivacy,
      asset = 'assets/legal/privacy.txt';
  const LegalScreen.terms({super.key})
    : title = Strings.titleTerms,
      asset = 'assets/legal/terms.txt';

  final String title;
  final String asset;

  @override
  ConsumerState<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends ConsumerState<LegalScreen> {
  static const double _maxWidth = 640;

  late final _contact = TapGestureRecognizer()..onTap = _write;

  String? get _email => ref.read(supportEmailProvider);

  void _write() => switch (_email) {
    final address? => writeToSupport(context, ref, address),
    null => openOutside(context, ref, issuesAddress),
  };

  @override
  void dispose() {
    _contact.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: GlassTopBar.detail(
      title: widget.title,
      onBack: () => goBack(context, fallback: AppRoutes.start),
    ),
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
                    in (ref.watch(legalTextProvider(widget.asset)).value ?? '')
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
                // Only a build for development has no address.
                text: _email ?? issuesAddress,
                recognizer: _contact,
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
