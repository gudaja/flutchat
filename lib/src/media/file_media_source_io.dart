import 'dart:io';

import 'package:flutchat/src/media/media_source.dart';

/// Plik z dysku; rozmiar odczytany teraz, treść czytana strumieniem przy każdej wysyłce.
Future<MediaSource> fileMediaSource(String path, {String? mimeType}) async {
  final file = File(path);
  return _FileMediaSource(
    file,
    await file.length(),
    file.uri.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => path),
    mimeType,
  );
}

final class _FileMediaSource implements MediaSource {
  _FileMediaSource(this._file, this.length, this.name, this.mimeType);

  final File _file;

  @override
  final int length;

  @override
  final String name;

  @override
  final String? mimeType;

  @override
  Stream<List<int>> openRead() => _file.openRead();
}

/// Zapisuje strumień do pliku [path] przez plik tymczasowy `<path>.part`: gotowy plik pojawia
/// się dopiero po całym pobraniu, a błąd albo przerwanie usuwa plik tymczasowy.
Future<void> saveStreamToFile(
  Stream<List<int>> data,
  String path, {
  void Function(int received)? onChunk,
}) async {
  final part = File('$path.part');
  final sink = part.openWrite();
  var received = 0;
  try {
    await for (final chunk in data) {
      sink.add(chunk);
      received += chunk.length;
      onChunk?.call(received);
    }
    await sink.flush();
    await sink.close();
    await part.rename(path);
  } on Object {
    await sink.close().catchError((Object _) {});
    if (part.existsSync()) await part.delete();
    rethrow;
  }
}
