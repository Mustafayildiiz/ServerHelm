import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/app_version.dart';
import 'package:serverhelm/services/push_service.dart';

import '../../tool/release.dart';

void main() {
  Map<String, String> outputs(String version, String previousTitle) =>
      releaseOutputs(
        pubspec: 'name: serverhelm\nversion: $version+1\n',
        build: 120,
        previousTitle: previousTitle,
      );

  test('a release is announced only when the version goes up', () {
    String announce(String version, String previous) =>
        outputs(version, previous)['announce']!;
    expect(announce('1.10.0', 'ServerHelm 1.9.0 (119)'), 'true');
    // The same version again, and an older one.
    expect(announce('1.1.0', 'ServerHelm 1.1.0 (119)'), 'false');
    expect(announce('1.0.0', 'ServerHelm 1.1.0 (119)'), 'false');
    // Before announcements, and no release at all.
    expect(announce('1.1.0', 'ServerHelm 107'), 'false');
    expect(announce('1.1.0', ''), 'false');
  });

  test('the app can read the title', () {
    expect(
      AppVersion.ofRelease(outputs('1.2.3', '')['title']!),
      const AppVersion(1, 2, 3),
    );
  });

  test('the pubspec of the app has a version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      releaseOutputs(pubspec: pubspec, build: 1, previousTitle: '')['title'],
      endsWith(' (1)'),
    );
    expect(
      () => releaseOutputs(pubspec: 'name: x', build: 1, previousTitle: ''),
      throwsFormatException,
    );
  });

  test('the message is the one of docs/11 and docs/18, on one line', () {
    final text = outputs('1.2.0', '')['message']!;
    expect(text, isNot(contains('\n')));
    final message =
        (jsonDecode(text) as Map<String, Object?>)['message']!
            as Map<String, Object?>;
    expect(message, {
      'topic': updateTopic,
      'notification': {
        'title': 'Yeni sürüm hazır',
        'body': 'ServerHelm 1.2.0 yüklenebilir.',
      },
      'data': {'type': 'app_update', 'version': '1.2.0'},
      'android': {
        'notification': {'channel_id': 'updates'},
      },
    });
    expect(
      parsePush(
        title: null,
        body: null,
        data: message['data']! as Map<String, Object?>,
      ),
      isA<UpdatePush>(),
    );
  });
}
