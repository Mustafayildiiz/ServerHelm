import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/theme/theme.dart';

/// Log box: selectable monospace lines, scrolled to the newest one.
class LogBox extends StatefulWidget {
  const LogBox({super.key, required this.lines});

  final List<String> lines;

  @override
  State<LogBox> createState() => _LogBoxState();
}

class _LogBoxState extends State<LogBox> {
  final _selection = _LogSelectionDelegate();

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: AppSizes.logMaxHeight),
      decoration: BoxDecoration(
        color: colors.raised,
        borderRadius: AppRadii.r16,
      ),
      clipBehavior: Clip.antiAlias,
      child: SelectionArea(
        child: SingleChildScrollView(
          // Starts at the last line without knowing the content height.
          reverse: true,
          padding: const EdgeInsets.all(AppSpacing.s12),
          child: SelectionContainer(
            delegate: _selection,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s4,
              children: [
                for (final line in widget.lines)
                  Text(
                    line,
                    style: AppText.code.copyWith(
                      color: _lineColor(line, colors),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Color _lineColor(String line, AppColors colors) {
    if (line.contains('ERROR')) return colors.error;
    if (line.contains('WARN')) return colors.warning;
    return colors.textSecondary;
  }
}

/// Puts a line break between copied lines; by default Flutter glues separate
/// texts together.
class _LogSelectionDelegate extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final lines = [
      for (final selectable in selectables)
        ?selectable.getSelectedContent()?.plainText,
    ];
    return lines.isEmpty ? null : SelectedContent(plainText: lines.join('\n'));
  }
}
