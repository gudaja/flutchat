import 'dart:io';

import 'package:flutchat/src/media/backup_exclusion.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/media/kept_files_io.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_cache_io.dart'
    show DiskMediaCache, appStoragePaths;
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _account = 'anna@https://a.pl';

KeptFile _file(String key, {String id = 'm1'}) =>
    KeptFile(key: key, messageId: id, rid: 'r1', ts: DateTime.utc(2026));

Stream<List<int>> _body(int length, int value) =>
    Stream.value(Uint8List(length)..fillRange(0, length, value));

int _mode(FileSystemEntity entity) => entity.statSync().mode & 0x1ff;

/// Stary układ (przed ARC-10): kopie w `<katalog pamięci konta>/kept`.
Future<Directory> _legacy(Directory accountDir, int count) async {
  final old = DiskMediaCache(accountDir);
  for (var i = 0; i < count; i++) {
    await old.kept.keep(_file('k$i', id: 'm$i'), _body(100 + i, i + 1));
  }
  await old.kept.close();
  return Directory('${accountDir.path}/kept');
}

Future<void> _expectKept(DiskKeptFiles kept, int count) async {
  await kept.load();
  expect(kept.entries, hasLength(count));
  for (var i = 0; i < count; i++) {
    final response = kept.open('k$i')!;
    final bytes = [for (final c in await response.body.toList()) ...c];
    expect(bytes, List.filled(100 + i, i + 1), reason: 'k$i');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('flutchat_kept_place');
  });

  tearDown(() async {
    if (root.existsSync()) await root.delete(recursive: true);
  });

  group('miejsca plików', () {
    test('Android: kopie obok baz kont, pamięć w cache, nic w code_cache', () {
      final paths = appStoragePaths(
        os: 'android',
        environment: const {},
        systemTemp: '/data/user/0/app/code_cache',
        separator: '/',
      );
      expect(paths.kept, '/data/user/0/app/app_flutter/flutchat/kopie');
      expect(paths.cache, '/data/user/0/app/cache/flutchat/media');
      expect(paths.legacyCache, '/data/user/0/app/code_cache/flutchat/media');
    });

    test('iOS: kopie w Documents (bazy kont), pamięć w Library/Caches', () {
      final paths = appStoragePaths(
        os: 'ios',
        environment: const {},
        systemTemp: '/var/mobile/Containers/Data/Application/X/tmp/',
        separator: '/',
      );
      const container = '/var/mobile/Containers/Data/Application/X';
      expect(paths.kept, '$container/Documents/flutchat/kopie');
      expect(paths.cache, '$container/Library/Caches/flutchat/media');
      expect(paths.legacyCache, '$container/tmp/flutchat/media');
    });

    test('macOS: kontener z HOME', () {
      final paths = appStoragePaths(
        os: 'macos',
        environment: const {'HOME': '/Users/u/Library/Containers/app/Data'},
        systemTemp: '/var/folders/x/T',
        separator: '/',
      );
      const home = '/Users/u/Library/Containers/app/Data';
      expect(paths.kept, '$home/Documents/flutchat/kopie');
      expect(paths.cache, '$home/Library/Caches/flutchat/media');
      expect(paths.legacyCache, '/var/folders/x/T/flutchat/media');
    });

    test(
      'Linux: kopie w XDG_DATA_HOME (jak bazy), pamięć w XDG_CACHE_HOME',
      () {
        final xdg = appStoragePaths(
          os: 'linux',
          environment: const {
            'XDG_DATA_HOME': '/x/data',
            'XDG_CACHE_HOME': '/x/cache',
            'HOME': '/h',
          },
          systemTemp: '/tmp',
          separator: '/',
        );
        expect(xdg.kept, '/x/data/flutchat/kopie');
        expect(xdg.cache, '/x/cache/flutchat/media');
        expect(xdg.legacyCache, xdg.cache);
        final home = appStoragePaths(
          os: 'linux',
          environment: const {'HOME': '/h', 'XDG_DATA_HOME': 'wzgledna'},
          systemTemp: '/tmp',
          separator: '/',
        );
        expect(home.kept, '/h/.local/share/flutchat/kopie');
        expect(home.cache, '/h/.cache/flutchat/media');
      },
    );

    test('Windows: kopie w APPDATA (jak bazy), pamięć w LOCALAPPDATA', () {
      final paths = appStoragePaths(
        os: 'windows',
        environment: const {
          'APPDATA': r'C:\U\AppData\Roaming',
          'LOCALAPPDATA': r'C:\U\AppData\Local',
        },
        systemTemp: r'C:\U\AppData\Local\Temp',
        separator: r'\',
      );
      expect(paths.kept, r'C:\U\AppData\Roaming\flutchat\kopie');
      expect(paths.cache, r'C:\U\AppData\Local\flutchat\media');
    });
  });

  test('stare kopie przenoszą się przy pierwszym wczytaniu; prawa 0700; '
      'pamięć podręczna zostaje', () async {
    final name = accountDatabaseName(_account);
    final accountDir = Directory('${root.path}/$name');
    final old = await _legacy(accountDir, 3);
    await DiskMediaCache(accountDir).write('obraz', CachedMedia(Uint8List(5)));

    final cache = openMediaCache(_account, root: root.path) as DiskMediaCache;
    expect(cache.keptDirectory.path, '${root.path}/kept/$name');
    await _expectKept(cache.kept, 3);
    expect(old.existsSync(), isFalse);
    expect(await cache.read('obraz'), isNotNull);
    if (!Platform.isWindows) {
      expect(_mode(cache.keptDirectory), 0x1c0);
      expect(_mode(cache.keptDirectory.parent), 0x1c0);
    }
    // Ponowne otwarcie: nic do przeniesienia, kopie na miejscu.
    await _expectKept(
      (openMediaCache(_account, root: root.path) as DiskMediaCache).kept,
      3,
    );
  });

  test('stary katalog konta w innym miejscu (Android code_cache) znika po '
      'przeniesieniu; wylogowanie usuwa wszystko', () async {
    final legacy = Directory('${root.path}/code_cache/konto');
    await _legacy(legacy, 2);
    File('${legacy.path}/stary.bin').writeAsStringSync('x');
    final cache = DiskMediaCache(
      Directory('${root.path}/cache/konto'),
      keptDirectory: Directory('${root.path}/app_flutter/kopie/konto'),
      legacyDirectory: legacy,
    );
    await _expectKept(cache.kept, 2);
    expect(legacy.existsSync(), isFalse);
    await cache.write('obraz', CachedMedia(Uint8List(5)));

    await cache.wipe();
    expect(Directory('${root.path}/cache/konto').existsSync(), isFalse);
    expect(cache.keptDirectory.existsSync(), isFalse);
  });

  test(
    'wylogowanie bez otwarcia usuwa też nieprzeniesione stare kopie',
    () async {
      final name = accountDatabaseName(_account);
      final old = await _legacy(Directory('${root.path}/$name'), 1);
      await wipeMediaCache(_account, root: root.path);
      expect(old.existsSync(), isFalse);
      expect(Directory('${root.path}/kept/$name').existsSync(), isFalse);
    },
  );

  test(
    'katalog kopii z szerszymi prawami dostaje 0700, kopie zostają',
    () async {
      if (Platform.isWindows) return;
      final cache = DiskMediaCache(
        Directory('${root.path}/cache/konto'),
        keptDirectory: Directory('${root.path}/kopie/konto'),
      );
      await cache.kept.keep(_file('k0', id: 'm0'), _body(100, 1));
      await Process.run('chmod', ['755', '${root.path}/kopie']);
      await Process.run('chmod', ['755', '${root.path}/kopie/konto']);
      final again = DiskMediaCache(
        Directory('${root.path}/cache/konto'),
        keptDirectory: Directory('${root.path}/kopie/konto'),
      );
      await again.kept.keep(_file('k1', id: 'm2'), _body(101, 2));
      await _expectKept(again.kept, 2);
      expect(_mode(Directory('${root.path}/kopie')), 0x1c0);
      expect(_mode(Directory('${root.path}/kopie/konto')), 0x1c0);
    },
  );

  test(
    'katalog nadrzędny kopii trafia raz do wykluczenia z kopii zapasowej',
    () async {
      final reported = <String>[];
      final cache = DiskMediaCache(
        Directory('${root.path}/cache/konto'),
        keptDirectory: Directory('${root.path}/kopie/konto'),
        onKeptRoot: reported.add,
      );
      await cache.kept.keep(_file('k0', id: 'm0'), _body(10, 1));
      await cache.kept.keep(_file('k1', id: 'm2'), _body(10, 1));
      expect(reported, ['${root.path}/kopie']);
    },
  );

  test('wykluczenie z kopii zapasowej: kanał tylko na iOS i macOS', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(backupChannel, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(backupChannel, null),
    );
    await excludeFromBackup('/k', apple: false);
    expect(calls, isEmpty);
    await excludeFromBackup('/k', apple: true);
    expect(calls.single.method, 'exclude');
    expect(calls.single.arguments, {'path': '/k'});
  });

  group('przerwane przenoszenie niczego nie gubi', () {
    Future<void> interruptEverywhere(Directory base) async {
      var step = 0;
      while (true) {
        final from = await _legacy(Directory('${base.path}/old$step'), 3);
        final to = Directory('${root.path}/new$step');
        bool prepare() {
          to.createSync(recursive: true);
          return true;
        }

        var seen = 0;
        var interrupted = false;
        try {
          await moveKeptFiles(
            from,
            to,
            prepare: prepare,
            onStep: (_) {
              if (seen++ == step) throw const _Interrupted();
            },
          );
        } on _Interrupted {
          interrupted = true;
        }
        await moveKeptFiles(from, to, prepare: prepare);
        expect(from.existsSync(), isFalse);
        await _expectKept(
          DiskMediaCache(
            Directory('${root.path}/cache$step'),
            keptDirectory: to,
          ).kept,
          3,
        );
        if (!interrupted) break;
        step++;
      }
      expect(step, greaterThan(6));
    }

    test('ten sam system plików (przemianowanie)', () async {
      await interruptEverywhere(root);
    });

    test('inny system plików (kopia)', () async {
      final shm = Directory('/dev/shm');
      if (!Platform.isLinux || !shm.existsSync()) return;
      final other = await shm.createTemp('flutchat_kept_other');
      addTearDown(() => other.delete(recursive: true));
      // Upewnienie się, że to naprawdę inny system plików.
      final probe = File('${other.path}/probe')..writeAsStringSync('x');
      try {
        probe.renameSync('${root.path}/probe');
        File('${root.path}/probe').deleteSync();
        markTestSkipped('/dev/shm i katalog tymczasowy to ten sam system');
        return;
      } on FileSystemException {
        probe.deleteSync();
      }
      await interruptEverywhere(other);
    });
  });
}

final class _Interrupted implements Exception {
  const _Interrupted();
}
