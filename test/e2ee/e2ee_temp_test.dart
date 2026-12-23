@TestOn('vm')
library;

import 'dart:io';

import 'package:flutchat/src/e2ee/screens/e2ee_temp_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('f13-temp-'));
  tearDown(() => root.delete(recursive: true));

  Future<Directory> leftover(String name) async {
    final dir = Directory('${root.path}/$name');
    await File('${dir.path}/media').create(recursive: true);
    return dir;
  }

  test('start sprząta odszyfrowane pliki po zakończonych procesach', () async {
    final dead = await leftover('${e2eTempPrefix}424242-abc');
    final old = await leftover('${e2eTempPrefix}xyz'); // bez numeru procesu
    final alive = await leftover('${e2eTempPrefix}777-abc');
    final other = await leftover('inny-katalog');
    final mine = await createTempFile('media', root: root);
    await File(mine.path).writeAsString('tajne');

    final removed = await sweepE2eTemp(
      root: root,
      isRunning: (pid) => pid == 777,
    );

    expect(removed, 2);
    expect(dead.existsSync(), isFalse);
    expect(old.existsSync(), isFalse);
    expect(alive.existsSync(), isTrue);
    expect(other.existsSync(), isTrue);
    expect(File(mine.path).existsSync(), isTrue);
    await mine.delete();
  });

  test('bez wiedzy o procesach zostają tylko młode katalogi', () async {
    final young = await leftover('${e2eTempPrefix}424242-abc');
    expect(await sweepE2eTemp(root: root, isRunning: (_) => null), 0);
    expect(young.existsSync(), isTrue);
    expect(
      await sweepE2eTemp(
        root: root,
        isRunning: (_) => null,
        maxAge: Duration.zero,
      ),
      1,
    );
    expect(young.existsSync(), isFalse);
  });

  test('wylogowanie usuwa wszystkie odszyfrowane pliki procesu', () async {
    final a = await createTempFile('media', root: root);
    final b = await createTempFile('media', root: root);
    await File(a.path).writeAsString('tajne');
    await File(b.path).writeAsString('tajne');
    await b.delete();

    expect(await deleteE2eTempFiles(), 1);
    expect(File(a.path).existsSync(), isFalse);
    expect(root.listSync(), isEmpty);
  });
}
