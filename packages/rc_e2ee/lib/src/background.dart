// Ciężkie operacje (generowanie RSA, PBKDF2 100 000 iteracji) idą poza wątek główny tam, gdzie
// to możliwe. `webcrypto` na natywnych platformach liczy synchronicznie przez FFI.
export 'background_web.dart' if (dart.library.io) 'background_io.dart';
