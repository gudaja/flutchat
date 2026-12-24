import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/table/table_zip.dart';
import 'package:flutter_test/flutter_test.dart';

import 'document_fixtures.dart';

/// Cała część [path] przeczytana strumieniem po 7 bajtów.
String _streamAll(TableZip zip, String path) {
  final source = zip.stream(path, ZipBudget(1 << 30))!;
  final out = BytesBuilder();
  final buffer = Uint8List(7);
  for (
    var n = source.readInto(buffer, 0, 7);
    n > 0;
    n = source.readInto(buffer, 0, 7)
  ) {
    out.add(buffer.sublist(0, n));
  }
  return utf8.decode(out.toBytes());
}

void main() {
  for (final store in [false, true]) {
    test('ta sama część czytana strumieniem drugi raz od początku '
        '(${store ? 'bez kompresji' : 'deflate'})', () {
      // Dokument czyta np. `content.xml` dwa razy: najpierw style, potem treść.
      final text = List.filled(5000, 'abc ').join();
      final zip = TableZip.open(
        zipOf({'a.xml': text, 'b.xml': 'x'}, store: store),
      )!;
      expect(_streamAll(zip, 'a.xml').length, text.length);
      final second = _streamAll(zip, 'a.xml');
      expect(second.length, text.length);
      expect(second == text, isTrue);
    });
  }
}
