import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm2/xterm.dart'
    show
        Terminal,
        TerminalController,
        TerminalStyle,
        TerminalTheme,
        TerminalView;

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

/// The screen of the terminal. Two fingers change the size of the text, holding still
/// selects a word.
class TerminalOutputView extends StatefulWidget {
  const TerminalOutputView({
    super.key,
    required this.terminal,
    required this.focusNode,
    required this.isRunning,
    required this.padding,
    required this.fontSize,
    required this.colors,
  });

  final Terminal terminal;
  final FocusNode focusNode;
  final bool isRunning;
  final EdgeInsets padding;

  /// At first.
  final double fontSize;
  final TerminalColors colors;

  @override
  State<TerminalOutputView> createState() => _TerminalOutputViewState();
}

class _TerminalOutputViewState extends State<TerminalOutputView> {
  static const _minSize = 8.0;
  static const _maxSize = 24.0;

  final _controller = TerminalController();
  late double _fontSize = widget.fontSize;

  /// Where each finger is.
  final Map<int, Offset> _fingers = {};

  /// Distance of the two fingers and size of the text when they came down.
  ({double distance, double fontSize})? _pinch;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double get _distance =>
      (_fingers.values.first - _fingers.values.last).distance;

  void _fingerDown(PointerDownEvent event) {
    _fingers[event.pointer] = event.position;
    _pinch = _fingers.length == 2 && _distance > 0
        ? (distance: _distance, fontSize: _fontSize)
        : null;
  }

  void _fingerMove(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    _fingers[event.pointer] = event.position;
    final pinch = _pinch;
    if (pinch == null) return;
    // In half steps: every size draws the whole screen again.
    final size =
        ((pinch.fontSize * _distance / pinch.distance) * 2).round() / 2;
    final next = size.clamp(_minSize, _maxSize);
    if (next != _fontSize) setState(() => _fontSize = next);
  }

  void _fingerUp(PointerEvent event) {
    _fingers.remove(event.pointer);
    _pinch = null;
  }

  Future<void> _copy() async {
    final selection = _controller.selectionFor(widget.terminal.buffer);
    if (selection == null) return;
    final text = widget.terminal.buffer.getText(selection, true);
    _controller.clearSelection();
    await Clipboard.setData(ClipboardData(text: text));
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: Listener(
          onPointerDown: _fingerDown,
          onPointerMove: _fingerMove,
          onPointerUp: _fingerUp,
          onPointerCancel: _fingerUp,
          // The package has no semantics of its own.
          child: Semantics(
            container: true,
            label: Strings.terminalOutput,
            onTap: widget.isRunning ? widget.focusNode.requestFocus : null,
            child: TerminalView(
              widget.terminal,
              controller: _controller,
              focusNode: widget.focusNode,
              readOnly: !widget.isRunning,
              padding: widget.padding,
              theme: _theme(context),
              textStyle: TerminalStyle(
                fontFamily: AppText.mono,
                fontSize: _fontSize,
                height: 1.4,
              ),
              // Columns matter more than large letters; two fingers enlarge them.
              textScaler: TextScaler.noScaling,
              // Without it most keyboards of phones delete nothing.
              deleteDetection: true,
              // With any other, Android keeps suggesting words.
              keyboardType: TextInputType.visiblePassword,
              cursorBlink: false,
            ),
          ),
        ),
      ),
      Positioned(
        top: AppSpacing.s4,
        right: widget.padding.right,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (_, _) => _controller.selection == null
              ? const SizedBox.shrink()
              : AppActionChip(
                  icon: AppIcons.copy,
                  label: Strings.copy,
                  onTap: _copy,
                ),
        ),
      ),
    ],
  );

  TerminalTheme _theme(BuildContext context) {
    final app = context.colors;
    final TerminalPalette(
      :background,
      :foreground,
      :dim,
      :selection,
      :ansi,
      :bright,
    ) = TerminalPalette.of(
      widget.colors,
      app,
      Theme.brightnessOf(context),
    );
    return TerminalTheme(
      cursor: foreground,
      selection: selection,
      foreground: foreground,
      background: background,
      // Programs put "black" on a colour and "white" on the background, so both follow
      // the palette.
      black: background,
      white: foreground,
      red: ansi.red,
      green: ansi.green,
      yellow: ansi.yellow,
      blue: ansi.blue,
      magenta: ansi.magenta,
      cyan: ansi.cyan,
      brightBlack: dim,
      brightWhite: bright ?? foreground,
      brightRed: bright ?? ansi.red,
      brightGreen: bright ?? ansi.green,
      brightYellow: bright ?? ansi.yellow,
      brightBlue: bright ?? ansi.blue,
      brightMagenta: bright ?? ansi.magenta,
      brightCyan: bright ?? ansi.cyan,
      // There is no search.
      searchHitBackground: app.accent,
      searchHitBackgroundCurrent: app.accent,
      searchHitForeground: app.onAccent,
    );
  }
}
