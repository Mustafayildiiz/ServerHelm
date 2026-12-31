import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/app_version.dart';

void main() {
  test('versions are compared number by number', () {
    AppVersion v(String text) => AppVersion.parse(text)!;
    expect(v('1.10.0') > v('1.9.0'), isTrue);
    expect(v('2.0.0') > v('1.99.99'), isTrue);
    expect(v('1.1.1') > v('1.1.0'), isTrue);
    expect(v('1.1.0') > v('1.1.0'), isFalse);
    expect(v('1.0.9') > v('1.1.0'), isFalse);
    expect(v('1.1.0'), v('1.1.0'));
  });

  test('other texts are no version', () {
    for (final text in [
      '',
      '1.1',
      '1.1.0.0',
      '1.1.0+3',
      'v1.1.0',
      '1.1.0\n',
      '1.-1.0',
      '1.1.99999999999999999999',
    ]) {
      expect(AppVersion.parse(text), isNull, reason: text);
    }
  });

  test('the title of a release names its version', () {
    const version = AppVersion(1, 10, 0);
    expect(version.releaseTitle(131), 'ServerHelm 1.10.0 (131)');
    expect(AppVersion.ofRelease(version.releaseTitle(131)), version);
    for (final title in [
      '',
      'ServerHelm 107',
      'ServerHelm 1.1.0',
      'ServerHelm 1.1.0 (108) beta',
      'Other 1.1.0 (108)',
    ]) {
      expect(AppVersion.ofRelease(title), isNull, reason: title);
    }
  });
}
