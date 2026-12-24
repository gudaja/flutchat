import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// Lokalny pośrednik HTTP dla odtwarzacza (KS-13).
///
/// mpv sam łączy się z siecią i domyślnie nie sprawdza certyfikatów (`tls-verify=no`), a nie
/// zna zgód aplikacji, jej urzędów ani certyfikatu klienta. Dlatego plik HTTPS odtwarzacz
/// dostaje jako `http://127.0.0.1:<port>/<token>/…`, a pośrednik pobiera go przez `HttpClient`
/// aplikacji, czyli z tymi samymi zasadami TLS co REST i obrazy. Ciasteczko sesji idzie tylko
/// do hosta i portu docelowego; przekierowanie na inny adres jest wykonywane bez nagłówków.
///
/// Gniazdo nasłuchuje tylko na 127.0.0.1; adres zawiera losowy token (128 bitów), bez którego
/// pośrednik odpowiada 404. Zakresy (`Range`) przechodzą bez zmian, więc przewijanie działa.
///
/// Przez pośrednika idzie też zwykły `http`: mpv nigdy nie łączy się z serwerem sam, więc
/// nie potrzebuje pośrednika sieciowego ze zmiennych środowiska (wyłącza go
/// `configurePlayer`), a ruch do serwera idzie klientem aplikacji, który je stosuje.
/// Gniazdo, którego nie dało się otworzyć, nie zostaje zapamiętane: następne [register]
/// próbuje znowu.
final class MediaRelay {
  MediaRelay({
    HttpClient Function()? client,
    this.maxEntries = 64,
    Future<HttpServer> Function()? bind,
  }) : _client = client ?? HttpClient.new,
       _bind = bind ?? _bindLoopback;

  static final instance = MediaRelay();

  static const maxRedirects = 5;

  final HttpClient Function() _client;
  final Future<HttpServer> Function() _bind;
  final int maxEntries;
  final _random = Random.secure();
  final _entries = <String, ({Uri target, Map<String, String> headers})>{};
  Future<HttpServer>? _server;
  HttpClient? _http;

  /// Adres dla odtwarzacza, pod którym pośrednik poda [target] z nagłówkami [headers].
  /// Rzuca, gdy pośrednika nie da się uruchomić (np. brak gniazda na 127.0.0.1).
  Future<Uri> register(Uri target, Map<String, String> headers) async {
    final starting = _server ??= _start();
    final HttpServer server;
    try {
      server = await starting;
    } on Object {
      if (identical(_server, starting)) _server = null;
      rethrow;
    }
    final token = List.generate(
      16,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _entries[token] = (target: target, headers: Map.of(headers));
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    final name = target.pathSegments.isEmpty
        ? 'media'
        : target.pathSegments.last;
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
      pathSegments: [token, name],
    );
  }

  /// Zapomina adres z [register] (odtwarzacz zamknięty).
  void release(Uri local) {
    if (local.pathSegments.isNotEmpty) {
      _entries.remove(local.pathSegments.first);
    }
  }

  Future<void> close() async {
    final server = _server;
    _server = null;
    _entries.clear();
    _http?.close(force: true);
    _http = null;
    if (server != null) await (await server).close(force: true);
  }

  static Future<HttpServer> _bindLoopback() =>
      HttpServer.bind(InternetAddress.loopbackIPv4, 0);

  Future<HttpServer> _start() async {
    final server = await _bind();
    server.listen((request) => unawaited(_handle(request)));
    return server;
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    final segments = request.uri.pathSegments;
    final entry = segments.isEmpty ? null : _entries[segments.first];
    if (entry == null ||
        (request.method != 'GET' && request.method != 'HEAD')) {
      response.statusCode = entry == null
          ? HttpStatus.notFound
          : HttpStatus.methodNotAllowed;
      await response.close();
      return;
    }
    final http = _http ??= _client();
    try {
      var url = entry.target;
      HttpClientResponse upstream;
      for (var hop = 0; ; hop++) {
        final outgoing = await http.openUrl(request.method, url);
        outgoing.followRedirects = false;
        // Bez gzip: klient rozpakowałby treść, a długość i zakresy dotyczą skompresowanej.
        outgoing.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        final sameTarget =
            url.scheme == entry.target.scheme &&
            url.host == entry.target.host &&
            url.port == entry.target.port;
        if (sameTarget) entry.headers.forEach(outgoing.headers.set);
        for (final name in const ['range', 'if-range']) {
          final value = request.headers.value(name);
          if (value != null) outgoing.headers.set(name, value);
        }
        upstream = await outgoing.close();
        final location = upstream.headers.value(HttpHeaders.locationHeader);
        if (!upstream.isRedirect || location == null || hop >= maxRedirects) {
          break;
        }
        await upstream.drain<void>();
        url = url.resolve(location);
        if (url.scheme != 'https' && url.scheme != 'http') {
          throw const HttpException('nieobsługiwany adres');
        }
      }
      response.statusCode = upstream.statusCode;
      for (final name in const [
        HttpHeaders.contentTypeHeader,
        HttpHeaders.contentLengthHeader,
        HttpHeaders.contentRangeHeader,
        HttpHeaders.acceptRangesHeader,
        HttpHeaders.lastModifiedHeader,
        HttpHeaders.etagHeader,
      ]) {
        final value = upstream.headers.value(name);
        if (value != null) response.headers.set(name, value);
      }
      await response.addStream(upstream);
      await response.close();
    } on Object catch (error) {
      // Bez adresu: zawiera ścieżkę pliku.
      debugPrint('Pośrednik odtwarzacza: ${error.runtimeType}');
      try {
        response.statusCode = HttpStatus.badGateway;
        await response.close();
      } on Object {
        // Odpowiedź już się zaczęła albo odtwarzacz się rozłączył.
      }
    }
  }
}

/// Adres dla odtwarzacza: HTTP i HTTPS przez [MediaRelay], inne (pliki) bez zmian. Gdy
/// pośrednika nie da się uruchomić, rzuca: odtwarzacz nie dostaje wtedy adresu serwera.
Future<(Uri, Map<String, String>)> relayedSource(
  Uri url,
  Map<String, String> headers,
) async {
  if (url.scheme != 'https' && url.scheme != 'http') return (url, headers);
  return (
    await MediaRelay.instance.register(url, headers),
    const <String, String>{},
  );
}

/// Zwalnia adres z [relayedSource].
void releaseRelayedSource(Uri source) => MediaRelay.instance.release(source);
