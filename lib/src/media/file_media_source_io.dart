import 'dart:io';

import 'package:flutchat/src/media/media_source.dart';

/// Plik z dysku; rozmiar odczytany teraz, treść czytana strumieniem przy każdej wysyłce.
Future<MediaSource> fileMediaSource(String path, {String? mimeType}) async {
  final file = File(path);
  return _FileMediaSource(
    path,
    file,
    await file.length(),
    file.uri.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => path),
    mimeType,
  );
}

final class _FileMediaSource implements DiskMediaSource {
  _FileMediaSource(
    this.path,
    this._file,
    this.length,
    this.name,
    this.mimeType,
  );

  @override
  final String path;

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
///
/// Plik jest otwierany przed czytaniem strumienia, więc zła ścieżka albo brak prawa zapisu od razu
/// kończy się [FileSystemException] (strumień jest wtedy porzucany). Każdy kawałek jest zapisywany
/// przed odczytem następnego: treść nie gromadzi się w pamięci.
Future<void> saveStreamToFile(
  Stream<List<int>> data,
  String path, {
  void Function(int received)? onChunk,
}) async {
  final part = File('$path.part');
  final RandomAccessFile file;
  try {
    file = await part.open(mode: FileMode.write);
  } on Object {
    // Odpowiedź, której nikt nie przeczyta, zamyka się dopiero po porzuceniu strumienia.
    await data
        .listen(null, onError: (Object _) {}, cancelOnError: true)
        .cancel()
        .catchError((Object _) {});
    rethrow;
  }
  var received = 0;
  try {
    await for (final chunk in data) {
      await file.writeFrom(chunk);
      received += chunk.length;
      onChunk?.call(received);
    }
    await file.flush();
    await file.close();
    await part.rename(path);
  } on Object {
    await file.close().then<void>((_) {}, onError: (Object _) {});
    if (part.existsSync()) await part.delete();
    rethrow;
  }
}
