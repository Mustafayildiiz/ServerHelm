import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef Answer = FutureOr<ResponseBody> Function(RequestOptions request);

/// Answers the requests of an `ApiClient` in a test and remembers them.
class FakeHttp implements HttpClientAdapter {
  FakeHttp(this.answer);

  Answer answer;

  /// `METHOD /path` and access token of every request, in order. dio reuses the
  /// options object for a repeated request, so the values are copied.
  final List<({String call, String? token, Object? body, Uri uri})> requests =
      [];

  Iterable<String> get calls => requests.map((request) => request.call);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add((
      call: '${options.method} ${options.path}',
      token: options.headers[HttpHeaders.authorizationHeader] as String?,
      body: options.data,
      uri: options.uri,
    ));
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonAnswer(
  int status,
  Object? body, {
  Map<String, String> headers = const {},
}) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    HttpHeaders.contentTypeHeader: ['application/json; charset=utf-8'],
    for (final MapEntry(:key, :value) in headers.entries) key: [value],
  },
);

ResponseBody errorAnswer(
  int status,
  String code, {
  String message = 'Test',
  Map<String, String>? fields,
  Map<String, String> headers = const {},
}) => jsonAnswer(status, {
  'error': {'code': code, 'message': message, 'fields': ?fields},
  'request_id': 'test-request',
}, headers: headers);

/// An answer that does not come from the backend, such as the error page of a proxy.
ResponseBody htmlAnswer(int status) => ResponseBody.fromString(
  '<html>test</html>',
  status,
  headers: {
    HttpHeaders.contentTypeHeader: ['text/html'],
  },
);

Never noConnection(RequestOptions request) => throw DioException(
  requestOptions: request,
  type: DioExceptionType.connectionError,
  error: const SocketException('test'),
);

Map<String, Object?> userJson({
  String id = 'user-1',
  bool verified = true,
  String name = 'Derya Aksoy',
}) => {
  'id': id,
  'email': '$id@serverhelm.test',
  'display_name': name,
  'email_verified': verified,
  'created_at': '2026-01-31T14:32:00Z',
};

/// Tokens are named after [name], for example `test-access-1`.
Map<String, Object?> authJson(
  String name, {
  String userId = 'user-1',
  bool verified = true,
}) => {
  'access_token': 'test-access-$name',
  'refresh_token': 'test-refresh-$name',
  'user': userJson(id: userId, verified: verified),
};
