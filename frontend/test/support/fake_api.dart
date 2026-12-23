import 'dart:async';

import 'package:bastide/core/api/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// [date] as the wire writes a day: `2026-03-14`.
String? wireDay(DateTime? date) => date?.toIso8601String().substring(0, 10);

/// One request the app sent through [FakeApi].
class ApiCall {
  ApiCall(this.method, this.path, {this.query, this.body, this.fields});

  final String method;
  final String path;
  final Map<String, String>? query;
  final Object? body;

  /// The form fields of a multipart upload.
  final Map<String, String>? fields;

  /// The `:name` segments of the route that answered, e.g. `{'id': 'a1'}`.
  Map<String, String> params = const {};

  Map<String, dynamic> get json => body! as Map<String, dynamic>;

  @override
  String toString() => '$method $path${query == null ? '' : ' $query'}';
}

typedef ApiHandler = FutureOr<Object?> Function(ApiCall call);

/// The backend, faked at the HTTP edge: the real repositories and controllers
/// run, and only the wire answers are scripted.
///
/// Routes are `METHOD /path` with `:name` segments (`GET /accounts/:id`). A
/// route answers with JSON ([reply]), a function of the call ([on]), an error
/// envelope ([fail]) or a request held open ([hold]). Every call is logged in
/// [calls]. A call no route answers fails the test with the routes known.
class FakeApi extends Fake implements ApiClient {
  /// Every avatar of an institution reads the list for its logo; specs that
  /// don't care about logos get an empty one.
  final _routes = <_Route>[_Route('GET', '/institutions', (_) => const [])];
  final List<ApiCall> calls = [];

  /// Answers `method path` with [handler]; a later route wins over an earlier one.
  void on(String method, String path, ApiHandler handler) =>
      _routes.insert(0, _Route(method, path, handler));

  /// Answers `method path` with [json] (or nothing, for a 204).
  void reply(String method, String path, [Object? json]) =>
      on(method, path, (_) => json);

  /// Answers `method path` with the backend's error envelope.
  void fail(
    String method,
    String path, {
    String code = 'INTERNAL_ERROR',
    String message = 'Something went wrong',
    Map<String, dynamic>? details,
  }) => on(
    method,
    path,
    (_) => throw ApiFailure(code: code, message: message, details: details),
  );

  /// Answers `method path` with a raw HTTP [status] and [body], decoded by the
  /// real [ApiClient]: for answers that are not the envelope, such as the
  /// plain-text 500 of an unhandled backend exception.
  void failRaw(String method, String path, int status, String body) => on(
    method,
    path,
    (call) => ApiClient(
      baseUrl: Uri.parse('http://127.0.0.1'),
      httpClient: MockClient((_) async => http.Response(body, status)),
    ).get(call.path),
  );

  /// Holds `method path` open until the returned completer completes.
  Completer<Object?> hold(String method, String path) {
    final completer = Completer<Object?>();
    on(method, path, (_) => completer.future);
    return completer;
  }

  /// The calls to `method path`, in order (the path may carry `:name` segments).
  List<ApiCall> callsTo(String method, String path) => calls
      .where((call) => call.method == method && _match(path, call.path) != null)
      .toList();

  /// The body of the last call to `method path`.
  Map<String, dynamic> lastBody(String method, String path) =>
      callsTo(method, path).last.json;

  Future<dynamic> _send(ApiCall call) async {
    calls.add(call);
    for (final route in _routes) {
      if (route.method != call.method) continue;
      final params = _match(route.path, call.path);
      if (params == null) continue;
      call.params = params;
      return route.handler(call);
    }
    final known = _routes.map((r) => '${r.method} ${r.path}').join('\n  ');
    printOnFailure('FakeApi: no route for $call. Known routes:\n  $known');
    throw StateError('FakeApi: no route for $call');
  }

  static Map<String, String>? _match(String pattern, String path) {
    final want = pattern.split('/');
    final got = path.split('?').first.split('/');
    if (want.length != got.length) return null;
    final params = <String, String>{};
    for (var i = 0; i < want.length; i++) {
      if (want[i].startsWith(':')) {
        params[want[i].substring(1)] = got[i];
      } else if (want[i] != got[i]) {
        return null;
      }
    }
    return params;
  }

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send(ApiCall('GET', path, query: query));

  @override
  Future<dynamic> post(String path, {Object? body}) =>
      _send(ApiCall('POST', path, body: body));

  @override
  Future<dynamic> patch(String path, {Object? body}) =>
      _send(ApiCall('PATCH', path, body: body));

  @override
  Future<dynamic> put(String path, {Object? body}) =>
      _send(ApiCall('PUT', path, body: body));

  @override
  Future<dynamic> delete(String path, {Map<String, String>? query}) =>
      _send(ApiCall('DELETE', path, query: query));

  @override
  Future<dynamic> postMultipart(
    String path, {
    required String fileField,
    required String fileName,
    required List<int> fileBytes,
    Map<String, String> fields = const {},
  }) => _send(
    ApiCall(
      'POST',
      path,
      body: fileBytes,
      fields: {...fields, fileField: fileName},
    ),
  );

  @override
  Future<dynamic> putMultipart(
    String path, {
    required String fileField,
    required String fileName,
    required List<int> fileBytes,
  }) => _send(
    ApiCall('PUT', path, body: fileBytes, fields: {fileField: fileName}),
  );

  @override
  Future<ApiBytesResponse> getBytes(String path, {String? ifNoneMatch}) async =>
      await _send(ApiCall('GET', path)) as ApiBytesResponse;

  @override
  Future<ApiBytesResponse> postForBytes(String path) async =>
      await _send(ApiCall('POST', path)) as ApiBytesResponse;
}

class _Route {
  _Route(this.method, this.path, this.handler);

  final String method;
  final String path;
  final ApiHandler handler;
}
