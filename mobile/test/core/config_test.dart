import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/config.dart';

void main() {
  test('plain HTTP is accepted in debug builds only', () {
    expect(
      parseApiBaseUrl('http://10.0.2.2:8080', allowHttp: true),
      Uri.parse('http://10.0.2.2:8080'),
    );
    expect(
      () => parseApiBaseUrl('http://10.0.2.2:8080', allowHttp: false),
      throwsArgumentError,
    );
  });

  test('https is always accepted, without a trailing path', () {
    for (final allowHttp in [true, false]) {
      expect(
        '${parseApiBaseUrl('https://api.serverhelm.test/', allowHttp: allowHttp)}',
        'https://api.serverhelm.test',
      );
    }
  });

  test('other values are refused', () {
    for (final value in ['api.serverhelm.test', 'ftp://a.test', '/api', '::']) {
      expect(
        () => parseApiBaseUrl(value, allowHttp: true),
        throwsArgumentError,
        reason: value,
      );
    }
  });

  test('a build without an address is harmless', () {
    expect(parseApiBaseUrl('', allowHttp: true).host, '10.0.2.2');
    expect(
      parseApiBaseUrl('', allowHttp: false),
      Uri.parse('https://serverhelm.invalid'),
    );
  });
}
