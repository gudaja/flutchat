/// Pliki tymczasowe z aparatu i galerii (do wysłania) oraz pliki do otwarcia w innej
/// aplikacji. Na web ich nie ma.
library;

export 'package:flutchat/src/media/temp_files_stub.dart'
    if (dart.library.io) 'package:flutchat/src/media/temp_files_io.dart';
