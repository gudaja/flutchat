import 'dart:typed_data';

/// Bez systemu plików (web) zapis do wskazanego pliku nie istnieje.
Future<void> writeArchiveFile(Uri target, Stream<Uint8List> data) =>
    throw UnsupportedError('Zapis do pliku bez dart:io');
