import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'log_box.dart';
import 'selectable_lines.dart';
import 'status_badge.dart';
import 'tappable.dart';

/// A line below a command of the console.
@immutable
class ConsoleLine {
  const ConsoleLine(this.text, {this.name, this.icon, this.kind})
    : isLog = false;

  /// With the icon and colour of [kind].
  ConsoleLine.status(StatusKind this.kind, this.text)
    : name = null,
      icon = kind.icon,
      isLog = false;

  /// A line of a log, coloured by its level.
  const ConsoleLine.log(this.text)
    : name = null,
      icon = null,
      kind = null,
      isLog = true;

  final String text;

  /// What the text is about, in a column of its own.
  final String? name;
  final IconData? icon;

  /// Colour of the icon and the text.
  final StatusKind? kind;
  final bool isLog;

  String get plainText => [?name, text].join(' ');
}

/// Heading of a `Console/Entry`: the command and when it was given. The space above it
/// belongs to its touch area.
class ConsoleHeading extends StatelessWidget {
  const ConsoleHeading({
    super.key,
    required this.command,
    required this.time,
    required this.onTap,
    required this.selection,
  });

  final String command;
  final String time;
  final VoidCallback onTap;
  final LinesSelection selection;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TappableSurface(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.edge,
          AppSpacing.s24,
          AppSpacing.edge,
          AppSpacing.s4,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.s8,
          children: [
            const ConsolePrompt(),
            Expanded(
              child: SelectableLine(
                all: selection,
                child: Text(command, style: AppText.code),
              ),
            ),
            SelectionContainer.disabled(
              child: Text(
                time,
                style: AppText.footnote.tabular.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "›" in front of a command.
class ConsolePrompt extends StatelessWidget {
  const ConsolePrompt({super.key});

  @override
  Widget build(BuildContext context) => SelectionContainer.disabled(
    child: ExcludeSemantics(
      child: Text(
        '›',
        style: AppText.code.copyWith(color: context.colors.textSecondary),
      ),
    ),
  );
}

/// One [line] of a `Console/Entry`.
class ConsoleRow extends StatelessWidget {
  const ConsoleRow(
    this.line, {
    super.key,
    this.isLast = false,
    this.isLive = false,
    required this.selection,
  });

  final ConsoleLine line;

  /// Nothing of the same command follows, so there is no space below.
  final bool isLast;

  /// Whether a screen reader says it by itself.
  final bool isLive;
  final LinesSelection selection;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = line.isLog
        ? logColor(line.text, colors)
        : switch (line.kind) {
            null || StatusKind.neutral => colors.textSecondary,
            final kind => kind.color(colors),
          };
    final text = Semantics(
      liveRegion: isLive,
      child: Text(line.text, style: AppText.code.copyWith(color: color)),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.edge,
        0,
        AppSpacing.edge,
        isLast ? 0 : AppSpacing.s4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.s8,
        children: [
          if (line.icon case final icon?)
            SizedBox(
              // In the middle of the first line of text.
              height: MediaQuery.textScalerOf(context)
                  .scale(AppText.code.fontSize! * AppText.code.height!),
              child: Icon(icon, size: AppSizes.iconConsole, color: color),
            ),
          Expanded(
            child: SelectableLine(
              all: selection,
              child: switch (line.name) {
                null => text,
                // The text moves below a name that leaves no room for it.
                final name => Wrap(
                  spacing: AppSpacing.s8,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: AppSizes.consoleName,
                      ),
                      child: Text(name, style: AppText.code),
                    ),
                    text,
                  ],
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}
