import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/pairing_code.dart';

void main() {
  test('keeps only what can be part of a code', () {
    for (final (typed, code) in [
      ('K7F2-9QXM', 'K7F29QXM'),
      ('k7f2-9qxm', 'K7F29QXM'),
      (' k7f2 9qxm\n', 'K7F29QXM'),
      // Easily confused characters are never in a code.
      ('0O1IL K7F2', 'K7F2'),
      ('ıiİşçK7', 'K7'),
      ('K7F29QXMABC', 'K7F29QXM'),
      ('', ''),
    ]) {
      expect(PairingCode.clean(typed), code, reason: typed);
    }
  });

  test('has the dash as soon as the second half begins', () {
    expect(PairingCode.format('K7F2'), 'K7F2');
    expect(PairingCode.format('K7F29'), 'K7F2-9');
    expect(PairingCode.format('K7F29QXM'), 'K7F2-9QXM');
  });

  test('is read only from the QR code of an agent', () {
    expect(PairingCode.fromQr('serverhelm://pair?code=K7F29QXM'), 'K7F29QXM');
    for (final foreign in [
      '',
      'K7F29QXM',
      'https://serverhelm.invalid/pair?code=K7F29QXM',
      'serverhelm://other?code=K7F29QXM',
      'serverhelm://pair?code=K7F2',
      'serverhelm://pair?code=K7F29QXMA',
      'serverhelm://pair?code=K7F29QX0',
      'serverhelm://pair?code=K7F29QXM&next=1',
      ' serverhelm://pair?code=K7F29QXM',
      'serverhelm://pair?code=%FF',
    ]) {
      expect(PairingCode.fromQr(foreign), isNull, reason: foreign);
    }
  });

  group('while typing', () {
    /// `|` is the cursor.
    TextEditingValue value(String text) => TextEditingValue(
      text: text.replaceFirst('|', ''),
      selection: TextSelection.collapsed(offset: text.indexOf('|')),
    );

    for (final (before, after, shown) in [
      ('K7F2|', 'K7F29|', 'K7F2-9|'),
      ('K7F2-9|', 'K7F2-|', 'K7F2|'),
      ('K7F2|-9QXM', 'K7F|-9QXM', 'K7F|9-QXM'),
      ('K7F2-|9QXM', 'K7F2|9QXM', 'K7F2|-9QXM'),
      ('K7|', 'K7o|', 'K7|'),
      ('|', 'k7f2-9qxm|', 'K7F2-9QXM|'),
    ]) {
      test('$before becomes $shown', () {
        expect(
          const PairingCodeFormatter().formatEditUpdate(
            value(before),
            value(after),
          ),
          value(shown),
        );
      });
    }
  });
}
