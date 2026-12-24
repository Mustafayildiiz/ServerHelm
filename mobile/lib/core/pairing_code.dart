import 'dart:math' as math;

import 'package:flutter/services.dart';

/// The code that connects an agent, for example `K7F2-9QXM`
/// (docs/moduller/cihaz-eslestirme.md).
abstract final class PairingCode {
  static const length = 8;

  static const _alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  static const _half = length ~/ 2;
  static final _foreign = RegExp('[^$_alphabet]');
  static final _qr = RegExp(
    '^serverhelm://pair\\?code=([$_alphabet]{$length})\$',
  );

  /// The characters of [text] that can be part of a code, without the dash.
  static String clean(String text) {
    // Not with Turkish rules: a code has no "İ".
    final code = text.toUpperCase().replaceAll(_foreign, '');
    return code.substring(0, math.min(code.length, length));
  }

  /// [code] with the dash in the middle, also while it is still being typed.
  static String format(String code) => code.length <= _half
      ? code
      : '${code.substring(0, _half)}-${code.substring(_half)}';

  /// The code in the QR code of the agent, `null` for any other content.
  static String? fromQr(String content) => _qr.firstMatch(content)?.group(1);
}

/// Writes a typed or pasted code as `XXXX-XXXX` and drops everything else.
class PairingCodeFormatter extends TextInputFormatter {
  const PairingCodeFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final code = PairingCode.clean(newValue.text);
    // The cursor stays behind the same character.
    final before = newValue.selection.isValid
        ? PairingCode.clean(newValue.selection.textBefore(newValue.text))
        : code;
    return TextEditingValue(
      text: PairingCode.format(code),
      selection: TextSelection.collapsed(
        offset: PairingCode.format(before).length,
      ),
    );
  }
}
