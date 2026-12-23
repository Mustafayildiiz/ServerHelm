import 'json.dart';

/// One page of a list with a cursor (docs/11, Sayfalama). Flutter already has a `Page`.
class Paged<T> {
  const Paged({required this.items, required this.nextCursor});

  factory Paged.fromJson(Json json, T Function(Json) parse) => Paged(
    items: json.list('items', parse),
    nextCursor: json.stringOrNull('next_cursor'),
  );

  final List<T> items;

  /// Cursor of the next page, `null` on the last one.
  final String? nextCursor;
}
