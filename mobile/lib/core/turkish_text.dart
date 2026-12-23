/// Upper-cases [text] with Turkish rules: `i` becomes `İ` and `ı` becomes `I`.
/// `String.toUpperCase` knows no locale and would turn `i` into `I`.
String toUpperTurkish(String text) =>
    text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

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
