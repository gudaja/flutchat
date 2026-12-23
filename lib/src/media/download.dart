import 'dart:async';

import 'package:flutchat/src/media/file_media_source.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Postęp pobierania: bajty pobrane i łączny rozmiar (null, gdy serwer go nie podał).
typedef DownloadProgress = ({int received, int? total});

/// Wynik pobrania.
typedef DownloadResult = ({int bytes, String? fileName, String? contentType});

/// Pobiera plik z serwera do [sink] (np. pliku albo pamięci) z postępem i przerwaniem.
///
/// [url] bez tokenu (z `ServerMediaUrls.file`); dane logowania dokłada [client] tylko dla
/// zaufanych hostów. Rzuca [RcException]; przerwanie przez [cancel] to [RcCancelledException].
/// [sink] nie jest zamykany.
Future<DownloadResult> downloadTo(
  RcMediaClient client,
  Uri url,
  StreamSink<List<int>> sink, {
  void Function(DownloadProgress progress)? onProgress,
  RcCancelToken? cancel,
}) async {
  final response = await client.open(url, cancel: cancel);
  var received = 0;
  await for (final chunk in response.body) {
    if (cancel?.isCancelled ?? false) {
      throw RcCancelledException('GET ${url.path}: przerwano');
    }
    sink.add(chunk);
    received += chunk.length;
    onProgress?.call((received: received, total: response.length));
  }
  return (
    bytes: received,
    fileName: response.fileName,
    contentType: response.contentType,
  );
}

/// Pobiera plik do [path] (poza web) przez plik tymczasowy `<path>.part`: gotowy plik pojawia
/// się dopiero po całym pobraniu, a błąd albo przerwanie go nie zostawia. Na web pobieraniem
/// zajmuje się przeglądarka (adres z `ServerMediaUrls.withCredentials`).
///
/// Rzuca [RcException] (pobranie) albo `FileSystemException` (zapis, np. brak katalogu albo
/// prawa zapisu; wtedy od razu, przed pobraniem treści).
Future<DownloadResult> downloadToFile(
  RcMediaClient client,
  Uri url,
  String path, {
  void Function(DownloadProgress progress)? onProgress,
  RcCancelToken? cancel,
}) async {
  final response = await client.open(url, cancel: cancel);
  var received = 0;
  final body = response.body.map((chunk) {
    if (cancel?.isCancelled ?? false) {
      throw RcCancelledException('GET ${url.path}: przerwano');
    }
    return chunk;
  });
  await saveStreamToFile(
    body,
    path,
    onChunk: (bytes) {
      received = bytes;
      onProgress?.call((received: bytes, total: response.length));
    },
  );
  return (
    bytes: received,
    fileName: response.fileName,
    contentType: response.contentType,
  );
}

/// Pobiera plik szyfrowany end-to-end do [path] (poza web), odszyfrowując go strumieniowo:
/// w pamięci jest tylko bieżący kawałek, a na dysku do końca tylko `<path>.part`. Gotowy plik
/// pojawia się dopiero po sprawdzeniu skrótu SHA-256 z metadanych; niezgodność, uszkodzenie
/// albo przerwanie nie zostawia żadnego pliku.
///
/// [path] buduje aplikacja z nazwy z odszyfrowanych metadanych przepuszczonej przez
/// `safeFileName` z `rc_rest` (nazwa na serwerze to skrót). Rzuca [RcException],
/// [E2eFileIntegrityException] albo `FileSystemException`.
Future<DownloadResult> downloadDecryptedToFile(
  RcMediaClient client,
  Uri url,
  String path,
  E2eFileSecret secret, {
  String? contentType,
  void Function(DownloadProgress progress)? onProgress,
  RcCancelToken? cancel,
}) async {
  final response = await client.open(url, cancel: cancel);
  var received = 0;
  final encrypted = response.body.map((chunk) {
    if (cancel?.isCancelled ?? false) {
      throw RcCancelledException('GET ${url.path}: przerwano');
    }
    received += chunk.length;
    onProgress?.call((received: received, total: response.length));
    return chunk;
  });
  await saveStreamToFile(decryptFileStream(encrypted, secret), path);
  return (bytes: received, fileName: null, contentType: contentType);
}
