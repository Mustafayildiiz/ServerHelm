import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/info_providers.dart';
import '../../widgets/widgets.dart';
import 'open_outside.dart';

/// 28. Answers to common questions, and how to reach support.
class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key});

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  /// The question whose answer is shown.
  int? _open;

  @override
  Widget build(BuildContext context) => AppPage(
    topBar: GlassTopBar.detail(
      title: Strings.titleHelp,
      onBack: () => goBack(context, fallback: AppRoutes.start),
    ),
    showsTabBar: false,
    builder: (context, padding) => AppPageColumns(
      padding: padding,
      leading: [
        const SectionHeader(Strings.guide),
        ListGroup(
          children: [
            for (final (index, (question, answer)) in Strings.helpGuide.indexed)
              _Question(
                question: question,
                answer: answer,
                isOpen: index == _open,
                onTap: () =>
                    setState(() => _open = index == _open ? null : index),
              ),
          ],
        ),
      ],
      trailing: [
        ListGroup(
          children: [
            SettingRow(
              icon: AppIcons.info,
              label: Strings.introAgain,
              onTap: () => context.push(AppRoutes.welcome),
            ),
          ],
        ),
        const SectionHeader(Strings.support),
        ListGroup(
          children: [
            if (ref.watch(supportEmailProvider) case final address?)
              SettingRow(
                icon: AppIcons.envelope,
                label: Strings.sendEmail,
                onTap: () => writeToSupport(context, ref, address),
              ),
            SettingRow(
              icon: AppIcons.bug,
              label: Strings.reportBug,
              onTap: () => openOutside(context, ref, issuesAddress),
            ),
          ],
        ),
        const PageNote(Strings.supportNote),
      ],
    ),
  );
}

class _Question extends StatelessWidget {
  const _Question({
    required this.question,
    required this.answer,
    required this.isOpen,
    required this.onTap,
  });

  final String question;
  final String answer;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = AppText.callout.copyWith(color: colors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: isOpen,
          child: TappableSurface(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.row),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s4,
                ),
                child: Row(
                  spacing: AppSpacing.s12,
                  children: [
                    Expanded(
                      child: Text(
                        question,
                        style: isOpen ? AppText.bodyStrong : AppText.body,
                      ),
                    ),
                    RotatedBox(
                      quarterTurns: isOpen ? 3 : 1,
                      child: const RowCaret(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (isOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              AppSpacing.s16,
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  for (final (index, part) in answer.split('`').indexed)
                    TextSpan(
                      text: part,
                      style: index.isOdd
                          ? AppText.code.copyWith(color: colors.textPrimary)
                          : null,
                    ),
                ],
              ),
              style: style,
            ),
          ),
      ],
    );
  }
}
