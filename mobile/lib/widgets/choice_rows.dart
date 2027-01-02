import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'page_note.dart';
import 'segment.dart';
import 'swatch.dart';

/// `Row/Segment`, for use inside a `ListGroup`: a label above a `Segment`.
class SegmentRow<T> extends StatelessWidget {
  const SegmentRow({
    super.key,
    required this.label,
    this.description,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final String label;

  /// Below the label.
  final String? description;

  /// See [Segment.options].
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s8,
      children: [
        Text(label, style: AppText.body),
        if (description case final description?) PageNote(description),
        Segment(options: options, selected: selected, onChanged: onChanged),
      ],
    ),
  );
}

/// `Row/Theme`, for use inside a `ListGroup`.
class ThemeRow extends StatelessWidget {
  const ThemeRow({super.key, required this.selected, required this.onChanged});

  final ThemeMode selected;
  final ValueChanged<ThemeMode>? onChanged;

  @override
  Widget build(BuildContext context) => SegmentRow(
    label: Strings.theme,
    options: const {
      ThemeMode.system: Strings.themeSystem,
      ThemeMode.light: Strings.themeLight,
      ThemeMode.dark: Strings.themeDark,
    },
    selected: selected,
    onChanged: onChanged,
  );
}

/// `Row/Accent`, for use inside a `ListGroup`: the main colours, on as many lines as they
/// need, and the name of the selected one.
class AccentRow extends StatelessWidget {
  const AccentRow({
    super.key,
    this.label = Strings.accent,
    required this.selected,
    required this.onChanged,
  }) : _onSheet = false;

  /// Without the space around it, for use on a sheet.
  const AccentRow.onSheet({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
  }) : _onSheet = true;

  final String label;
  final AppAccent selected;
  final ValueChanged<AppAccent>? onChanged;
  final bool _onSheet;

  static String nameOf(AppAccent accent) => switch (accent) {
    AppAccent.graphite => Strings.accentGraphite,
    AppAccent.blue => Strings.accentBlue,
    AppAccent.teal => Strings.accentTeal,
    AppAccent.purple => Strings.accentPurple,
    AppAccent.lime => Strings.accentLime,
    AppAccent.pink => Strings.accentPink,
    AppAccent.sand => Strings.accentSand,
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: _onSheet ? EdgeInsets.zero : _padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s8,
      children: [
        Row(
          spacing: AppSpacing.s12,
          children: [
            Expanded(child: Text(label, style: AppText.body)),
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
        Wrap(
          spacing: AppSpacing.s12,
          runSpacing: AppSpacing.s4,
          children: [
            for (final accent in AppAccent.values)
              ColorSwatchButton(
                accent: accent,
                label: nameOf(accent),
                selected: accent == selected,
                onTap: onChanged == null ? null : () => onChanged!(accent),
              ),
          ],
        ),
      ],
    ),
  );
}

const _padding = EdgeInsets.symmetric(
  horizontal: AppSpacing.s16,
  vertical: AppSpacing.s12,
);
