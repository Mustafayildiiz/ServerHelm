import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'selectable_lines.dart';

/// Log box: selectable monospace lines, scrolled to the newest one. Lines are built
/// when they come into view.
class LogBox extends StatefulWidget {
  const LogBox({super.key, required this.lines});

  final List<String> lines;

  @override
  State<LogBox> createState() => _LogBoxState();
}

class _LogBoxState extends State<LogBox> {
  late final _selection = LinesSelection(() => widget.lines);

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = widget.lines;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: AppSizes.logMaxHeight),
      decoration: BoxDecoration(
        color: colors.raised,
        borderRadius: AppRadii.r14,
      ),
      clipBehavior: Clip.antiAlias,
      child: SelectionArea(
        child: SelectionContainer(
          delegate: _selection,
          child: ListView.separated(
            // Starts at the last line without knowing the content height.
            reverse: true,
            shrinkWrap: true,
            padding: const EdgeInsets.all(AppSpacing.s12),
            itemCount: lines.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s4),
            itemBuilder: (context, index) =>
                _LogLine(lines[lines.length - 1 - index], all: _selection),
          ),
        ),
      ),
    );
  }
}

class _LogLine extends StatelessWidget {
  const _LogLine(this.text, {required this.all});

  final String text;
  final LinesSelection all;

  @override
  Widget build(BuildContext context) => SelectableLine(
    all: all,
    child: Text(
      text,
      style: AppText.code.copyWith(color: logColor(text, context.colors)),
    ),
  );
}

/// Colour of a line of a log: its level, if it names one.
Color logColor(String line, AppColors colors) => line.contains('ERROR')
    ? colors.error
    : line.contains('WARN')
    ? colors.warning
    : colors.textSecondary;
