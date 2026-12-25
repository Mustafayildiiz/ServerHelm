import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/providers/paged_list.dart';
import 'package:serverhelm/services/api_exception.dart';

typedef _Request = ({
  String? cursor,
  int? limit,
  Completer<Paged<String>> answer,
});

final _requests = <_Request>[];

class _TestList extends PagedNotifier<String> {
  @override
  Future<PagedList<String>> build() => loadFirstPage();

  @override
  Future<Paged<String>> load({String? cursor, int? limit}) {
    final answer = Completer<Paged<String>>();
    _requests.add((cursor: cursor, limit: limit, answer: answer));
    return answer.future;
  }

  @override
  String idOf(String item) => item;

  void remove(String item) => change(
    (items) => [
      for (final it in items)
        if (it != item) it,
    ],
  );
}

final _provider =
    AsyncNotifierProvider.autoDispose<_TestList, PagedList<String>>(
      _TestList.new,
    );

const _offline = ApiException(ApiErrorCode.network, 'Test');

void main() {
  late ProviderContainer container;

  setUp(() {
    _requests.clear();
    container = ProviderContainer(retry: (_, _) => null);
    addTearDown(container.dispose);
    container.listen(_provider, (_, _) {});
  });

  _TestList list() => container.read(_provider.notifier);
  PagedList<String> shown() => container.read(_provider).requireValue;

  Future<void> answer(List<String> items, [String? next]) async {
    _requests.last.answer.complete(Paged(items: items, nextCursor: next));
    await pumpEventQueue();
  }

  Future<void> fail() async {
    _requests.last.answer.completeError(_offline);
    await pumpEventQueue();
  }

  test('loads page after page', () async {
    await answer(['a', 'b'], '2');
    expect(shown().items, ['a', 'b']);
    expect(shown().hasMore, true);

    list().more().ignore();
    expect(shown().isLoadingMore, isTrue);
    // A second call does not load the page twice.
    list().more().ignore();
    expect(_requests, hasLength(2));
    expect(_requests.last.cursor, '2');
    await answer(['c']);
    expect(shown().items, ['a', 'b', 'c']);
    expect(shown().hasMore, false);
    list().more().ignore();
    expect(_requests, hasLength(2));
  });

  test('a page that moved shows nothing twice', () async {
    await answer(['a', 'b'], '2');
    list().more().ignore();
    await answer(['b', 'c']);
    expect(shown().items, ['a', 'b', 'c']);
  });

  test('a page that fails can be tried again', () async {
    await answer(['a'], '1');
    list().more().ignore();
    await fail();
    expect(shown().moreError, _offline);
    expect(shown().items, ['a']);
    list().more().ignore();
    expect(shown().moreError, isNull);
    await answer(['b']);
    expect(shown().items, ['a', 'b']);
  });

  for (final code in [ApiErrorCode.forbidden, ApiErrorCode.notFound]) {
    final error = ApiException(code, 'Test');

    test(
      'without access (${code.name}) a refresh takes the list away',
      () async {
        await answer(['a'], '1');
        final told = expectLater(list().refresh(), throwsA(error));
        _requests.last.answer.completeError(error);
        await told;
        expect(container.read(_provider).error, error);

        // Access may come back.
        final again = list().refresh();
        await answer(['b']);
        await again;
        expect(shown().items, ['b']);
        expect(container.read(_provider).hasError, isFalse);
      },
    );

    test('and so does the next page (${code.name})', () async {
      await answer(['a'], '1');
      list().more().ignore();
      _requests.last.answer.completeError(error);
      await pumpEventQueue();
      expect(container.read(_provider).error, error);
    });
  }

  group('a refresh', () {
    test('loads as many items as there are', () async {
      final many = [for (var i = 0; i < 120; i++) '$i'];
      await answer(many.sublist(0, 50), '50');
      list().more().ignore();
      await answer(many.sublist(50, 100), '100');
      list().more().ignore();
      await answer(many.sublist(100), null);

      final refresh = list().refresh();
      expect((_requests.last.cursor, _requests.last.limit), (null, 100));
      await answer(['new', ...many.sublist(0, 99)], '99');
      // What was there stays until everything is loaded.
      expect(shown().items.first, '0');
      expect((_requests.last.cursor, _requests.last.limit), ('99', null));
      await answer(many.sublist(99));
      await refresh;
      expect(shown().items, ['new', ...many]);
    });

    test('that fails keeps the list and tells the caller', () async {
      await answer(['a'], '1');
      final refresh = list().refresh();
      final told = expectLater(refresh, throwsA(_offline));
      await fail();
      await told;
      expect(shown().items, ['a']);
      expect(shown().nextCursor, '1');
    });

    test('replaces a next page that is on its way', () async {
      await answer(['a'], '1');
      list().more().ignore();
      final old = _requests.last.answer;
      final refresh = list().refresh();
      await answer(['x'], '1');
      await refresh;
      old.complete(const Paged(items: ['b'], nextCursor: null));
      await pumpEventQueue();
      expect(shown().items, ['x']);
      expect((shown().isLoadingMore, shown().hasMore), (false, true));
    });

    test('holds back the next page', () async {
      await answer(['a'], '1');
      final refresh = list().refresh();
      list().more().ignore();
      expect(_requests, hasLength(2));
      await answer(['a'], '1');
      await refresh;
      list().more().ignore();
      expect(_requests, hasLength(3));
    });

    test('does not bring back what was removed meanwhile', () async {
      await answer(['a', 'b']);
      final refresh = list().refresh();
      list().remove('a');
      await answer(['a', 'b']);
      await refresh;
      expect(shown().items, ['b']);
    });

    test('after an error starts from the beginning', () async {
      await fail();
      expect(container.read(_provider).hasError, isTrue);
      final refresh = list().refresh();
      await answer(['a']);
      await refresh;
      expect(shown().items, ['a']);
    });
  });
}
