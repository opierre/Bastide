import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../backend/backend_connection.dart';

/// Typed failure mapped from the backend's `{error:{code,message,details}}`
/// envelope. `code` is a stable, translatable key the
/// frontend maps to a localized message.
class ApiFailure implements Exception {
  const ApiFailure({required this.code, required this.message, this.details});

  factory ApiFailure.unknown() =>
      const ApiFailure(code: 'UNKNOWN_ERROR', message: 'Unexpected error');

  final String code;
  final String message;
  final Map<String, dynamic>? details;

  @override
  String toString() => 'ApiFailure($code: $message)';
}

/// A binary response body with its headers (lower-cased names).
class ApiBytesResponse {
  const ApiBytesResponse({
    required this.bytes,
    required this.headers,
    this.statusCode = 200,
  });

  final Uint8List bytes;
  final Map<String, String> headers;

  /// 304 when a conditional GET found the caller's copy still current; the
  /// body is then empty.
  final int statusCode;
}

/// Single typed HTTP client for the local sidecar. Owns bearer-header
/// injection, JSON encode/decode, and error-envelope mapping so no other
/// layer talks HTTP directly.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    this.sessionToken,
    http.Client? httpClient,
    this.tokenProvider,
  }) : _httpClient = httpClient ?? http.Client();

  /// The API root of the running backend; its port changes on every launch.
  final Uri baseUrl;

  /// Proves to the backend that the caller is the app that started it. Sent
  /// on every request, separately from the user's bearer token.
  final String? sessionToken;

  final http.Client _httpClient;

  /// Hook returning the current bearer token, injected by the auth feature.
  final String? Function()? tokenProvider;

  Future<dynamic> get(String path, {Map<String, String>? query}) {
    return _send('GET', path, query: query);
  }

  Future<dynamic> post(String path, {Object? body}) {
    return _send('POST', path, body: body);
  }

  Future<dynamic> patch(String path, {Object? body}) {
    return _send('PATCH', path, body: body);
  }

  Future<dynamic> put(String path, {Object? body}) {
    return _send('PUT', path, body: body);
  }

  Future<dynamic> delete(String path, {Map<String, String>? query}) {
    return _send('DELETE', path, query: query);
  }

  /// Uploads a file alongside flat form fields (`POST /imports`).
  ///
  /// Multipart rather than JSON because the backend takes the statement file as
  /// an `UploadFile`. The `Content-Type` header is left to
  /// [http.MultipartRequest], which has to append the generated boundary to it.
  Future<dynamic> postMultipart(
    String path, {
    required String fileField,
    required String fileName,
    required List<int> fileBytes,
    Map<String, String> fields = const {},
  }) => _multipart(
    'POST',
    path,
    fileField: fileField,
    fileName: fileName,
    fileBytes: fileBytes,
    fields: fields,
  );

  /// [postMultipart] for endpoints that replace a resource
  /// (`PUT /auth/me/avatar`).
  Future<dynamic> putMultipart(
    String path, {
    required String fileField,
    required String fileName,
    required List<int> fileBytes,
  }) => _multipart(
    'PUT',
    path,
    fileField: fileField,
    fileName: fileName,
    fileBytes: fileBytes,
  );

  Future<dynamic> _multipart(
    String method,
    String path, {
    required String fileField,
    required String fileName,
    required List<int> fileBytes,
    Map<String, String> fields = const {},
  }) async {
    final uri = baseUrl.replace(path: '${baseUrl.path}$path');
    final request = http.MultipartRequest(method, uri)
      ..headers.addAll(_headers(json: false))
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes(fileField, fileBytes, filename: fileName),
      );

    final streamed = await _httpClient.send(request);
    final response = await http.Response.fromStream(streamed);
    return _decode(response);
  }

  /// POSTs with no body and returns the raw bytes and headers — for endpoints
  /// that answer with a file (`POST /backup/export`). A failure still arrives
  /// as the JSON error envelope and is thrown as [ApiFailure].
  Future<ApiBytesResponse> postForBytes(String path) async {
    final uri = baseUrl.replace(path: '${baseUrl.path}$path');
    final request = http.Request('POST', uri)
      ..headers.addAll(_headers(json: false))
      ..headers['Accept'] = '*/*';

    final streamed = await _httpClient.send(request);
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode >= 400) _decode(response);
    return ApiBytesResponse(
      bytes: response.bodyBytes,
      headers: response.headers,
    );
  }

  /// GETs a binary resource (`GET /auth/me/avatar`). With [ifNoneMatch], a
  /// copy that is still current answers 304 with an empty body instead of
  /// the bytes again. A failure is thrown as [ApiFailure].
  Future<ApiBytesResponse> getBytes(String path, {String? ifNoneMatch}) async {
    final uri = baseUrl.replace(path: '${baseUrl.path}$path');
    final request = http.Request('GET', uri)
      ..headers.addAll(_headers(json: false))
      ..headers['Accept'] = '*/*';
    if (ifNoneMatch != null) request.headers['If-None-Match'] = ifNoneMatch;

    final streamed = await _httpClient.send(request);
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode >= 400) _decode(response);
    return ApiBytesResponse(
      bytes: response.bodyBytes,
      headers: response.headers,
      statusCode: response.statusCode,
    );
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final uri = baseUrl.replace(
      path: '${baseUrl.path}$path',
      queryParameters: query,
    );
    final request = http.Request(method, uri)..headers.addAll(_headers());
    if (body != null) {
      request.body = jsonEncode(body);
    }

    final streamed = await _httpClient.send(request);
    final response = await http.Response.fromStream(streamed);
    return _decode(response);
  }

  Map<String, String> _headers({bool json = true}) {
    final headers = <String, String>{
      if (json) 'Content-Type': 'application/json',
      'Accept': 'application/json',
      sessionTokenHeader: ?sessionToken,
    };
    final token = tokenProvider?.call();
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  dynamic _decode(http.Response response) {
    if (response.statusCode >= 400) throw _failure(response.body);
    return response.body.isEmpty ? null : jsonDecode(response.body);
  }

  /// The envelope of an error answer; any other body (empty, plain text from
  /// an unhandled exception, foreign JSON) is an unknown failure, so callers
  /// only ever see [ApiFailure].
  static ApiFailure _failure(String body) {
    try {
      final error = (jsonDecode(body) as Map<String, dynamic>)['error'];
      if (error is! Map<String, dynamic>) return ApiFailure.unknown();
      return ApiFailure(
        code: error['code'] as String? ?? 'UNKNOWN_ERROR',
        message: error['message'] as String? ?? 'Unexpected error',
        details: error['details'] as Map<String, dynamic>?,
      );
    } on Object {
      return ApiFailure.unknown();
    }
  }
}
