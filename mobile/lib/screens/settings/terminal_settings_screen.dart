import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/customization.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/customization_provider.dart';
import '../../widgets/widgets.dart';

/// 35. Size and colours with which screen 31 opens.
class TerminalSettingsScreen extends ConsumerWidget {
  const TerminalSettingsScreen({super.key});

  static (String, String) _labelOf(TerminalColors colors) => switch (colors) {
    TerminalColors.app => (
      Strings.terminalColorsApp,
      Strings.terminalColorsAppText,
    ),
    TerminalColors.black => (
      Strings.terminalColorsBlack,
      Strings.terminalColorsBlackText,
    ),
    TerminalColors.green => (
      Strings.terminalColorsGreen,
      Strings.terminalColorsGreenText,
    ),
    TerminalColors.paper => (
      Strings.terminalColorsPaper,
      Strings.terminalColorsPaperText,
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (size, chosen) = ref.watch(
      customizationProvider.select(
        (custom) => (custom.terminalSize, custom.terminalColors),
      ),
    );
    final notifier = ref.read(customizationProvider.notifier);
    return AppPage(
      showsTabBar: false,
      topBar: GlassTopBar.detail(
        title: Strings.titleTerminal,
        onBack: () => goBack(context, fallback: AppRoutes.settings),
      ),
      builder: (context, padding) => AppPageColumns(
        padding: padding,
        leading: [
          _Preview(colors: chosen, fontSize: size.fontSize),
          ListGroup(
            children: [
              SegmentRow(
                label: Strings.fontSize,
                description: Strings.fontSizeText,
                options: {
                  for (final size in TerminalSize.values) size: size.label,
                },
                selected: size,
                onChanged: notifier.setTerminalSize,
              ),
            ],
          ),
        ],
        trailing: [
          const SectionHeader(Strings.terminalColors),
          ListGroup(
            children: [
              for (final colors in TerminalColors.values)
                _ColorsRow(
                  colors,
                  label: _labelOf(colors),
                  isSelected: colors == chosen,
                  onTap: () => notifier.setTerminalColors(colors),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

TerminalPalette _paletteOf(BuildContext context, TerminalColors colors) =>
    TerminalPalette.of(colors, context.colors, Theme.brightnessOf(context));

/// What a shell looks like. The numbers are made up.
class _Preview extends StatelessWidget {
  const _Preview({required this.colors, required this.fontSize});

  final TerminalColors colors;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context, colors);
    final prompt = [
      TextSpan(
        text: 'kullanici@sunucu',
        style: TextStyle(color: palette.bright ?? palette.ansi.green),
      ),
      const TextSpan(text: ':'),
      TextSpan(
        text: '~',
        style: TextStyle(color: palette.ansi.blue),
      ),
      const TextSpan(text: r'$ '),
    ];
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.s12),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: AppRadii.r14,
          border: Border.all(color: context.colors.separator),
        ),
        child: Text.rich(
          TextSpan(
            children: [
              ...prompt,
              const TextSpan(text: 'df -h /\n/dev/sda2  466G  23G  6%\n'),
              ...prompt,
              const TextSpan(text: 'uptime -p\nup 1 week, 5 days\n'),
              ...prompt,
              TextSpan(
                text: '\u00a0',
                style: TextStyle(backgroundColor: palette.foreground),
              ),
            ],
          ),
          // As in the terminal.
          textScaler: TextScaler.noScaling,
          style: AppText.code.copyWith(
            fontSize: fontSize,
            height: 1.4,
            color: palette.foreground,
          ),
        ),
      ),
    );
  }
}

class _ColorsRow extends StatelessWidget {
  const _ColorsRow(
    this.colors, {
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final TerminalColors colors;

  /// Name and explanation.
  final (String, String) label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context, colors);
    final (name, text) = label;
    return Semantics(
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      child: TappableSurface(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s8,
          ),
          child: Row(
            spacing: AppSpacing.s12,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: AppSizes.touch,
                  height: AppSizes.leading,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.background,
                    borderRadius: AppRadii.r8,
                    border: Border.all(color: context.colors.separator),
                  ),
                  child: Text(
                    r'$ ls',
                    textScaler: TextScaler.noScaling,
                    style: AppText.code.copyWith(color: palette.foreground),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: AppText.body),
                    PageNote(text),
                  ],
                ),
              ),
              if (isSelected)
                Icon(AppIcons.check, color: context.colors.accent),
            ],
          ),
        ),
      ),
    );
  }
}
