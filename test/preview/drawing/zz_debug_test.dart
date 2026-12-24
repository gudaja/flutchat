import 'dart:io';

import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/dwg_thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('samples', () async {
    for (final f
        in (Directory('/tmp/f50dbg/samples')
            .listSync()
            .whereType<File>()
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))) {
      final name = f.path.split('/').last;
      final bytes = f.readAsBytesSync();
      final t = Stopwatch()..start();
      String info;
      if (name.endsWith('.dwg')) {
        final d = readDwgThumbnail(bytes);
        info = '${d.version} ${d.kind} png=${d.png} ${d.image?.length}';
      } else {
        try {
          final d = await buildDrawing(bytes);
          final s = d.spaces.first;
          info =
              'v=${d.version} units=${d.units} ent=${s.entityCount} tiles=${s.tiles.length} verts=${s.tiles.fold<int>(0, (a, t) => a + t.vertices)} skipped=${d.skipped} trunc=${d.truncated} limited=${d.limited} size=${s.width.toStringAsFixed(3)}x${s.height.toStringAsFixed(3)} texts=${s.tiles.expand((t) => t.texts).map((t) => t.plain).take(2).toList()}';
        } catch (e) {
          info = 'ERR $e';
        }
      }
      // ignore: avoid_print
      print('S $name ${t.elapsedMilliseconds} ms $info');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
