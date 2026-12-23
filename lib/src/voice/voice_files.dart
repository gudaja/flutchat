/// Pliki tymczasowe nagrań: na dysku poza web, w przeglądarce adres `blob:`.
library;

export 'package:flutchat/src/voice/voice_files_stub.dart'
    if (dart.library.io) 'package:flutchat/src/voice/voice_files_io.dart'
    if (dart.library.js_interop) 'package:flutchat/src/voice/voice_files_web.dart';
