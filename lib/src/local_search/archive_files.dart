import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/local_search/archive_write_stub.dart'
    if (dart.library.io) 'package:flutchat/src/local_search/archive_write_io.dart';
import 'package:flutchat/src/media/dialog_titles.dart';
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

  /// Po przywróceniu (także nieudanym albo przerwanym): usuwa kopię wybranego pliku, jeśli
  /// okno wyboru ją zrobiło (Android kopiuje wybrany dokument do pamięci podręcznej).
  Future<void> release();
}

/// [ArchiveFiles] przez `file_picker`.
final class PlatformArchiveFiles implements ArchiveFiles {
  const PlatformArchiveFiles();

  @override
  Future<bool> save(String fileName, Stream<Uint8List> data) async {
    if (FilePicker.supportsSaveFileFromStream) {
      final saved = await FilePicker.saveFileFromStream(
        dialogTitle: DialogTitles.save,
        fileName: fileName,
        data: data,
      );
      // Na web okno zapisu nie zwraca miejsca: plik idzie do pobranych przeglądarki.
      return saved != null || kIsWeb;
    }
    // Na komputerze okno zwraca ścieżkę: pusty plik od okna, treść porcjami od aplikacji.
    if (!kIsWeb &&
        const {
          TargetPlatform.linux,
          TargetPlatform.macOS,
          TargetPlatform.windows,
        }.contains(defaultTargetPlatform)) {
      final target = await FilePicker.saveFile(
        dialogTitle: DialogTitles.save,
        fileName: fileName,
        bytes: Uint8List(0),
      );
      if (target == null) return false;
      await writeArchiveFile(target, data);
      return true;
    }
    // Web i iOS: okno zapisu potrzebuje od razu całej treści.
    final bytes = BytesBuilder(copy: false);
    await data.forEach(bytes.add);
    final saved = await FilePicker.saveFile(
      dialogTitle: DialogTitles.save,
      fileName: fileName,
      bytes: bytes.takeBytes(),
    );
    return saved != null || kIsWeb;
  }

  @override
  Future<void> release() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await FilePicker.clearTemporaryFiles();
    } on Object catch (error) {
      debugPrint('Kopia wybranego pliku: ${error.runtimeType}');
    }
  }

  @override
  Future<PickedArchive?> pick() async {
    final file = await FilePicker.pickFile(dialogTitle: DialogTitles.open);
    if (file == null) return null;
    return (
      name: file.name,
      length: file.lengthSync() ?? await file.length(),
      open: file.readAsByteStream,
    );
  }
}
