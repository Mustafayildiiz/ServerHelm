import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/services/releases.dart';

/// What the phone has stored when there is a new version.
const newVersion = <String, Object>{'update.latest': '1.10.0'};

/// GitHub for tests.
class FakeReleases implements Releases {
  FakeReleases([this.title]);

  /// `null` is for no connection.
  String? title;

  /// Holds the answer back.
  Completer<void>? gate;
  int requests = 0;

  @override
  Future<String?> latestTitle() async {
    requests++;
    await gate?.future;
    return title;
  }
}

/// The browser of the phone. Remembers every call to it.
class FakeBrowser {
  FakeBrowser(WidgetTester tester, {this.opens = true}) {
    const channel = MethodChannel('serverhelm/download');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return opens;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  final bool opens;
  final calls = <MethodCall>[];
}
