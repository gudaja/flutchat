import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_cache_io.dart'
    show DiskMediaCache, mediaCacheRoot;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('flutchat_media');
  });

  tearDown(() async {
    if (root.existsSync()) await root.delete(recursive: true);
  });

  Uint8List bytes(int length, [int value = 1]) =>
      Uint8List(length)..fillRange(0, length, value);

  test('zapis i odczyt, brak zdjęcia, nieznany klucz', () async {
    final cache = openMediaCache('anna@https://a.pl', root: root.path);
    await cache.write(
      'https://a.pl/file-upload/F/a.png',
      CachedMedia(bytes(10, 5), contentType: 'image/png'),
    );
    await cache.write('https://a.pl/avatar/x', CachedMedia.noPhoto());
    final read = (await cache.read('https://a.pl/file-upload/F/a.png'))!;
    expect(read.bytes, bytes(10, 5));
    expect(read.contentType, 'image/png');
    expect(read.isNoPhoto, isFalse);
    expect((await cache.read('https://a.pl/avatar/x'))!.isNoPhoto, isTrue);
    expect(await cache.read('https://a.pl/inny'), isNull);
    // Pusty plik to nie to samo co brak zdjęcia.
    await cache.write('k', CachedMedia(Uint8List(0)));
    expect((await cache.read('k'))!.isNoPhoto, isFalse);
  });

  test('konta mają osobne katalogi, wylogowanie usuwa tylko swój', () async {
    final anna = openMediaCache('anna@https://a.pl', root: root.path);
    final bob = openMediaCache('bob@https://a.pl', root: root.path);
    await anna.write('k', CachedMedia(bytes(3)));
    await bob.write('k', CachedMedia(bytes(4)));
    expect((await anna.read('k'))!.bytes, hasLength(3));
    await wipeMediaCache('anna@https://a.pl', root: root.path);
    expect(
      await openMediaCache('anna@https://a.pl', root: root.path).read('k'),
      isNull,
    );
    expect((await bob.read('k'))!.bytes, hasLength(4));
    await anna.wipe();
    // Po wylogowaniu spóźnione zapisy nie odtwarzają danych.
    await anna.write('k', CachedMedia(bytes(3)));
    expect(await anna.read('k'), isNull);
  });

  test(
    'plik z innym kluczem (kolizja skrótu) albo uszkodzony to brak',
    () async {
      final dir = Directory('${root.path}/konto');
      final cache = DiskMediaCache(dir);
      await cache.write('a', CachedMedia(bytes(3)));
      final fileA = dir.listSync().whereType<File>().single;
      await cache.write('b', CachedMedia(bytes(3, 2)));
      final fileB = dir.listSync().whereType<File>().singleWhere(
        (f) => f.path != fileA.path,
      );
      // Plik klucza `a` pod nazwą pliku klucza `b`: odczyt `b` go nie przyjmie.
      await fileA.copy(fileB.path);
      expect(await cache.read('b'), isNull);
      expect((await cache.read('a'))!.bytes, bytes(3));
      await fileA.writeAsBytes([1, 2, 3]);
      expect(await cache.read('a'), isNull);
      await fileA.writeAsBytes([0x46, 0x43, 0x4D, 0x31, 0, 0, 0, 200]);
      expect(await cache.read('a'), isNull);
    },
  );

  test('po przekroczeniu limitu usuwa najdawniej używane', () async {
    final dir = Directory('${root.path}/konto');
    final cache = DiskMediaCache(dir, maxBytes: 1000);
    for (var i = 0; i < 4; i++) {
      await cache.write('k$i', CachedMedia(bytes(200)));
      // Różne czasy modyfikacji niezależnie od dokładności systemu plików.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    // Odczyt odświeża czas użycia najstarszego.
    expect(await cache.read('k0'), isNotNull);
    await cache.write('k4', CachedMedia(bytes(200)));
    final total = dir.listSync().whereType<File>().fold<int>(
      0,
      (sum, f) => sum + f.statSync().size,
    );
    expect(total, lessThanOrEqualTo(800));
    expect(await cache.read('k0'), isNotNull);
    expect(await cache.read('k4'), isNotNull);
    expect(await cache.read('k1'), isNull);
  });

  test(
    'wylogowanie w trakcie zapisu: zapis kończy się przed usunięciem',
    () async {
      final dir = Directory('${root.path}/konto');
      final cache = DiskMediaCache(dir);
      // Zapis przeszedł już sprawdzenie wylogowania i czeka na system plików.
      final writing = cache.write('k', CachedMedia(bytes(100)));
      final wiping = cache.wipe();
      await writing;
      await wiping;
      expect(dir.existsSync(), isFalse);

      // Katalog już był: zapis w toku nie może przetrwać usunięcia.
      final second = DiskMediaCache(dir);
      await second.write('a', CachedMedia(bytes(10)));
      final late = second.write('b', CachedMedia(bytes(100)));
      await second.wipe();
      await late;
      expect(dir.existsSync(), isFalse);
    },
  );

  group('katalog prywatny', () {
    int mode(FileSystemEntity entity) => entity.statSync().mode & 0x1ff;

    test('nowy katalog konta ma prawa tylko właściciela', () async {
      if (Platform.isWindows) return;
      final dir = Directory('${root.path}/cache/konto');
      await DiskMediaCache(dir).write('k', CachedMedia(bytes(3)));
      expect(mode(dir), 0x1c0); // 0700
      expect(dir.listSync(), hasLength(1));
    });

    test('katalog dostępny dla innych jest tworzony od nowa', () async {
      if (Platform.isWindows) return;
      final dir = Directory('${root.path}/konto')..createSync();
      Process.runSync('chmod', ['777', dir.path]);
      // Podłożony plik z poprawnym kluczem nie jest czytany.
      final planted = DiskMediaCache(Directory('${root.path}/wzor'));
      await planted.write('k', CachedMedia(bytes(3, 9)));
      for (final f in Directory('${root.path}/wzor').listSync()) {
        (f as File).copySync('${dir.path}/${f.uri.pathSegments.last}');
      }
      final cache = DiskMediaCache(dir);
      expect(await cache.read('k'), isNull);
      await cache.write('x', CachedMedia(bytes(3)));
      expect(mode(dir), 0x1c0);
      expect(await cache.read('k'), isNull);
      expect((await cache.read('x'))!.bytes, bytes(3));
    });

    test('dowiązanie zamiast katalogu nie jest używane', () async {
      if (Platform.isWindows) return;
      final target = Directory('${root.path}/cudzy')..createSync();
      final link = Link('${root.path}/konto')..createSync(target.path);
      final cache = DiskMediaCache(Directory(link.path));
      await cache.write('k', CachedMedia(bytes(3)));
      expect(target.listSync(), isEmpty);
      expect(await cache.read('k'), isNull);
    });
  });

  test('katalog pamięci użytkownika na Linuksie', () {
    if (!Platform.isLinux) return;
    expect(
      mediaCacheRoot(environment: {'XDG_CACHE_HOME': '/x/cache', 'HOME': '/h'}),
      '/x/cache/flutchat/media',
    );
    expect(
      mediaCacheRoot(environment: {'XDG_CACHE_HOME': 'wzgledna', 'HOME': '/h'}),
      '/h/.cache/flutchat/media',
    );
  });

  test('pamięć w RAM z limitem', () async {
    final cache = MemoryMediaCache(maxBytes: 10);
    await cache.write('a', CachedMedia(bytes(4)));
    await cache.write('b', CachedMedia(bytes(4)));
    await cache.read('a');
    await cache.write('c', CachedMedia(bytes(4)));
    expect(await cache.read('b'), isNull);
    expect(await cache.read('a'), isNotNull);
    await cache.write('ogromny', CachedMedia(bytes(11)));
    expect(await cache.read('ogromny'), isNull);
    await cache.wipe();
    expect(await cache.read('a'), isNull);
  });
}
