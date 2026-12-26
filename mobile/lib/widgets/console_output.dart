import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/theme/theme.dart';
import 'console_entry.dart';
import 'selectable_lines.dart';

/// A command and the lines below it.
typedef ConsoleBlock = ({
  int id,
  String command,
  String time,
  List<ConsoleLine> lines,
});

/// The output of the console: selectable, newest command last.
///
/// It stays at its end when something is added or the keyboard opens. Once the user has
/// scrolled up, what they read stays where it is. Only rows near the visible part are
/// built, also when a long log arrives.
class ConsoleOutput extends StatefulWidget {
  const ConsoleOutput({
    super.key,
    required this.blocks,
    required this.onRepeat,
    this.top = 0,
  });

  final List<ConsoleBlock> blocks;

  /// The heading of a command was tapped.
  final ValueChanged<String> onRepeat;

  /// Space above the first row.
  final double top;

  @override
  State<ConsoleOutput> createState() => _ConsoleOutputState();
}

/// Key of a row: the command and the place in it, where 0 is the heading.
typedef _RowId = (int command, int line);

/// How it works: the rows are in two lists that meet at [_split]. The upper one grows
/// upwards from there, the lower one downwards. So nothing moves that is between the
/// meeting point and the visible part, and a list can start at its end without building
/// what is above.
class _ConsoleOutputState extends State<ConsoleOutput> {
  /// Lowest height of a row. More rows than fit on the screen with it are more than the
  /// output can show.
  static const double _minRow = 24;

  static const _lowerKey = ValueKey('lower');

  final _controller = ScrollController();
  final _upperList = GlobalKey();
  final _lowerList = GlobalKey();
  late final _physics = _FollowEnd(() => _isAtEnd);
  late final _selection = LinesSelection(
    () => [
      for (final block in widget.blocks) ...[
        block.command,
        for (final line in block.lines) line.plainText,
      ],
    ],
  );

  /// Until the user scrolls up, and again when they come back.
  bool _isAtEnd = true;

  List<_RowId> _rows = const [];

  /// The first row of the lower list.
  int _split = 0;

  /// Whether the lists meet at the lower edge of the view when the offset is 0, and not
  /// at the upper one.
  bool _meetsBelow = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A turned phone has room for another number of rows.
    MediaQuery.sizeOf(context);
    _place();
  }

  @override
  void didUpdateWidget(ConsoleOutput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.blocks != widget.blocks) _place();
  }

  @override
  void dispose() {
    _controller.dispose();
    _selection.dispose();
    super.dispose();
  }

  void _place() {
    final rows = [
      for (final block in widget.blocks)
        for (var line = 0; line <= block.lines.length; line++) (block.id, line),
    ];
    final pinned = _isAtEnd ? null : _findPinned(rows);
    _rows = rows;
    if (pinned != null) {
      _split = pinned.row;
      _meetsBelow = false;
      _moveTo(-pinned.top);
      return;
    }
    _isAtEnd = true;
    _meetsBelow = rows.length * _minRow > MediaQuery.sizeOf(context).height;
    _split = _meetsBelow ? rows.length : 0;
    // Otherwise `_FollowEnd` moves it.
    if (_meetsBelow) _moveTo(0);
  }

  /// Without telling anybody: the layout that follows makes it true.
  void _moveTo(double offset) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.hasPixels) position.correctBy(offset - position.pixels);
  }

  /// The first visible row that is also one of [rows], and how far it is below the upper
  /// edge of the view.
  ({int row, double top})? _findPinned(List<_RowId> rows) {
    if (!_controller.hasClients) return null;
    final position = _controller.position;
    final meeting =
        (_meetsBelow ? position.viewportDimension : 0) - position.pixels;
    final places = {for (final (index, id) in rows.indexed) id: index};

    ({int row, double top})? first;
    void check(int row, double top, double height) {
      if (row < 0 || row >= _rows.length) return;
      if (top + height <= 0 || top >= position.viewportDimension) return;
      final place = places[_rows[row]];
      if (place == null || (first != null && first!.top <= top)) return;
      first = (row: place, top: top);
    }

    for (final (list, isUpper) in [(_upperList, true), (_lowerList, false)]) {
      final sliver = list.currentContext?.findRenderObject();
      if (sliver is! RenderSliverMultiBoxAdaptor) continue;
      for (
        var child = sliver.firstChild;
        child != null;
        child = sliver.childAfter(child)
      ) {
        final index = sliver.indexOf(child);
        final offset = sliver.childScrollOffset(child)!;
        final height = child.size.height;
        isUpper
            ? check(_split - 1 - index, meeting - offset - height, height)
            : check(_split + index, meeting + offset, height);
      }
    }
    return first;
  }

  bool _onScroll(ScrollUpdateNotification notification) {
    final metrics = notification.metrics;
    _isAtEnd = metrics.pixels >= metrics.maxScrollExtent - 1;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final blocks = {for (final block in widget.blocks) block.id: block};
    Widget row(int index) {
      final (id, line) = _rows[index];
      final block = blocks[id]!;
      final row = line == 0
          ? ConsoleHeading(
              command: block.command,
              time: block.time,
              onTap: () => widget.onRepeat(block.command),
              selection: _selection,
            )
          : ConsoleRow(
              block.lines[line - 1],
              isLast: line == block.lines.length,
              // How the newest command has ended.
              isLive:
                  id == widget.blocks.last.id &&
                  block.lines[line - 1].kind != null &&
                  block.lines[line - 1].name == null,
              selection: _selection,
            );
      return KeyedSubtree(
        key: ValueKey(_rows[index]),
        child: index > 0 && index < _rows.length - 1
            ? row
            // The space at both ends belongs to the outermost rows, so that they can be
            // in either list.
            : Padding(
                padding: EdgeInsets.only(
                  top: index == 0 ? widget.top : 0,
                  bottom: index == _rows.length - 1 ? AppSpacing.s12 : 0,
                ),
                child: row,
              ),
      );
    }

    final places = {for (final (index, id) in _rows.indexed) id: index};
    int? find(Key key, int Function(int row) toIndex, int count) {
      final place = places[(key as ValueKey<_RowId>).value];
      if (place == null) return null;
      final index = toIndex(place);
      return index >= 0 && index < count ? index : null;
    }

    final split = _split;
    final below = _rows.length - split;
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: _onScroll,
      child: SelectionArea(
        child: SelectionContainer(
          delegate: _selection,
          child: CustomScrollView(
            controller: _controller,
            physics: _physics,
            anchor: _meetsBelow ? 1 : 0,
            center: _lowerKey,
            slivers: [
              SliverList.builder(
                key: _upperList,
                itemCount: split,
                itemBuilder: (_, index) => row(split - 1 - index),
                findChildIndexCallback: (key) =>
                    find(key, (row) => split - 1 - row, split),
              ),
              SliverPadding(
                key: _lowerKey,
                padding: EdgeInsets.zero,
                sliver: SliverList.builder(
                  key: _lowerList,
                  itemCount: below,
                  itemBuilder: (_, index) => row(split + index),
                  findChildIndexCallback: (key) =>
                      find(key, (row) => row - split, below),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps the end in view while [isWanted] says so, whatever changes the height of the
/// content or of the view.
class _FollowEnd extends ScrollPhysics {
  const _FollowEnd(this.isWanted, {super.parent});

  final bool Function() isWanted;

  @override
  _FollowEnd applyTo(ScrollPhysics? ancestor) =>
      _FollowEnd(isWanted, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) => isWanted()
      ? newPosition.maxScrollExtent
      : super.adjustPositionForNewDimensions(
          oldPosition: oldPosition,
          newPosition: newPosition,
          isScrolling: isScrolling,
          velocity: velocity,
        );
}
