import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/api_exception.dart';

/// The loaded part of a list that comes in pages (docs/11, Sayfalama).
@immutable
class PagedList<T> {
  const PagedList(
    this.items, {
    this.nextCursor,
    this.isLoadingMore = false,
    this.moreError,
  });

  final List<T> items;

  /// Where the next page starts, `null` at the end.
  final String? nextCursor;
  final bool isLoadingMore;

  /// Why the next page could not be loaded. It is not tried again by itself.
  final ApiException? moreError;

  bool get hasMore => nextCursor != null;

  /// Nothing is shown and nothing is left to load.
  bool get isEmpty => items.isEmpty && !hasMore;
}

/// Loads a list page by page. A refresh and a change of an item keep all loaded pages.
///
/// A subclass watches what its data depends on in [build] and then calls
/// [loadFirstPage].
abstract class PagedNotifier<T> extends AsyncNotifier<PagedList<T>> {
  static const _pageSize = 50;
  static const _largestPage = 100;

  /// Changes with every refresh and every change of an item. An answer that was asked for
  /// before that is old and must not replace the list.
  int _version = 0;

  /// The version that a running refresh belongs to.
  int? _refreshing;

  Future<Paged<T>> load({String? cursor, int? limit});

  String idOf(T item);

  @protected
  bool isCurrent(int version) => ref.mounted && version == _version;

  @protected
  int get version => _version;

  @protected
  Future<PagedList<T>> loadFirstPage() async {
    _version++;
    final page = await load();
    return PagedList(page.items, nextCursor: page.nextCursor);
  }

  /// Loads as much as there is on the screen, and shows it at once.
  Future<void> refresh() async {
    final shown = state.value;
    if (shown == null) {
      if (!state.isLoading) ref.invalidateSelf();
      await future;
      return;
    }
    final version = _refreshing = ++_version;
    final items = <T>[];
    String? cursor;
    try {
      do {
        final missing = shown.items.length - items.length;
        final page = await load(
          cursor: cursor,
          limit: missing > _pageSize ? math.min(missing, _largestPage) : null,
        );
        if (!isCurrent(version)) return;
        items.addAll(page.items);
        cursor = page.nextCursor;
      } while (cursor != null && items.length < shown.items.length);
      state = AsyncData(PagedList(_unique(items), nextCursor: cursor));
    } on ApiException catch (error, stack) {
      if (isCurrent(version) && !_endsAccess(error, stack)) {
        // The next page may have waited for this.
        state = AsyncData(PagedList(shown.items, nextCursor: shown.nextCursor));
      }
      rethrow;
    } finally {
      if (_refreshing == version) _refreshing = null;
    }
  }

  /// Loads the next page. Does nothing while a refresh runs, which shows the list again
  /// when it is done.
  Future<void> more() async {
    final shown = state.value;
    if (shown == null ||
        !shown.hasMore ||
        shown.isLoadingMore ||
        _refreshing == _version) {
      return;
    }
    final version = _version;
    state = AsyncData(
      PagedList(shown.items, nextCursor: shown.nextCursor, isLoadingMore: true),
    );
    try {
      final page = await load(cursor: shown.nextCursor);
      if (!isCurrent(version)) return;
      state = AsyncData(
        PagedList(
          _unique([...shown.items, ...page.items]),
          nextCursor: page.nextCursor,
        ),
      );
    } on ApiException catch (error, stack) {
      if (!isCurrent(version) || _endsAccess(error, stack)) return;
      state = AsyncData(
        PagedList(shown.items, nextCursor: shown.nextCursor, moreError: error),
      );
    }
  }

  /// Without access the user may not see what is already loaded either. `DataView` then
  /// hides the list or leaves the screen. Any other [error] keeps the list.
  bool _endsAccess(ApiException error, StackTrace stack) {
    if (error.code case ApiErrorCode.forbidden || ApiErrorCode.notFound) {
      state = AsyncError(error, stack);
      return true;
    }
    return false;
  }

  /// Shows a change without loading the list again.
  @protected
  void change(List<T> Function(List<T> items) change) {
    final shown = state.value;
    if (shown == null) return;
    _version++;
    state = AsyncData(
      PagedList(change(shown.items), nextCursor: shown.nextCursor),
    );
  }

  /// A new item moves the others to the next page, which then has one of them twice.
  List<T> _unique(List<T> items) {
    final ids = <String>{};
    return [
      for (final item in items)
        if (ids.add(idOf(item))) item,
    ];
  }
}
