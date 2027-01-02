import 'package:flutter/foundation.dart';

const repositoryAddress = 'https://github.com/Mustafayildiiz/ServerHelm';
const issuesAddress = '$repositoryAddress/issues';

/// Shown at the end of the settings. The same as in pubspec.yaml, which a test checks.
const appVersion = '1.2.0';

/// Settings given at build time with `--dart-define` (docs/12).
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    this.useFakeApi = false,
    this.supportEmail,
  });

  factory AppConfig.fromEnvironment() => AppConfig(
    apiBaseUrl: parseApiBaseUrl(
      const String.fromEnvironment('API_BASE_URL'),
      allowHttp: kDebugMode,
    ),
    useFakeApi: const bool.fromEnvironment('USE_FAKE_API'),
    supportEmail: parseSupportEmail(
      const String.fromEnvironment('SUPPORT_EMAIL'),
    ),
  );

  /// Address of the backend without a path.
  final Uri apiBaseUrl;

  /// Use the sample data in `assets/fake/` instead of a backend.
  final bool useFakeApi;

  /// Where users can write to. Not in the repository (K-91).
  final String? supportEmail;
}

/// `null` for a value that is no address. `release-apk` refuses to publish without one.
String? parseSupportEmail(String value) =>
    RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$').hasMatch(value) ? value : null;

/// Checks the address of the backend.
///
/// Android's cleartext rule in the manifest does not cover Dart sockets, so a build
/// that must not use plain HTTP is stopped here. Without an address a debug build uses
/// the backend on the emulator's host, any other build one that never resolves.
Uri parseApiBaseUrl(String value, {required bool allowHttp}) {
  if (value.isEmpty) {
    return Uri.parse(
      allowHttp ? 'http://10.0.2.2:8080' : 'https://serverhelm.invalid',
    );
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) {
    throw ArgumentError('API_BASE_URL is not an absolute URL');
  }
  if (uri.scheme != 'https' && !(allowHttp && uri.scheme == 'http')) {
    throw ArgumentError('API_BASE_URL must use https');
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  );
}
