/// Kopie udostępnionych plików na dysku (poza web).
library;

export 'package:flutchat/src/share_in/share_files_stub.dart'
    if (dart.library.io) 'package:flutchat/src/share_in/share_files_io.dart';
