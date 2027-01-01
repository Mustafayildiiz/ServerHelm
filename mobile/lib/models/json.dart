/// Reads a JSON object of the API (docs/11).
///
/// A missing or wrongly typed value throws a [FormatException] that names only the
/// key, because the value may be a token. `ApiClient` turns it into the "unexpected
/// error" of docs/18.
extension type const Json._(Map<String, Object?> _values) {
  factory Json(Object? value) {
    if (value is Map<String, Object?>) return Json._(value);
    throw const FormatException('Expected a JSON object');
  }

  T _read<T>(String key) {
    final value = _values[key];
    if (value is T) return value;
    throw FormatException('Unexpected value of "$key"');
  }

  String string(String key) => _read(key);
  String? stringOrNull(String key) => _read(key);
  bool boolean(String key) => _read(key);
  bool? booleanOrNull(String key) => _read(key);
  int integer(String key) => _read<num>(key).toInt();
  int? integerOrNull(String key) => _read<num?>(key)?.toInt();

  /// Go writes `34.0` as `34`, so every number has to accept an integer.
  double number(String key) => _read<num>(key).toDouble();
  double? numberOrNull(String key) => _read<num?>(key)?.toDouble();

  DateTime time(String key) => _time(key, string(key));
  DateTime? timeOrNull(String key) {
    final text = stringOrNull(key);
    return text == null ? null : _time(key, text);
  }

  DateTime _time(String key, String text) =>
      DateTime.tryParse(text)?.toUtc() ??
      (throw FormatException('Unexpected value of "$key"'));

  /// A calendar day at 00:00 UTC. It is not a moment, so it must not be converted to
  /// local time.
  DateTime date(String key) => _time(key, '${string(key)}T00:00:00Z');

  T object<T>(String key, T Function(Json) parse) => parse(Json(_values[key]));
  T? objectOrNull<T>(String key, T Function(Json) parse) =>
      _values[key] == null ? null : object(key, parse);

  /// The object as it is, for free-form fields such as `metadata`.
  Map<String, Object?> map(String key) => _read(key);
  Map<String, Object?>? mapOrNull(String key) => _read(key);

  List<T> list<T>(String key, T Function(Json) parse) => [
    for (final item in _read<List<Object?>>(key)) parse(Json(item)),
  ];

  List<String> strings(String key) => [
    for (final item in _read<List<Object?>>(key))
      if (item is String)
        item
      else
        throw FormatException('Unexpected value of "$key"'),
  ];
}

/// A value of the API with a fixed set of codes. A newer backend may send a code this
/// version does not know, so every enum has a member for that case.
abstract interface class ApiEnum {
  String get code;
}

/// Finds the member for [code], or returns [unknown].
T enumFromCode<T extends ApiEnum>(List<T> values, String code, T unknown) =>
    values.firstWhere((value) => value.code == code, orElse: () => unknown);

/// Finds the known members for [codes]; unknown codes are left out.
Set<T> enumsFromCodes<T extends ApiEnum>(List<T> values, List<String> codes) =>
    {
      for (final value in values)
        if (codes.contains(value.code)) value,
    };
