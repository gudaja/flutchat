import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';

/// Zarejestrowane żądanie.
class RecordedRequest {
  RecordedRequest(
    this.method,
    this.uri,
    this.headers,
    this.body, {
    this.bytes = const [],
  });

  final String method;
  final Uri uri;
  final Map<String, Object?> headers;

  /// Ciało rozłożone z JSON (null, gdy go nie było albo nie jest JSON, np. multipart).
  final Object? body;

  /// Surowe ciało.
  final List<int> bytes;

  /// Ścieżka względem `/api/v1/` (np. `rooms.history`).
  String get endpoint {
    final path = uri.path;
    final i = path.indexOf('/api/v1/');
    return i < 0 ? path : path.substring(i + '/api/v1/'.length);
  }

  Json get json => body! as Json;
}

/// Odpowiedź atrapy.
class FakeResponse {
  FakeResponse(
    this.status,
    this.body, {
    this.headers = const {},
    this.contentType = 'application/json',
    this.redirectedTo,
  });

  FakeResponse.json(Object? json, {int status = 200})
    : this(status, jsonEncode(json));

  FakeResponse.fixture(String name, {int status = 200})
    : this(status, readFixture(name));

  final int status;
  final String body;
  final Map<String, List<String>> headers;
  final String contentType;
  final Uri? redirectedTo;
}

typedef Handler = Object Function(RecordedRequest request);

/// Atrapa [HttpClientAdapter]: każde żądanie trafia do [handler], który zwraca [FakeResponse]
/// (także jako `Future`, żeby test mógł przytrzymać odpowiedź) albo rzuca [DioException]
/// (symulacja błędu sieci).
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  Handler handler;
  final requests = <RecordedRequest>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var bytes = const <int>[];
    if (requestStream != null) {
      bytes = await requestStream.expand((chunk) => chunk).toList();
    }
    final isJson = '${options.contentType ?? options.headers['content-type']}'
        .contains('json');
    final text = isJson ? utf8.decode(bytes) : '';
    final request = RecordedRequest(
      options.method,
      options.uri,
      Map.of(options.headers),
      text.isEmpty ? null : jsonDecode(text),
      bytes: bytes,
    );
    requests.add(request);
    final raw = handler(request);
    final result = raw is Future<Object> ? await raw : raw;
    if (result is! FakeResponse) {
      throw StateError('Atrapa zwróciła $result');
    }
    final body = ResponseBody.fromString(
      result.body,
      result.status,
      headers: {
        Headers.contentTypeHeader: [result.contentType],
        ...result.headers,
      },
    );
    if (result.redirectedTo != null) {
      body.redirects = [RedirectRecord(301, 'GET', result.redirectedTo!)];
    }
    return body;
  }

  @override
  void close({bool force = false}) {}
}

/// Dio z atrapą adaptera.
Dio fakeDio(FakeAdapter adapter) => Dio()..httpClientAdapter = adapter;

/// Fixture z `test/fixtures/rest/` w katalogu głównym repozytorium.
String readFixture(String name) {
  var dir = Directory.current.absolute;
  while (true) {
    final file = File('${dir.path}/test/fixtures/rest/$name');
    if (file.existsSync()) return file.readAsStringSync();
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('Brak fixture $name');
    }
    dir = parent;
  }
}

Json fixtureJson(String name) => jsonDecode(readFixture(name)) as Json;

/// Błąd sieci jak z prawdziwego adaptera.
DioException networkError(RecordedRequest request) => DioException(
  requestOptions: RequestOptions(path: request.uri.toString()),
  type: DioExceptionType.connectionError,
  error: const SocketException('Connection refused'),
);
