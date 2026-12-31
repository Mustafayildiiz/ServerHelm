import 'dart:convert';
import 'dart:io';

import 'package:serverhelm/core/app_version.dart';
import 'package:serverhelm/services/push_service.dart';

/// What `release-apk` publishes and whether it tells the users (docs/12, Yeni sürüm
/// bildirimi).
///
/// In `mobile/`, with the build number, the title of the latest release and the file to
/// add the outputs to: `dart tool/release.dart 108 "ServerHelm 1.0.0 (107)" out.txt`
void main(List<String> arguments) {
  final [build, previousTitle, output] = arguments;
  final outputs = releaseOutputs(
    pubspec: File('pubspec.yaml').readAsStringSync(),
    build: int.parse(build),
    previousTitle: previousTitle,
  );
  File(output).writeAsStringSync(
    [for (final MapEntry(:key, :value) in outputs.entries) '$key=$value\n']
        .join(),
    mode: FileMode.append,
  );
}

/// The outputs of the step: `title`, `announce` and `message`.
Map<String, String> releaseOutputs({
  required String pubspec,
  required int build,
  required String previousTitle,
}) {
  final line = RegExp(
    r'^version: ([\d.]+)',
    multiLine: true,
  ).firstMatch(pubspec);
  final version = AppVersion.parse(line?[1] ?? '');
  if (version == null) {
    throw const FormatException('pubspec.yaml has no version like 1.2.3');
  }
  // A title without a version is of the time before announcements.
  final previous = AppVersion.ofRelease(previousTitle);
  return {
    'title': version.releaseTitle(build),
    'announce': '${previous != null && version > previous}',
    'message': jsonEncode(announcement(version)),
  };
}

/// The request to FCM (docs/11, Yeni sürüm iletisi).
Map<String, Object?> announcement(AppVersion version) => {
  'message': {
    'topic': updateTopic,
    'notification': {
      'title': 'Yeni sürüm hazır',
      'body': 'ServerHelm $version yüklenebilir.',
    },
    'data': {'type': 'app_update', 'version': '$version'},
    'android': {
      'notification': {'channel_id': 'updates'},
    },
  },
};
