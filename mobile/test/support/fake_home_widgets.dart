import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Android side of the widgets in a test.
class FakeHomeWidgets {
  FakeHomeWidgets({this.widgets = const []}) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(_channel, _answer);
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel('serverhelm/widgets');

  List<Map<String, Object?>> widgets;
  Map<String, Object?>? edited;
  String? target;

  /// Every call that changes something, in order.
  final calls = <(String, Object?)>[];

  /// What the widgets show, by id. `null` when they ask to sign in.
  Map<int, Map<String, Object?>>? views = {};

  Future<Object?> _answer(MethodCall call) async => switch (call.method) {
    'list' => widgets,
    'edited' => edited,
    'takeTarget' => _takeTarget(),
    _ => _change(call),
  };

  String? _takeTarget() {
    final value = target;
    target = null;
    return value;
  }

  Object? _change(MethodCall call) {
    calls.add((call.method, call.arguments));
    if (call.method == 'clear') views = null;
    if (call.arguments case {'views': final Map<Object?, Object?> saved}) {
      views = {
        ...?views,
        for (final MapEntry(:key, :value) in saved.entries)
          key! as int: jsonDecode(value! as String) as Map<String, Object?>,
      };
    }
    return null;
  }

  Iterable<String> get names => calls.map((call) => call.$1);

  /// What Android asks the app or the job for.
  Future<void> ask(String method, [Object? arguments]) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            _channel.name,
            _channel.codec.encodeMethodCall(MethodCall(method, arguments)),
            null,
          );
}
