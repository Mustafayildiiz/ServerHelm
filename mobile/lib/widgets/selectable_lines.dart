import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// The selection of a list of lines that are built when they come into view. Give it to
/// a [SelectionContainer] around the list and to every [SelectableLine] in it.
///
/// "Tümünü seç" also means the lines that are not built yet; Flutter would only select
/// the visible ones.
class LinesSelection extends StaticSelectionContainerDelegate {
  LinesSelection(this._readAll);

  final List<String> Function() _readAll;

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
    if (_isAll) return SelectedContent(plainText: _readAll().join('\n'));
    final text = super.getSelectedContent()?.plainText;
    if (text == null) return null;
    return SelectedContent(
      plainText: text.endsWith('\n')
          ? text.substring(0, text.length - 1)
          : text,
    );
  }
}

/// One line of a list with a [LinesSelection].
class SelectableLine extends StatefulWidget {
  const SelectableLine({super.key, required this.all, required this.child});

  final LinesSelection all;
  final Widget child;

  @override
  State<SelectableLine> createState() => _SelectableLineState();
}

class _SelectableLineState extends State<SelectableLine> {
  late final _selection = _LineSelection(widget.all);

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _selection, child: widget.child);
}

/// The selection inside one line. Puts a space between its texts and a line break behind
/// them; by default Flutter glues separate texts together.
class _LineSelection extends StaticSelectionContainerDelegate {
  _LineSelection(this._all);

  final LinesSelection _all;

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
  SelectedContent? getSelectedContent() {
    final texts = [
      for (final selectable in selectables)
        if (selectable.getSelectedContent()?.plainText case final text?
            // Empty: touched by the selection, but nothing of it is selected.
            when text.isNotEmpty)
          text,
    ];
    return texts.isEmpty
        ? null
        : SelectedContent(plainText: '${texts.join(' ')}\n');
  }
}
