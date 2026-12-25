import 'dart:convert';
import 'dart:io';

final _api = File('../docs/11-api-sozlesmesi.md').readAsStringSync();
final _texts = File('../docs/18-metinler.md').readAsStringSync();

/// The JSON example of [object] in docs/11. The examples write `…` for a value that
/// does not matter; here it becomes a time, which is also a valid text.
Map<String, Object?> documentedExample(String object) {
  final block = RegExp(
    '^(?:### $object|\\*\\*$object\\*\\*)\\n```json\\n(.*?)\\n```',
    multiLine: true,
    dotAll: true,
  ).firstMatch(_api);
  if (block == null) throw StateError('docs/11 has no example of $object');
  final json = block[1]!.replaceAll('"…"', '"2026-01-31T14:32:00Z"');
  return jsonDecode(json) as Map<String, Object?>;
}

/// Error codes of docs/11 with their HTTP status.
Map<String, int> documentedErrorCodes() => {
  for (final row in RegExp(
    r'^\| (\d{3}) \| (.*) \|$',
    multiLine: true,
  ).allMatches(_api))
    for (final code in RegExp('`([a-z_]+)`').allMatches(row[2]!))
      code[1]!: int.parse(row[1]!),
};

/// Error messages of docs/18 per code.
Map<String, String> documentedErrorMessages() {
  final section = _texts.substring(
    _texts.indexOf('## API hata mesajları'),
    _texts.indexOf('**Mobilin kendi ürettikleri'),
  );
  return {
    for (final row in RegExp(
      r'^\| `(\w+)` \| (.*?)(?: \(`POST.*)? \|$',
      multiLine: true,
    ).allMatches(section))
      if (row[1] != 'code') row[1]!: row[2]!,
  };
}

/// Action codes of the audit log that docs/18 has a sentence for.
Set<String> documentedAuditActions() {
  final section = _texts.substring(
    _texts.indexOf('## Denetim cümleleri'),
    _texts.indexOf('## E-postalar'),
  );
  return {
    for (final row in RegExp(
      r'^\| (`.*?) \|',
      multiLine: true,
    ).allMatches(section))
      for (final code in RegExp(r'`(\w+\.\w+)`').allMatches(row[1]!)) code[1]!,
  };
}

/// Every difference in keys and value types between an [actual] value and the
/// [documented] one. `null` matches anything, because the examples cannot show both.
List<String> shapeDifferences(
  Object? documented,
  Object? actual, [
  String path = '',
]) {
  if (documented == null || actual == null) return const [];
  if (documented is num && actual is num) return const [];
  if (documented is String && actual is String) return const [];
  if (documented is bool && actual is bool) return const [];
  if (documented is List && actual is List) {
    if (documented.isEmpty) return const [];
    return [
      for (final item in actual)
        ...shapeDifferences(documented.first, item, '$path[]'),
    ];
  }
  if (documented is Map && actual is Map) {
    return [
      for (final key in documented.keys)
        if (!actual.containsKey(key)) '$path.$key is missing',
      for (final key in actual.keys)
        if (!documented.containsKey(key)) '$path.$key is not documented',
      for (final key in documented.keys)
        // Free-form objects: their keys depend on the action.
        if (key != 'args' && key != 'metadata')
          ...shapeDifferences(documented[key], actual[key], '$path.$key'),
    ];
  }
  return ['$path has another type'];
}

/// Error codes that docs/11 lists for one endpoint, for example `POST /auth/login`.
Set<String> documentedErrorsOf(String endpoint) {
  final row = RegExp(
    '^\\| `${RegExp.escape(endpoint)}`(.*)\$',
    multiLine: true,
  ).firstMatch(_api);
  if (row == null) throw StateError('docs/11 has no endpoint $endpoint');
  final codes = documentedErrorCodes().keys.toSet();
  return {
    for (final word in RegExp('`([a-z_]+)`').allMatches(row[1]!))
      if (codes.contains(word[1])) word[1]!,
  };
}
