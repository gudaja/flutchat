import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/room/composer/media_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'upuszczony plik z dysku da się wznowić po restarcie (ścieżka)',
    () async {
      final dir = Directory.systemTemp.createTempSync('upuszczenie');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/notatka.txt')..writeAsStringSync('abc');
      final files = await droppedMediaSources([
        DropItemFile(file.path, name: 'notatka.txt', mimeType: 'text/plain'),
      ]);
      final source = files.single;
      expect(source, isA<DiskMediaSource>());
      expect((source as DiskMediaSource).path, file.path);
      expect(source.name, 'notatka.txt');
      expect(source.length, 3);
      expect(source.mimeType, 'text/plain');
    },
  );
}
