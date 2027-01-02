import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../core/strings.dart';
import '../models/json.dart';
import '../models/models.dart';
import 'api_exception.dart';
import 'session.dart';

/// The only place that talks to the backend (docs/08).
///
/// Every failure becomes an [ApiException]. Nothing is logged: headers, bodies and
/// some answers hold tokens, codes and passwords.
class ApiClient {
  /// [adapter] replaces the network in tests.
  ApiClient({
    required Uri baseUrl,
    required this._session,
    HttpClientAdapter? adapter,
  }) : _streams = Uri.parse('$baseUrl/api/v1'.replaceFirst('http', 'ws')),
       _dio = Dio(
         BaseOptions(
           baseUrl: '$baseUrl/api/v1',
           connectTimeout: _connectTimeout,
           sendTimeout: _answerTimeout,
           receiveTimeout: _answerTimeout,
           // The API never redirects. Following one could send the token elsewhere.
           followRedirects: false,
         ),
       ) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
    _dio.interceptors.add(_SessionInterceptor(this));
  }

  static const _connectTimeout = Duration(seconds: 10);
  static const _answerTimeout = Duration(seconds: 20);

  /// Giving up on a renewal that the backend completes loses the session, so it may
  /// take longer.
  static const _refreshTimeout = Duration(seconds: 60);

  final SessionManager _session;
  final Dio _dio;

  /// Address of the WebSockets: `wss`, or `ws` for a backend on `http`.
  final Uri _streams;

  /// Opens a WebSocket as the signed-in user. The token goes into a header and never into
  /// the address, which proxies write down.
  ///
  /// It is not renewed here: call an endpoint first.
  Future<WebSocket> connect(String path) async {
    final credentials = _session.credentials;
    if (credentials == null) {
      throw const ApiException(
        ApiErrorCode.unauthorized,
        Strings.errorSignedOut,
      );
    }
    final opening = WebSocket.connect(
      '$_streams$path',
      headers: {
        HttpHeaders.authorizationHeader: 'Bearer ${credentials.accessToken}',
      },
    );
    try {
      return await opening.timeout(_connectTimeout);
    } on TimeoutException {
      // Nobody waits for it any more.
      opening.then((socket) => socket.close(), onError: (_) {}).ignore();
      throw const ApiException.network();
    } on IOException {
      throw const ApiException.network();
    }
  }

  /// Calls an endpoint and parses the JSON object it returns.
  ///
  /// [public] is for the endpoints without a token (docs/11, Kimlik uçları). `null`
  /// values in [query] are left out.
  Future<T> request<T>(
    String method,
    String path,
    T Function(Json) parse, {
    Map<String, Object?> query = const {},
    Object? body,
    bool public = false,
  }) async {
    final data = await _send(method, path, query, body, public);
    try {
      return parse(Json(data));
    } on FormatException {
      throw const ApiException.unreadable();
    }
  }

  /// Calls an endpoint whose answer has no body.
  Future<void> send(
    String method,
    String path, {
    Object? body,
    bool public = false,
  }) => _send(method, path, const {}, body, public);

  Future<Object?> _send(
    String method,
    String path,
    Map<String, Object?> query,
    Object? body,
    bool public, {
    Duration? receiveTimeout,
  }) async {
    // Taken here and not in the interceptor: the request belongs to the session in
    // which it was started.
    final credentials = public ? null : _session.credentials;
    if (credentials == null && !public) {
      throw const ApiException(
        ApiErrorCode.unauthorized,
        Strings.errorSignedOut,
      );
    }
    try {
      final response = await _dio.request<Object?>(
        path,
        data: body,
        queryParameters: {
          for (final MapEntry(:key, :value) in query.entries)
            if (value is DateTime)
              key: value.toUtc().toIso8601String()
            else
              key: ?value,
        },
        options: Options(
          method: method,
          receiveTimeout: receiveTimeout,
          extra: {_SessionInterceptor.credentialsKey: credentials},
        ),
      );
      return response.data;
    } on DioException catch (error) {
      throw _toApiException(error);
    }
  }

  Future<AuthResponse> _refresh(String refreshToken) async {
    final data = await _send(
      'POST',
      '/auth/refresh',
      const {},
      {'refresh_token': refreshToken},
      true,
      receiveTimeout: _refreshTimeout,
    );
    try {
      return AuthResponse.fromJson(Json(data));
    } on FormatException {
      throw const ApiException.unreadable();
    }
  }
}

/// Several values of one filter, `null` for no filter (docs/11: "virgülle çoklu").
String? joinCodes(Iterable<ApiEnum> values) =>
    values.isEmpty ? null : values.map((value) => value.code).join(',');

/// Adds the access token, and renews it once when the backend says that it expired.
class _SessionInterceptor extends Interceptor {
  _SessionInterceptor(this._client);

  static const credentialsKey = 'credentials';
  static const _retriedKey = 'retried';

  final ApiClient _client;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.extra[credentialsKey] case final Credentials credentials) {
      options.headers[HttpHeaders.authorizationHeader] =
          'Bearer ${credentials.accessToken}';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final credentials = options.extra[credentialsKey];
    // Public endpoints answer 401 about the form or the refresh token.
    if (credentials is! Credentials) return handler.next(err);

    final code = _toApiException(err).code;
    if (code != ApiErrorCode.tokenExpired) {
      _client._session.handleError(credentials.sessionId, code);
      return handler.next(err);
    }
    if (options.extra[_retriedKey] == true) return handler.next(err);

    try {
      final renewed = await _client._session.renew(
        credentials,
        _client._refresh,
      );
      // The session is over, and a newer one must not answer for it.
      if (renewed == null) return handler.next(err);
      options.extra[credentialsKey] = renewed;
      options.extra[_retriedKey] = true;
      handler.resolve(await _client._dio.fetch<Object?>(options));
    } on ApiException catch (error) {
      handler.next(DioException(requestOptions: options, error: error));
    } on DioException catch (error) {
      handler.next(error);
    }
  }
}

ApiException _toApiException(DioException error) {
  if (error.error case final ApiException known) return known;
  if (error.response case final response?) return _readError(response);
  return switch (error.type) {
    // For example JSON that does not parse. The error text may quote the answer, so it
    // is dropped.
    DioExceptionType.unknown when error.error is! IOException =>
      const ApiException.unreadable(),
    _ => const ApiException.network(),
  };
}

/// Reads the error format of docs/11. Anything else, such as the HTML page of a proxy,
/// is an unreadable answer whatever its status is.
ApiException _readError(Response<Object?> response) {
  try {
    final body = Json(response.data);
    final error = body.object('error', (json) => json);
    final seconds = int.tryParse(
      response.headers.value(HttpHeaders.retryAfterHeader) ?? '',
    );
    return ApiException(
      ApiErrorCode.parse(error.string('code')),
      error.string('message'),
      statusCode: response.statusCode,
      fields: {
        for (final MapEntry(:key, :value)
            in (error.mapOrNull('fields') ?? const {}).entries)
          if (value is String) key: value,
      },
      retryAfter: seconds == null ? null : Duration(seconds: seconds),
      requestId: body.stringOrNull('request_id'),
    );
  } on FormatException {
    return ApiException.unreadable(statusCode: response.statusCode);
  }
}
