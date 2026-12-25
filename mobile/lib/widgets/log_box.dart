import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/theme/theme.dart';

/// Log box: selectable monospace lines, scrolled to the newest one. Lines are built
/// when they come into view.
class LogBox extends StatefulWidget {
  const LogBox({super.key, required this.lines});

  final List<String> lines;

  @override
  State<LogBox> createState() => _LogBoxState();
}

class _LogBoxState extends State<LogBox> {
  late final _selection = _LogSelection(widget.lines);

  @override
  void didUpdateWidget(LogBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selection.lines = widget.lines;
  }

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

class _LogLine extends StatefulWidget {
  const _LogLine(this.text, {required this.all});

  final String text;
  final _LogSelection all;

  @override
  State<_LogLine> createState() => _LogLineState();
}

class _LogLineState extends State<_LogLine> {
  late final _selection = _LineSelection(widget.all);

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = widget.text;
    return SelectionContainer(
      delegate: _selection,
      child: Text(
        text,
        style: AppText.code.copyWith(
          color: text.contains('ERROR')
              ? colors.error
              : text.contains('WARN')
              ? colors.warning
              : colors.textSecondary,
        ),
      ),
    );
  }
}

/// The selection of the whole box. "Tümünü seç" also means the lines that are not built
/// yet; Flutter would only select the visible ones.
class _LogSelection extends StaticSelectionContainerDelegate {
  _LogSelection(this.lines);

  List<String> lines;

  bool get isAll => _isAll;
  bool _isAll = false;

  @override
  void add(Selectable selectable) {
    super.add(selectable);
    // Flutter tells the next container after the next frame, but asks for none. On a
    // still screen the text could not be selected until something else moved.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    _isAll = event.type == SelectionEventType.selectAll;
    return super.dispatchSelectionEvent(event);
  }

  @override
  SelectedContent? getSelectedContent() {
    if (_isAll) return SelectedContent(plainText: lines.join('\n'));
    final text = super.getSelectedContent()?.plainText;
    if (text == null) return null;
    return SelectedContent(
      plainText: text.endsWith('\n')
          ? text.substring(0, text.length - 1)
          : text,
    );
  }
}

/// The selection inside one line. Puts a line break behind it; by default Flutter glues
/// separate texts together.
class _LineSelection extends StaticSelectionContainerDelegate {
  _LineSelection(this._all);

  final _LogSelection _all;

  @override
  void add(Selectable selectable) {
    super.add(selectable);
    WidgetsBinding.instance.ensureVisualUpdate();
    // A line that scrolls into view after "Tümünü seç".
    if (_all.isAll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_all.isAll && selectables.contains(selectable)) {
          dispatchSelectionEvent(const SelectAllSelectionEvent());
        }
      });
    }
  }

  @override
  SelectedContent? getSelectedContent() =>
      switch (super.getSelectedContent()?.plainText) {
        // Empty: touched by the selection, but nothing of it is selected.
        null || '' => null,
        final selected => SelectedContent(plainText: '$selected\n'),
      };
}
