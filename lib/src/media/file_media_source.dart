/// Plik z dysku jako `MediaSource` (poza web) i zapis pobranego pliku na dysk.
library;

export 'package:flutchat/src/media/file_media_source_stub.dart'
    if (dart.library.io) 'package:flutchat/src/media/file_media_source_io.dart';
