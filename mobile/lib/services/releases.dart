import 'package:dio/dio.dart';

/// Where the app learns about its newest version. Tests replace it.
abstract interface class Releases {
  /// The title of the newest release, `null` when it is not known.
  Future<String?> latestTitle();
}

/// For the fake API and tests: there are no releases.
class NoReleases implements Releases {
  const NoReleases();

  @override
  Future<String?> latestTitle() async => null;
}

/// The releases on GitHub (docs/12, Yeni sürüm bildirimi).
///
/// Not through `ApiClient`: nothing about the user or the session may be sent there.
class GitHubReleases implements Releases {
  /// [adapter] replaces the network in tests.
  GitHubReleases({HttpClientAdapter? adapter})
    : _dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
        ),
      ) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  static const address =
      'https://api.github.com/repos/Mustafayildiiz/ServerHelm/releases/latest';

  final Dio _dio;

  @override
  Future<String?> latestTitle() async {
    try {
      final response = await _dio.get<Object?>(address);
      return switch (response.data) {
        {'name': final String title} => title,
        _ => null,
      };
    } on DioException {
      // Nobody is told: the app looks again tomorrow.
      return null;
    }
  }
}
