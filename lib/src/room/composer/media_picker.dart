import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/media/dialog_titles.dart';
import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutter/foundation.dart';
import 'package:pasteboard/pasteboard.dart';

/// [MediaPicker] systemu: okno wyboru plików (`file_picker`) i schowek (`pasteboard`).
final class PlatformMediaPicker implements MediaPicker {
  const PlatformMediaPicker();

  @override
  Future<List<MediaSource>> pick({
    MediaPickKind kind = MediaPickKind.any,
    bool multiple = true,
  }) async {
    final type = switch (kind) {
      MediaPickKind.any => FileType.any,
      MediaPickKind.images => FileType.image,
      MediaPickKind.media => FileType.media,
    };
    final files = multiple
        ? await FilePicker.pickFiles(type: type, dialogTitle: DialogTitles.open)
        : [
            ?await FilePicker.pickFile(
              type: type,
              dialogTitle: DialogTitles.open,
            ),
          ];
    return [
      for (final file in files)
        await _diskOr(
          file.path,
          () async => StreamMediaSource(
            file.name,
            file.lengthSync() ?? await file.length() ?? 0,
            file.readAsByteStream,
          ),
        ),
    ];
  }

  /// Pliki skopiowane w menedżerze plików (desktop), a gdy ich nie ma, obraz.
  @override
  Future<List<MediaSource>> paste() async {
    if (!kIsWeb) {
      final paths = await Pasteboard.files();
      final files = [
        // Na Androidzie schowek daje adresy `content://`, których nie da się czytać jak plików.
        for (final path in paths)
          if (!path.startsWith('content:')) await fileMediaSource(path),
      ];
      if (files.isNotEmpty) return files;
    }
    final image = await Pasteboard.image;
    if (image == null || image.isEmpty) return const [];
    return [BytesMediaSource(_pastedName(), image, mimeType: 'image/png')];
  }

  /// Nazwa wklejonego obrazu z chwilą wklejenia: kolejne wklejenia się nie mylą.
  static String _pastedName() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'image-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.png';
  }
}

/// Plik czytany strumieniem z funkcji (wybrany albo upuszczony; na web także z przeglądarki).
final class StreamMediaSource implements MediaSource {
  StreamMediaSource(this.name, this.length, this._read, {this.mimeType});

  @override
  final String name;

  @override
  final int length;

  @override
  final String? mimeType;

  final Stream<List<int>> Function() _read;

  @override
  Stream<List<int>> openRead() => _read();
}

/// Upuszczone pliki jako [MediaSource]; katalogi są pomijane.
Future<List<MediaSource>> droppedMediaSources(List<DropItem> items) async => [
  for (final item in items)
    if (item is! DropItemDirectory)
      await _diskOr(
        item.path,
        () async => StreamMediaSource(
          item.name,
          await item.length(),
          item.openRead,
          mimeType: item.mimeType,
        ),
        mimeType: item.mimeType,
      ),
];

/// Plik z dysku jako [DiskMediaSource]: przerwana zamknięciem aplikacji wysyłka wraca po
/// restarcie. Bez ścieżki (web, `content://` na Androidzie) plik czytany strumieniem.
Future<MediaSource> _diskOr(
  String? path,
  Future<MediaSource> Function() stream, {
  String? mimeType,
}) async {
  if (kIsWeb || path == null || path.isEmpty || path.startsWith('content:')) {
    return stream();
  }
  try {
    return await fileMediaSource(path, mimeType: mimeType);
  } on Exception {
    return stream();
  }
}
