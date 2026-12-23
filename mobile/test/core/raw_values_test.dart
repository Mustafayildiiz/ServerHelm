import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Ways to write a colour without a token.
final _rawColor = RegExp(
  r'0x[0-9a-fA-F]{6,8}\b'
  r'|#[0-9a-fA-F]{6}\b'
  r'|\bColor\s*(\.\s*(from|fromARGB|fromRGBO))?\s*\('
  r'|\bHS[LV]Color\b'
  r'|\bCupertinoColors\b'
  r'|\bColors\.(?!transparent\b)\w+',
);

List<String> _findRawColors(String path, String source) => [
  for (final (index, line) in source.split('\n').indexed)
    if (_rawColor.hasMatch(line)) '$path:${index + 1}: ${line.trim()}',
];

void main() {
  test('screens and widgets take colours only from the tokens', () {
    final files = [
      for (final folder in ['lib/screens', 'lib/widgets'])
        ...Directory(folder)
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')),
    ];

    expect(files, isNotEmpty);
    expect([
      for (final file in files)
        ..._findRawColors(file.path, file.readAsStringSync()),
    ], isEmpty);
  });

  test('the check recognises raw colours', () {
    for (final line in [
      'color: Color(0xFF1C1C1E),',
      'color: const Color.fromARGB(255, 0, 0, 0),',
      'color: Color.fromRGBO(0, 0, 0, 1),',
      'color: Color.from(alpha: 1, red: 0, green: 0, blue: 0),',
      'color: Colors.red,',
      'color: Colors.black54,',
      "color: parse('#1C1C1E'),",
      'final value = 0xFF409CFF;',
    ]) {
      expect(_findRawColors('sample', line), hasLength(1), reason: line);
    }
    for (final line in [
      'color: context.colors.accent,',
      'color: Colors.transparent,',
      'final Color color;',
      'Color color(AppColors colors) => colors.accent;',
    ]) {
      expect(_findRawColors('sample', line), isEmpty, reason: line);
    }
  });
}
