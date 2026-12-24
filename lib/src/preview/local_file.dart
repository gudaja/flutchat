import 'dart:typed_data';

import 'package:flutchat/src/preview/local_file_stub.dart'
    if (dart.library.io) 'package:flutchat/src/preview/local_file_io.dart'
    as platform;

/// Pliki na dysku urządzenia (zapisane pobrania). Na web nie ma ścieżek: nic nie istnieje.
abstract final class LocalFiles {
  /// Treść pliku [path]; null, gdy go nie ma, nie da się go odczytać albo ma więcej niż
  /// [maxBytes].
  static Future<Uint8List?> read(String path, {int? maxBytes}) =>
      platform.readLocalFile(path, maxBytes: maxBytes);

  /// Rozmiar pliku [path]; null, gdy go nie ma.
  static Future<int?> size(String path) => platform.localFileSize(path);

  /// Rozmiar i czas zmiany zwykłego pliku [path]; null, gdy go nie ma albo to dowiązanie
  /// lub katalog.
  static Future<({int size, DateTime modified})?> stat(String path) =>
      platform.localFileStat(path);

  /// Usuwa plik [path]; fałsz, gdy się nie udało (plik zostaje).
  static Future<bool> delete(String path) => platform.deleteLocalFile(path);
}
