import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/local_search/archive_write_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('archiwum'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('zapis porcjami do pliku wskazanego w oknie', () async {
    final target = Uri.file('${dir.path}/historia.flutarch');
    File.fromUri(target).writeAsBytesSync(const []);
    await writeArchiveFile(
      target,
      Stream.fromIterable([
        for (var i = 0; i < 3; i++) Uint8List.fromList(List.filled(1000, i)),
      ]),
    );
    final bytes = File.fromUri(target).readAsBytesSync();
    expect(bytes, hasLength(3000));
    expect(bytes.last, 2);
  });

  test('błąd w trakcie (np. złe dane) usuwa niepełny plik', () async {
    final target = Uri.file('${dir.path}/historia.flutarch');
    File.fromUri(target).writeAsBytesSync(const []);
    Stream<Uint8List> data() async* {
      yield Uint8List(10);
      throw StateError('przerwano');
    }

    await expectLater(writeArchiveFile(target, data()), throwsStateError);
    expect(File.fromUri(target).existsSync(), isFalse);
  });
}
