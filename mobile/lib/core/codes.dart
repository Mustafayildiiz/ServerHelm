import 'dart:math' as math;

import 'package:flutter/services.dart';

/// A code that people type: groups of four characters with a dash between them.
abstract final class _Groups {
  static const alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  static const size = 4;
  static final _foreign = RegExp('[^$alphabet]');

  static String clean(String text, int length) {
    // Not with Turkish rules: a code has no "İ".
    final code = text.toUpperCase().replaceAll(_foreign, '');
    return code.substring(0, math.min(code.length, length));
  }

  static String format(String code) => [
    for (var i = 0; i < code.length; i += size)
      code.substring(i, math.min(i + size, code.length)),
  ].join('-');
}

/// The code that connects an agent, for example `K7F2-9QXM`
/// (docs/moduller/cihaz-eslestirme.md).
abstract final class PairingCode {
  static const length = 8;

  static final _qr = RegExp(
    '^serverhelm://pair\\?code=([${_Groups.alphabet}]{$length})\$',
  );

  /// The characters of [text] that can be part of a code, without the dash.
  static String clean(String text) => _Groups.clean(text, length);

  /// [code] with the dash in the middle, also while it is still being typed.
  static String format(String code) => _Groups.format(code);

  /// The code in the QR code of the agent, `null` for any other content.
  static String? fromQr(String content) => _qr.firstMatch(content)?.group(1);
}

/// The code of an invite, for example `K7F2-9QXM-AB3D`
/// (docs/moduller/rol-yonetimi.md). It is a secret.
abstract final class InviteCode {
  static const length = 12;

  /// A whole code between other text. Invites arrive as a message with a link, and
  /// people paste all of it.
  static final _whole = RegExp(
    '(?<![A-Z0-9])([${_Groups.alphabet}]{4}-){2}'
    '[${_Groups.alphabet}]{4}(?![A-Z0-9])',
  );

  /// The characters of [text] that can be part of a code, without the dashes.
  static String clean(String text) =>
      _Groups.clean(_whole.stringMatch(text.toUpperCase()) ?? text, length);

  static String format(String code) => _Groups.format(code);

  static bool isComplete(String text) => clean(text).length == length;
}

/// Writes a typed or pasted code in groups of four and drops everything else.
class CodeFormatter extends TextInputFormatter {
  const CodeFormatter.pairing() : _clean = PairingCode.clean;
  const CodeFormatter.invite() : _clean = InviteCode.clean;

  final String Function(String text) _clean;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final code = _clean(newValue.text);
    // The cursor stays behind the same character.
    final before = newValue.selection.isValid
        ? _clean(newValue.selection.textBefore(newValue.text))
        : code;
    return TextEditingValue(
      text: _Groups.format(code),
      selection: TextSelection.collapsed(offset: _Groups.format(before).length),
    );
  }
}
