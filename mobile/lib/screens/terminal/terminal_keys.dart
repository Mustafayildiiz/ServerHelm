import 'package:flutter/material.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/terminal_provider.dart';

/// The keys that the keyboard of a phone does not have: two rows in portrait, one in
/// landscape. They never take the focus, which would close the keyboard.
class TerminalKeys extends StatelessWidget {
  const TerminalKeys({
    super.key,
    required this.session,
    required this.ctrl,
    required this.oneRow,
  });

  final TerminalSession session;
  final bool ctrl;
  final bool oneRow;

  @override
  Widget build(BuildContext context) {
    Widget text(String face, String label, [VoidCallback? onTap]) => _Key(
      face: Text(face),
      label: label,
      oneRow: oneRow,
      onTap: onTap ?? () => session.type(face),
    );
    Widget arrow(IconData icon, String label, TerminalKey key) => _Key(
      face: Icon(icon, size: 18),
      label: label,
      oneRow: oneRow,
      onTap: () => session.press(key),
    );

    final escape = text(
      'Esc',
      'Escape',
      () => session.press(TerminalKey.escape),
    );
    final tab = text('Tab', 'Tab', () => session.press(TerminalKey.tab));
    final control = _Key(
      face: const Text('Ctrl'),
      label: 'Control',
      oneRow: oneRow,
      isOn: ctrl,
      onTap: session.toggleCtrl,
    );
    final interrupt = text('^C', 'Control C', () => session.type('\x03'));
    final slash = text('/', Strings.keySlash);
    final dash = text('-', Strings.keyDash);
    final pipe = text('|', Strings.keyPipe);
    final tilde = text('~', Strings.keyTilde);
    final left = arrow(
      AppIcons.arrowLeft,
      Strings.keyLeft,
      TerminalKey.arrowLeft,
    );
    final down = arrow(
      AppIcons.arrowDown,
      Strings.keyDown,
      TerminalKey.arrowDown,
    );
    final up = arrow(AppIcons.arrowUp, Strings.keyUp, TerminalKey.arrowUp);
    final right = arrow(
      AppIcons.arrowRight,
      Strings.keyRight,
      TerminalKey.arrowRight,
    );

    final rows = oneRow
        ? [
            [
              escape, tab, control, interrupt, slash, dash, pipe, tilde, //
              left, down, up, right,
            ],
          ]
        : [
            [escape, slash, dash, pipe, up, tilde],
            [tab, control, interrupt, left, down, right],
          ];
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.s4,
        vertical: oneRow ? 0 : AppSpacing.s4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in rows)
            Row(children: [for (final key in row) Expanded(child: key)]),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.face,
    required this.label,
    required this.oneRow,
    this.isOn,
    required this.onTap,
  });

  final Widget face;
  final String label;
  final bool oneRow;

  /// `null` for a key that does not stay pressed.
  final bool? isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isOn = this.isOn ?? false;
    final color = isOn ? colors.onAccent : colors.textPrimary;
    return Semantics(
      container: true,
      button: true,
      toggled: this.isOn,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: AppSizes.touch,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 2,
              vertical: oneRow ? AppSpacing.s4 : 2,
            ),
            child: Material(
              color: isOn ? colors.accent : colors.raised,
              borderRadius: AppRadii.r8,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                canRequestFocus: false,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: IconTheme.merge(
                      data: IconThemeData(color: color),
                      child: DefaultTextStyle(
                        style: AppText.code.copyWith(color: color),
                        child: face,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
