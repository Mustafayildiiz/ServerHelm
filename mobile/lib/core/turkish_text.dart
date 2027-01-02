/// Upper-cases [text] with Turkish rules: `i` becomes `İ` and `ı` becomes `I`.
/// `String.toUpperCase` knows no locale and would turn `i` into `I`.
String toUpperTurkish(String text) =>
    text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

/// [text] for comparing: without upper case, and with I, İ, ı and i as one letter.
String foldTurkish(String text) =>
    // First: `toLowerCase` makes two characters of `İ`.
    text.replaceAll(RegExp('[Iİı]'), 'i').toLowerCase();

const _alphabet = 'abcçdefgğhıijklmnoöpqrsştuüvwxyz';

/// Orders names like a Turkish dictionary, without regard to upper case.
int compareTurkish(String a, String b) {
  List<int> ranks(String text) => [
    for (final letter
        in text
            .replaceAll('I', 'ı')
            .replaceAll('İ', 'i')
            .toLowerCase()
            .split(''))
      switch (_alphabet.indexOf(letter)) {
        // Digits and signs come first.
        -1 => letter.codeUnitAt(0) - 0x10000,
        final place => place,
      },
  ];
  final (left, right) = (ranks(a), ranks(b));
  for (var i = 0; i < left.length && i < right.length; i++) {
    if (left[i] != right[i]) return left[i].compareTo(right[i]);
  }
  return left.length.compareTo(right.length);
}

/// Initials for an avatar: first letters of the first and the last word.
String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+'))
    ..removeWhere((word) => word.isEmpty);
  if (words.isEmpty) return '';
  final letters = [words.first, if (words.length > 1) words.last];
  return toUpperTurkish(
    letters.map((word) => String.fromCharCode(word.runes.first)).join(),
  );
}
