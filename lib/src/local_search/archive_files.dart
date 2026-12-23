import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Plik archiwum wybrany przez użytkownika.
typedef PickedArchive = ({
  String name,
  int? length,

  /// Czyta plik od początku; można wołać wiele razy.
  Stream<List<int>> Function() open,
});

/// Okna zapisu i wyboru pliku archiwum (w testach atrapa).
abstract interface class ArchiveFiles {
  /// Zapisuje [data] w miejscu wybranym przez użytkownika; fałsz, gdy zrezygnował.
  Future<bool> save(String fileName, Stream<Uint8List> data);

  /// Plik wybrany przez użytkownika; null, gdy zrezygnował.
  Future<PickedArchive?> pick();
}

/// [ArchiveFiles] przez `file_picker`.
final class PlatformArchiveFiles implements ArchiveFiles {
  const PlatformArchiveFiles();

  @override
  Future<bool> save(String fileName, Stream<Uint8List> data) async {
    if (FilePicker.supportsSaveFileFromStream) {
      final saved = await FilePicker.saveFileFromStream(
        fileName: fileName,
        data: data,
      );
      // Na web okno zapisu nie zwraca miejsca: plik idzie do pobranych przeglądarki.
      return saved != null || kIsWeb;
    }
    // Bez zapisu strumieniem okno potrzebuje od razu całej treści.
    final bytes = BytesBuilder(copy: false);
    await data.forEach(bytes.add);
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes.takeBytes(),
    );
    return saved != null || kIsWeb;
  }

  @override
  Future<PickedArchive?> pick() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    return (
      name: file.name,
      length: file.lengthSync() ?? await file.length(),
      open: file.readAsByteStream,
    );
  }
}
