import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'segment.dart';
import 'sliding_mark.dart';
import 'swatch.dart';

/// `Row/Theme`, for use inside a `ListGroup`: a label above a `Segment`.
class ThemeRow extends StatelessWidget {
  const ThemeRow({super.key, required this.selected, required this.onChanged});

  final ThemeMode selected;
  final ValueChanged<ThemeMode>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s8,
      children: [
        const Text(Strings.theme, style: AppText.body),
        Segment(
          options: const {
            ThemeMode.system: Strings.themeSystem,
            ThemeMode.light: Strings.themeLight,
            ThemeMode.dark: Strings.themeDark,
          },
          selected: selected,
          onChanged: onChanged,
        ),
      ],
    ),
  );
}

/// `Row/Accent`, for use inside a `ListGroup`: the four main colours and the name of
/// the selected one.
class AccentRow extends StatelessWidget {
  const AccentRow({super.key, required this.selected, required this.onChanged});

  final AppAccent selected;
  final ValueChanged<AppAccent>? onChanged;

  static String nameOf(AppAccent accent) => switch (accent) {
    AppAccent.graphite => Strings.accentGraphite,
    AppAccent.blue => Strings.accentBlue,
    AppAccent.teal => Strings.accentTeal,
    AppAccent.purple => Strings.accentPurple,
  };

  static final double _width =
      AppAccent.values.length * (AppSizes.touch + AppSpacing.s12) -
      AppSpacing.s12;

  /// The ring takes on the colours that it passes.
  static Color _ringColor(Brightness brightness, MarkEdges mark) {
    final middle = (mark.start + mark.end) / 2;
    Color at(int index) =>
        AppColors.of(brightness, AppAccent.values[index]).accent;
    return Color.lerp(
      at(middle.floor()),
      at(middle.ceil()),
      middle - middle.floor(),
    )!;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: _padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s8,
      children: [
        Row(
          spacing: AppSpacing.s12,
          children: [
            const Expanded(child: Text(Strings.accent, style: AppText.body)),
            // The selected swatch says the same.
            ExcludeSemantics(
              child: Text(
                nameOf(selected),
                style: AppText.footnote.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            // A narrow column in landscape moves them closer together.
            constraints: BoxConstraints(maxWidth: _width),
            child: SlidingMark(
              index: selected.index,
              painter: (mark) => MarkPainter(
                mark: mark,
                color: _ringColor(Theme.of(context).brightness, mark),
                count: AppAccent.values.length,
                extent: AppSizes.touch,
                stroke: AppSizes.focusBorder,
              ),
              builder: (context, _) => Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final accent in AppAccent.values)
                    ColorSwatchButton(
                      accent: accent,
                      label: nameOf(accent),
                      selected: accent == selected,
                      onTap: onChanged == null
                          ? null
                          : () => onChanged!(accent),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

const _padding = EdgeInsets.symmetric(
  horizontal: AppSpacing.s16,
  vertical: AppSpacing.s12,
);
