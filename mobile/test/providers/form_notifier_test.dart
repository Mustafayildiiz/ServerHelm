import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/providers/app_providers.dart';
import 'package:serverhelm/providers/form_notifier.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';

import '../support/fake_api.dart';

typedef _Values = ({String name, String size});

/// Answers of the backend, one for each request.
final _answers = <Completer<void>>[];

class _TestForm extends FormNotifier<_Values> {
  @override
  Set<String> get fields => const {'name', 'size'};

  @override
  Map<String, String> validate(_Values values) => {
    if (values.name.isEmpty) 'name': 'empty',
  };

  @override
  Future<void> send(_Values values) {
    _answers.add(Completer());
    return _answers.last.future;
  }
}

final _provider = NotifierProvider.autoDispose<_TestForm, FormStatus>(
  _TestForm.new,
);

void main() {
  late TestClock clock;
  late SessionManager session;
  late ProviderContainer container;
  late ProviderSubscription<FormStatus> subscription;

  setUp(() {
    _answers.clear();
    clock = TestClock();
    session = SessionManager(MemorySecureStore());
    container = ProviderContainer(
      overrides: [
        sessionManagerProvider.overrideWithValue(session),
        clockProvider.overrideWithValue(() => clock.time),
      ],
    );
    addTearDown(container.dispose);
    subscription = container.listen(_provider, (_, _) {});
  });

  _TestForm form() => container.read(_provider.notifier);
  FormStatus status() => container.read(_provider);

  Future<bool> refuse(ApiException error) {
    final result = form().submit((name: 'a', size: '1'));
    _answers.last.completeError(error);
    return result;
  }

  test('errors appear with the first submit and follow every change', () async {
    form().change((name: '', size: ''), 'name');
    expect(status().errors, isEmpty);

    expect(await form().submit((name: '', size: '')), isFalse);
    expect(status().errors, {'name': 'empty'});
    expect(status().busy, isFalse);
    expect(_answers, isEmpty);

    form().change((name: 'a', size: ''), 'name');
    expect(status().errors, isEmpty);
    form().change((name: '', size: ''), 'name');
    expect(status().errors, {'name': 'empty'});
  });

  test('a form is sent once and stays locked after success', () async {
    final first = form().submit((name: 'a', size: '1'));
    expect(status().busy, isTrue);
    expect(await form().submit((name: 'a', size: '1')), isFalse);
    expect(_answers, hasLength(1));

    _answers.single.complete();
    expect(await first, isTrue);
    expect(status().busy, isTrue);
  });

  test('a message of the backend stays until its field changes', () async {
    final sent = await refuse(
      const ApiException(
        ApiErrorCode.validationFailed,
        'Test',
        fields: {'size': 'wrong'},
      ),
    );
    expect(sent, isFalse);
    expect(status().busy, isFalse);
    expect(status().errors, {'size': 'wrong'});

    form().change((name: 'b', size: '1'), 'name');
    expect(status().errors, {'size': 'wrong'});
    form().change((name: 'b', size: '2'), 'size');
    expect(status().errors, isEmpty);
  });

  test('a message for a field that the form lacks is not lost', () async {
    const error = ApiException(
      ApiErrorCode.validationFailed,
      'Test',
      fields: {'other': 'wrong'},
    );
    await expectLater(refuse(error), throwsA(same(error)));
    expect(status().errors, isEmpty);
    expect(status().busy, isFalse);
  });

  test('Retry-After closes the form for that time', () async {
    const error = ApiException(
      ApiErrorCode.rateLimited,
      'Test',
      retryAfter: Duration(seconds: 42),
    );
    await expectLater(refuse(error), throwsA(same(error)));

    form().change((name: 'b', size: '1'), 'name');
    clock.time = clock.time.add(const Duration(seconds: 41));
    expect(status().wait!.left(clock.time), const Duration(seconds: 1));
    expect(await form().submit((name: 'b', size: '1')), isFalse);
    expect(_answers, hasLength(1));

    clock.time = clock.time.add(const Duration(seconds: 1));
    form().submit((name: 'b', size: '1')).ignore();
    expect(_answers, hasLength(2));
  });

  test('the end of the session needs no message', () async {
    await session.open(
      AuthResponse(
        accessToken: 'test-access-1',
        refreshToken: 'test-refresh-1',
        user: testUser(),
      ),
    );
    final result = form().submit((name: 'a', size: '1'));
    session.close(SessionEndReason.expired);
    _answers.single.completeError(
      const ApiException(ApiErrorCode.unauthorized, 'Test'),
    );
    expect(await result, isFalse);
  });

  test('an answer after the screen has closed changes nothing', () async {
    final failing = form().submit((name: 'a', size: '1'));
    subscription.close();
    await container.pump();
    _answers.single.completeError(const ApiException.network());
    expect(await failing, isFalse);

    subscription = container.listen(_provider, (_, _) {});
    final successful = form().submit((name: 'a', size: '1'));
    subscription.close();
    await container.pump();
    _answers.last.complete();
    expect(await successful, isTrue);
  });
}
