import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutchat/src/preview/archive/archive_listing.dart';
import 'package:flutchat/src/preview/archive/archive_names.dart';
import 'package:flutchat/src/preview/archive/archive_preview.dart';
import 'package:flutchat/src/preview/document/document_preview.dart';
import 'package:flutchat/src/preview/model/model_preview.dart';
import 'package:flutchat/src/preview/presentation/presentation_preview.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/table/table_preview.dart';
import 'package:flutter_test/flutter_test.dart';

import 'archive_fixtures.dart';

/// Drzewo jako wcięte wiersze `nazwa [rozmiar] (flagi)` w kolejności widoku.
List<String> tree(ArchiveListing l) {
  final out = <String>[];
  final stack = <(int, int)>[(0, 0)];
  while (stack.isNotEmpty) {
    final (node, i) = stack.removeLast();
    if (i >= l.childCount(node)) continue;
    stack.add((node, i + 1));
    final c = l.child(node, i);
    final f = l.flags[c];
    final marks = [
      if (f & ArchiveFlag.encrypted != 0) 'zaszyfrowany',
      if (f & ArchiveFlag.unsafe != 0) 'podejrzany',
      if (f & ArchiveFlag.link != 0) 'dowiązanie',
    ];
    out.add(
      '${'  ' * (l.depths[c] - 1)}${visibleName(l.names[c])}'
      '${l.isFolder(c) ? '/ ${l.fileCounts[c]}' : ''} ${l.sizes[c].round()}'
      '${marks.isEmpty ? '' : ' (${marks.join(', ')})'}',
    );
    if (l.isFolder(c)) stack.add((c, 0));
  }
  return out;
}

void main() {
  group('zip', () {
    test(
      'drzewo folderów, rozmiary, liczba plików, daty, foldery bez wpisu',
      () {
        final l = readArchive(
          zipListingOf([
            const TestZipEntry('src/', external: 0x41ED0000),
            const TestZipEntry('src/main.dart', size: 1200),
            const TestZipEntry('src/lib/util.dart', size: 300),
            const TestZipEntry('README.md', size: 50),
            const TestZipEntry('assets/a.png', size: 4000),
            const TestZipEntry('Zeta.txt', size: 1),
          ]),
          ArchiveKind.zip,
        );
        expect(l.problem, isNull);
        expect(tree(l), [
          'assets/ 1 4000',
          '  a.png 4000',
          'src/ 2 1500',
          '  lib/ 1 300',
          '    util.dart 300',
          '  main.dart 1200',
          'README.md 50',
          'Zeta.txt 1',
        ]);
        expect(l.fileCount, 5);
        expect(l.totalSize, 5551);
        expect(l.folderCount, 3);
        final readme = l.names.indexOf('README.md');
        final date = DateTime.fromMillisecondsSinceEpoch(
          l.times[readme].round(),
        );
        expect((date.year, date.month, date.day, date.hour), (2025, 1, 1, 12));
        expect(
          l.flags[l.names.indexOf('lib')] & ArchiveFlag.implicit,
          isNonZero,
        );
        expect(l.flags[l.names.indexOf('src')] & ArchiveFlag.implicit, 0);
      },
    );

    test(
      'nazwy: UTF-8 ze znacznikiem, CP437, UTF-8 bez znacznika, pole Unicode',
      () {
        // „é” w CP437 to 0x82, „ł” nie istnieje (pole Unicode podaje właściwą nazwę).
        final cp437 = [0x63, 0x61, 0x66, 0x82, 0x2E, 0x74, 0x78, 0x74];
        final legacy = latin1.encode('zle.txt');
        final l = readArchive(
          zipListingOf([
            const TestZipEntry('zażółć.txt'),
            TestZipEntry('', rawName: cp437, flags: 0),
            TestZipEntry('', rawName: utf8.encode('gęś.txt'), flags: 0),
            TestZipEntry(
              '',
              rawName: legacy,
              flags: 0,
              extra: unicodePathExtra(legacy, 'źle.txt'),
            ),
            TestZipEntry(
              '',
              rawName: latin1.encode('stare.txt'),
              flags: 0,
              extra: unicodePathExtra(
                latin1.encode('inne.txt'),
                'pominięte.txt',
              ),
            ),
          ]),
          ArchiveKind.zip,
        );
        expect(l.names.skip(1), [
          'zażółć.txt',
          'café.txt',
          'gęś.txt',
          'źle.txt',
          'stare.txt',
        ]);
      },
    );

    test('tablica CP437 zgodna z dekoderem Pythona', () {
      final python = Process.runSync('python3', [
        '-I',
        '-c',
        'import sys; sys.stdout.write(bytes(range(128,256)).decode("cp437"))',
      ], stdoutEncoding: utf8);
      if (python.exitCode != 0) {
        markTestSkipped('brak python3');
        return;
      }
      expect(
        cp437Decode(Uint8List.fromList([for (var i = 128; i < 256; i++) i])),
        python.stdout,
      );
    });

    test('stare nazwy w CP852 (polski Windows, 7-Zip): przy cp852 po polsku', () {
      // „Zażółć gęślą jaźń.txt” i „ŁÓDŹ/Świnoujście.txt” w CP852 bez znacznika UTF-8
      // (bajty z Pythona: str.encode('cp852')), obok „Müller.txt”, który w CP437
      // wygląda tak samo.
      const names = [
        [
          0x5A, 0x61, 0xBE, 0xA2, 0x88, 0x86, 0x20, 0x67, 0xA9, 0x98, 0x6C, //
          0xA5, 0x20, 0x6A, 0x61, 0xAB, 0xE4, 0x2E, 0x74, 0x78, 0x74,
        ],
        [
          0x9D, 0xE0, 0x44, 0x8D, 0x2F, 0x97, 0x77, 0x69, 0x6E, 0x6F, 0x75, //
          0x6A, 0x98, 0x63, 0x69, 0x65, 0x2E, 0x74, 0x78, 0x74,
        ],
        [0x4D, 0x81, 0x6C, 0x6C, 0x65, 0x72, 0x2E, 0x74, 0x78, 0x74],
      ];
      final zip = zipListingOf([
        for (final raw in names)
          TestZipEntry('', rawName: raw, flags: 0, madeBy: 0),
      ]);
      expect(tree(readArchive(zip, ArchiveKind.zip, cp852: true)), [
        'ŁÓDŹ/ 1 0',
        '  Świnoujście.txt 0',
        'Müller.txt 0',
        'Zażółć gęślą jaźń.txt 0',
      ]);
      // Bez polskiego interfejsu jak dotąd CP437 (unzip -l w innym języku też).
      expect(readArchive(zip, ArchiveKind.zip).names, contains('Müller.txt'));
      expect(
        readArchive(zip, ArchiveKind.zip).names,
        isNot(contains('Zażółć gęślą jaźń.txt')),
      );
    });

    test('tablica CP852 zgodna z dekoderem Pythona', () {
      final python = Process.runSync('python3', [
        '-I',
        '-c',
        'import sys; sys.stdout.write(bytes(range(128,256)).decode("cp852"))',
      ], stdoutEncoding: utf8);
      if (python.exitCode != 0) {
        markTestSkipped('brak python3');
        return;
      }
      expect(
        cp852Decode(Uint8List.fromList([for (var i = 128; i < 256; i++) i])),
        python.stdout,
      );
    });

    test('wpisy zaszyfrowane (ZipCrypto i AES): kłódka i uwaga', () {
      final l = readArchive(
        zipListingOf([
          const TestZipEntry('tajne.txt', flags: 0x801, size: 10),
          const TestZipEntry('aes.txt', method: 99, size: 10),
          const TestZipEntry('jawne.txt', size: 10),
        ]),
        ArchiveKind.zip,
      );
      expect(tree(l), [
        'aes.txt 10 (zaszyfrowany)',
        'jawne.txt 10',
        'tajne.txt 10 (zaszyfrowany)',
      ]);
      expect(l.notices, contains(ArchiveNotice.encrypted));
    });

    test('zip64: liczba wpisów i rozmiar ponad 4 GB', () {
      final l = readArchive(
        zipListingOf([
          const TestZipEntry('duży.bin', size: 6 << 30, zip64Size: true),
          const TestZipEntry('mały.txt', size: 5),
        ], zip64: true),
        ArchiveKind.zip,
      );
      expect(tree(l), ['duży.bin ${6 << 30}', 'mały.txt 5']);
      expect(l.totalSize, (6 << 30) + 5);
    });

    test('bomba zip: rozmiary z nagłówków, nic nie jest rozpakowywane', () {
      final l = readArchive(
        zipListingOf([
          for (var i = 0; i < 16; i++)
            TestZipEntry('warstwa$i.zip', size: 4 << 30, zip64Size: true),
        ], zip64: true),
        ArchiveKind.zip,
      );
      expect(l.fileCount, 16);
      expect(l.totalSize, 16 * (4 << 30));
    });

    test('początek doklejony (samorozpakowujące się) i dowiązanie', () {
      final l = readArchive(
        zipListingOf([
          const TestZipEntry('a.txt', size: 3),
          const TestZipEntry('link', external: 0xA1FF0000),
        ], prefix: List.filled(1000, 0x4D)),
        ArchiveKind.zip,
      );
      expect(tree(l), ['a.txt 3', 'link 0 (dowiązanie)']);
    });

    test(
      'sklejone: zip i zip64 za innym archiwum, spis ostatniego (jak unzip)',
      () {
        final first = zipListingOf([
          const TestZipEntry('pierwszy.txt', size: 1),
        ]);
        for (final zip64 in [false, true]) {
          final second = zipListingOf([
            const TestZipEntry('drugi/a.txt', size: 2),
            const TestZipEntry('drugi/b.txt', size: 3),
          ], zip64: zip64);
          final l = readArchive(
            Uint8List.fromList([...first, ...second]),
            ArchiveKind.zip,
          );
          expect(l.problem, isNull, reason: 'zip64: $zip64');
          expect(tree(l), [
            'drugi/ 2 5',
            '  a.txt 2',
            '  b.txt 3',
          ], reason: 'zip64: $zip64');
        }
      },
    );

    test('uszkodzone, ucięte, losowe, wieloczęściowe', () {
      final good = zipListingOf([
        for (var i = 0; i < 50; i++) TestZipEntry('plik$i.txt', size: i),
      ]);
      final random = Random(3);
      expect(
        readArchive(
          Uint8List.fromList([
            for (var i = 0; i < 5000; i++) random.nextInt(256),
          ]),
          ArchiveKind.zip,
        ).problem,
        ArchiveProblem.corrupted,
      );
      // Ucięty koniec: bez końca katalogu nie ma spisu.
      expect(
        readArchive(
          Uint8List.sublistView(good, 0, good.length - 30),
          ArchiveKind.zip,
        ).problem,
        ArchiveProblem.corrupted,
      );
      // Katalog uszkodzony w środku: spis do miejsca uszkodzenia.
      final broken = Uint8List.fromList(good);
      final cut = _nth(broken, [0x50, 0x4B, 0x01, 0x02], 10);
      broken[cut] = 0;
      final partial = readArchive(broken, ArchiveKind.zip);
      expect(partial.problem, isNull);
      expect(partial.fileCount, 10);
      expect(partial.notices, contains(ArchiveNotice.truncated));
      expect(
        readArchive(
          zipListingOf([const TestZipEntry('a')], disk: 1),
          ArchiveKind.zip,
        ).problem,
        ArchiveProblem.multipart,
      );
    });

    test('prawdziwy zip z kodera archive (deflate i bez kompresji)', () {
      final archive = Archive()
        ..add(ArchiveFile.bytes('dir/a.txt', utf8.encode('a' * 1000)))
        ..add(ArchiveFile.bytes('b.txt', utf8.encode('bbb')));
      final l = readArchive(
        Uint8List.fromList(ZipEncoder().encode(archive)),
        ArchiveKind.zip,
      );
      expect(tree(l), ['dir/ 1 1000', '  a.txt 1000', 'b.txt 3']);
    });
  });

  group('nazwy niezaufane', () {
    test(
      '../, ścieżki bezwzględne, znaki sterujące i kierunku pokazane jawnie',
      () {
        final l = readArchive(
          zipListingOf([
            const TestZipEntry('../../etc/cron.d/zle'),
            const TestZipEntry('/etc/passwd'),
            const TestZipEntry(r'C:\Windows\zle.dll'),
            const TestZipEntry(r'..\..\autoexec.bat'),
            const TestZipEntry('faktura\u202Efdp.exe'),
            const TestZipEntry('dzwonek\u0007\u001B[31m.txt'),
            const TestZipEntry('zwykły.txt'),
          ]),
          ArchiveKind.zip,
        );
        expect(tree(l), [
          '../ 1 0 (podejrzany)',
          '  ../ 1 0 (podejrzany)',
          '    etc/ 1 0',
          '      cron.d/ 1 0',
          '        zle 0',
          '// 1 0 (podejrzany)',
          '  etc/ 1 0',
          '    passwd 0',
          'C:/ 1 0 (podejrzany)',
          r'  \Windows\zle.dll 0 (podejrzany)',
          r'..\..\autoexec.bat 0 (podejrzany)',
          'dzwonek␇␛[31m.txt 0 (podejrzany)',
          'faktura⟨U+202E⟩fdp.exe 0 (podejrzany)',
          'zwykły.txt 0',
        ]);
        expect(l.notices, contains(ArchiveNotice.unsafeNames));
      },
    );

    test('nazwa widoczna nie zawiera znaków sterujących ani kierunku', () {
      const hostile = 'a\u0000b\u007F\u0085\u200F\u2066\uFEFFc';
      final shown = visibleName(hostile);
      expect(shown, 'a␀b␡⟨U+0085⟩⟨U+200F⟩⟨U+2066⟩⟨U+FEFF⟩c');
      for (final r in shown.runes) {
        expect(r >= 0x20 && (r < 0x7F || r > 0x9F), isTrue);
        expect(r < 0x2066 || r > 0x2069, isTrue);
      }
    });
  });

  group('daty graniczne', () {
    test(
      'zip: czas uniksowy sprzed 1970 i po 2038 (32 bity, z datą MS-DOS)',
      () {
        List<int> ut(int seconds) => zipExtra(0x5455, [
          1,
          ...(ByteData(4)..setUint32(0, seconds & 0xFFFFFFFF, Endian.little))
              .buffer
              .asUint8List(),
        ]);
        final old = DateTime.utc(1960, 6, 1, 12).millisecondsSinceEpoch ~/ 1000;
        final future =
            DateTime.utc(2050, 3, 1, 10).millisecondsSinceEpoch ~/ 1000;
        final l = readArchive(
          zipListingOf([
            // Info-ZIP: data MS-DOS nie sięga przed 1980, więc jest 1980-01-01.
            TestZipEntry(
              'stary.txt',
              dosDate: 0x0021,
              dosTime: 0,
              extra: ut(old),
            ),
            TestZipEntry(
              'przyszły.txt',
              dosDate: ((2050 - 1980) << 9) | (3 << 5) | 1,
              dosTime: 10 << 11,
              extra: ut(future),
            ),
            TestZipEntry('bez_dos.txt', dosDate: 0, dosTime: 0, extra: ut(old)),
          ]),
          ArchiveKind.zip,
        );
        DateTime at(String name) => DateTime.fromMillisecondsSinceEpoch(
          l.times[l.names.indexOf(name)].round(),
          isUtc: true,
        );
        expect(at('stary.txt'), DateTime.utc(1960, 6, 1, 12));
        expect(at('przyszły.txt'), DateTime.utc(2050, 3, 1, 10));
        expect(at('bez_dos.txt'), DateTime.utc(1960, 6, 1, 12));
      },
    );

    test('tar: czas ujemny binarnie (GNU) i czas spoza zakresu dat (pax)', () {
      final negative = tarHeader('stary.txt', ustar: false);
      // -302443200 s (1960-06-01 12:00 UTC) w 12 bajtach kodu uzupełnień do dwóch.
      final value = BigInt.from(-302443200).toUnsigned(96);
      for (var i = 0; i < 12; i++) {
        negative[136 + i] = ((value >> (8 * (11 - i))) & BigInt.from(0xFF))
            .toInt();
      }
      _resum(negative);
      final b = BytesBuilder()..add(negative);
      for (final (name, mtime) in [
        ('daleko.txt', '10000000000000'),
        ('nieskończoność.txt', 'Infinity'),
      ]) {
        final pax = utf8.encode(paxRecord('mtime', mtime));
        b
          ..add(tarHeader('PaxHeader', type: 0x78, size: pax.length))
          ..add(tarData(pax))
          ..add(tarHeader(name));
      }
      b.add(Uint8List(1024));
      final l = readArchive(b.toBytes(), ArchiveKind.tar);
      double at(String name) => l.times[l.names.indexOf(name)];
      expect(
        at('stary.txt'),
        DateTime.utc(1960, 6, 1, 12).millisecondsSinceEpoch,
      );
      expect(at('daleko.txt').isNaN, isTrue);
      expect(at('nieskończoność.txt').isNaN, isTrue);
    });
  });

  group('tar', () {
    test('czas zero to brak daty, inny czas w milisekundach', () {
      final tar =
          (BytesBuilder()
                ..add(tarHeader('bez_daty.txt', mtime: 0))
                ..add(tarHeader('z_datą.txt', mtime: 1700000000))
                ..add(Uint8List(1024)))
              .toBytes();
      final l = readArchive(tar, ArchiveKind.tar);
      final byName = {
        for (var n = 1; n < l.length; n++) l.names[n]: l.times[n],
      };
      expect(byName['bez_daty.txt']!.isNaN, isTrue);
      expect(byName['z_datą.txt'], 1700000000000);
    });

    test(
      'ustar z przedrostkiem, GNU długa nazwa, pax, foldery, dowiązania',
      () {
        final long = '${'długi_katalog/' * 12}plik.txt';
        final pax = utf8.encode(
          paxRecord('path', 'pax/ścieżka z pax.txt') +
              paxRecord('size', '123456') +
              paxRecord('mtime', '1700000000.5'),
        );
        final b = BytesBuilder()
          ..add(tarHeader('dir/', type: 0x35))
          ..add(tarHeader('a.txt', size: 5, prefix: 'dir'))
          ..add(tarData(utf8.encode('hello')))
          ..add(
            tarHeader(
              '././@LongLink',
              type: 0x4C,
              size: utf8.encode(long).length + 1,
              ustar: false,
            ),
          )
          ..add(tarData([...utf8.encode(long), 0]))
          ..add(tarHeader('ucięta', size: 3, ustar: false))
          ..add(tarData([1, 2, 3]))
          ..add(tarHeader('PaxHeader', type: 0x78, size: pax.length))
          ..add(tarData(pax))
          ..add(tarHeader('krótka'))
          ..add(tarData(List.filled(123456, 0)))
          ..add(tarHeader('link', type: 0x32, link: 'a.txt'))
          ..add(tarHeader('fifo', type: 0x36))
          ..add(Uint8List(1024));
        final l = readArchive(b.toBytes(), ArchiveKind.tar);
        expect(l.problem, isNull);
        expect(l.notices, isEmpty);
        final names = tree(l);
        expect(names.first, 'dir/ 1 5');
        expect(names, contains('  a.txt 5'));
        expect(names, contains('${'  ' * 12}plik.txt 3'));
        expect(names, contains('  ścieżka z pax.txt 123456'));
        expect(names, contains('link 0 (dowiązanie)'));
        final pAx = l.names.indexOf('ścieżka z pax.txt');
        expect(l.times[pAx], 1700000000500);
      },
    );

    test(
      'ucięty tar: spis do miejsca uszkodzenia; losowe bajty: uszkodzony',
      () {
        final b = BytesBuilder()
          ..add(tarHeader('a.txt', size: 3))
          ..add(tarData([1, 2, 3]))
          ..add(tarHeader('b.txt', size: 5000));
        final l = readArchive(
          Uint8List.fromList([...b.toBytes(), ...List.filled(100, 7)]),
          ArchiveKind.tar,
        );
        expect(l.names.skip(1), ['a.txt', 'b.txt']);
        expect(l.notices, contains(ArchiveNotice.truncated));
        final random = Random(5);
        expect(
          readArchive(
            Uint8List.fromList([
              for (var i = 0; i < 2048; i++) random.nextInt(256),
            ]),
            ArchiveKind.tar,
          ).problem,
          ArchiveProblem.corrupted,
        );
      },
    );
  });

  group('gz i tar.gz', () {
    Uint8List tarOf(Map<String, int> files) {
      final b = BytesBuilder();
      files.forEach((name, size) {
        b
          ..add(tarHeader(name, size: size))
          ..add(tarData(List.filled(size, 0x61)));
      });
      b.add(Uint8List(1024));
      return b.toBytes();
    }

    test('tar.gz strumieniem; tar w pliku .gz rozpoznany po treści', () {
      final gz = Uint8List.fromList(
        const GZipEncoder().encode(tarOf({'a/b.txt': 700, 'c.txt': 2})),
      );
      final l = readArchive(gz, ArchiveKind.tarGz);
      expect(l.kind, ArchiveKind.tarGz);
      expect(tree(l), ['a/ 1 700', '  b.txt 700', 'c.txt 2']);
      final asGz = readArchive(gz, ArchiveKind.gz, fileName: 'kopia.gz');
      expect(asGz.kind, ArchiveKind.tarGz);
      expect(asGz.fileCount, 2);
    });

    test(
      'sam gz: nazwa z nagłówka, rozmiar z końca, data; bez nazwy z pliku',
      () {
        final data = utf8.encode('x' * 12345);
        final named = gzipOf(data, name: 'raport.csv', mtime: 1700000000);
        final l = readArchive(named, ArchiveKind.gz, fileName: 'raport.csv.gz');
        expect(l.kind, ArchiveKind.gz);
        expect(tree(l), ['raport.csv 12345']);
        expect(l.times[1], 1700000000000);
        // Nazwa w ISO-8859-1 (niepoprawny UTF-8) zostaje w ISO-8859-1.
        expect(
          readArchive(gzipOf(data, name: 'café.txt'), ArchiveKind.gz).names[1],
          'café.txt',
        );
        final anonymous = gzipOf(data);
        expect(
          readArchive(
            anonymous,
            ArchiveKind.gz,
            fileName: 'dane.json.gz',
          ).names[1],
          'dane.json',
        );
        // Nazwa z nagłówka jest niezaufana jak każda inna.
        final hostile = gzipOf(data, name: '../../.bashrc');
        expect(
          tree(readArchive(hostile, ArchiveKind.gz))[0],
          '../ 1 12345 (podejrzany)',
        );
      },
    );

    test(
      'bomba gz: sam gz nie jest rozpakowywany, tar.gz zatrzymany na limicie',
      () {
        // 64 MB zer to około 64 KB po spakowaniu.
        final zeros = Uint8List(64 << 20);
        final bomb = gzipOf(zeros, name: 'zera.bin');
        final watch = Stopwatch()..start();
        final l = readArchive(bomb, ArchiveKind.gz);
        expect(tree(l), ['zera.bin ${64 << 20}']);
        expect(watch.elapsedMilliseconds, lessThan(2000));

        final saved = ArchiveLimits.unpacked;
        ArchiveLimits.unpacked = 1 << 20;
        addTearDown(() => ArchiveLimits.unpacked = saved);
        final tgz = Uint8List.fromList(
          const GZipEncoder().encode(
            tarOf({'pierwszy.txt': 10, 'duży.bin': 4 << 20, 'za.txt': 1}),
          ),
        );
        final limited = readArchive(tgz, ArchiveKind.tarGz);
        expect(limited.names, contains('pierwszy.txt'));
        expect(limited.names, isNot(contains('za.txt')));
        expect(limited.notices, contains(ArchiveNotice.unpackLimit));
      },
    );

    test('uszkodzony gz', () {
      expect(
        readArchive(
          Uint8List.fromList([0x1F, 0x8B, 8, 0, 1, 2]),
          ArchiveKind.gz,
        ).problem,
        ArchiveProblem.corrupted,
      );
    });
  });

  group('pliki trudne', () {
    test('folder w folderze 10 000 razy: bez rekurencji', () {
      final path = '${'f/' * 10000}koniec.txt';
      final l = readArchive(
        zipListingOf([TestZipEntry(path, size: 9)]),
        ArchiveKind.zip,
      );
      expect(l.length, 10002);
      expect(l.depths[l.length - 1], 10001);
      expect(l.sizes[1], 9);
      final all = Uint8List(l.length)..fillRange(0, l.length, 1);
      expect(archiveVisibleRows(l, all), hasLength(10001));
    });

    test('nazwy pax po megabajcie: spis do limitu węzłów, bez gigabajtów', () {
      final b = BytesBuilder();
      for (var k = 0; k < 12; k++) {
        // Ścieżka 1 MB z 500 tys. części; każdy wpis w innym folderze.
        final pax = utf8.encode(paxRecord('path', 'w$k/${'ab/' * 333000}plik'));
        b
          ..add(tarHeader('PaxHeader', type: 0x78, size: pax.length))
          ..add(tarData(pax))
          ..add(tarHeader('zastępcza'));
      }
      b
        ..add(tarHeader('ostatni.txt'))
        ..add(Uint8List(1024));
      final watch = Stopwatch()..start();
      final l = readArchive(b.toBytes(), ArchiveKind.tar);
      watch.stop();
      expect(l.problem, isNull);
      // Przed poprawką 4 mln folderów (ponad gigabajt pamięci), a przy 2000 takich
      // wpisach z tar.gz ponad 4 GB.
      expect(l.length, lessThanOrEqualTo(1400000));
      expect(l.notices, contains(ArchiveNotice.tooManyEntries));
      expect(l.entryCount, lessThan(13));
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('milion wpisów: spis do limitu z uwagą', () {
      final entries = [
        for (var i = 0; i < 1000000; i++)
          TestZipEntry('d${i % 1000}/p$i', size: 1),
      ];
      final bytes = zipListingOf(entries, zip64: true);
      final watch = Stopwatch()..start();
      final l = readArchive(bytes, ArchiveKind.zip);
      watch.stop();
      expect(l.entryCount, maxArchiveEntries);
      expect(l.declaredEntries, 1000000);
      expect(l.notices, contains(ArchiveNotice.tooManyEntries));
      // Pomiar do raportu.
      // ignore: avoid_print
      print(
        'zip 1 000 000 wpisów (${bytes.length >> 20} MB): '
        '${watch.elapsedMilliseconds} ms do $maxArchiveEntries',
      );
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('liczba wpisów zapisana modulo 65 536 (bez zip64): decyduje rozmiar katalogu', () {
      final l = readArchive(
        zipListingOf([
          for (var i = 0; i < 70000; i++) TestZipEntry('p$i', size: 1),
        ]),
        ArchiveKind.zip,
      );
      expect(l.fileCount, 70000);
      expect(l.notices, isEmpty);
    });

    test('kroki oddają wątek przy dużym spisie', () {
      final bytes = zipListingOf([
        for (var i = 0; i < 20000; i++) TestZipEntry('p$i', size: 1),
      ]);
      var nulls = 0;
      for (final step in archiveSteps(bytes, ArchiveKind.zip)) {
        if (step == null) nulls++;
      }
      expect(nulls, greaterThan(3));
    });
  });

  group('rozpoznawanie', () {
    test('formaty, które są zipem, zachowują swoje podglądy', () {
      for (final (name, type) in [
        ('a.docx', DocumentPreviewFormat),
        ('a.odt', DocumentPreviewFormat),
        ('a.epub', DocumentPreviewFormat),
        ('a.xlsx', TablePreviewFormat),
        ('a.ods', TablePreviewFormat),
        ('a.3mf', ModelPreviewFormat),
        ('a.pptx', PresentationPreviewFormat),
        ('a.odp', PresentationPreviewFormat),
      ]) {
        expect(
          previewFormatFor(name, 'application/zip').runtimeType,
          type,
          reason: name,
        );
      }
    });

    test('archiwa ze spisem i te bez podglądu', () {
      for (final name in [
        'a.zip',
        'a.jar',
        'a.apk',
        'a.tar',
        'a.tgz',
        'a.tar.gz',
        'a.gz',
      ]) {
        expect(
          previewFormatFor(name, null),
          isA<ArchivePreviewFormat>(),
          reason: name,
        );
      }
      expect(
        previewFormatFor('plik', 'application/zip'),
        isA<ArchivePreviewFormat>(),
      );
      for (final name in [
        'a.7z',
        'a.rar',
        'a.bz2',
        'a.xz',
        'a.tar.xz',
        'a.tar.bz2',
      ]) {
        expect(
          previewFormatFor(name, 'application/octet-stream'),
          isNull,
          reason: name,
        );
      }
      expect(archiveKindFor('gz', null, 'x.tar.gz'), ArchiveKind.tarGz);
      expect(archiveKindFor('gz', null, 'x.log.gz'), ArchiveKind.gz);
    });
  });

  group('zgodność z poleceniami zip i tar', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('f52-archive-'));
    tearDown(() => dir.deleteSync(recursive: true));

    bool has(String tool) =>
        Process.runSync('sh', ['-c', 'command -v $tool']).exitCode == 0;

    void files() {
      File('${dir.path}/src/zażółć gęślą.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('a' * 1000);
      File('${dir.path}/src/sub/b.bin').createSync(recursive: true);
      File('${dir.path}/src/sub/b.bin').writeAsBytesSync(List.filled(70000, 1));
      File('${dir.path}/src/${'d' * 120}/długa nazwa ${'x' * 120}.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('c');
    }

    test('zip (Info-ZIP)', () {
      if (!has('zip')) {
        markTestSkipped('brak polecenia zip');
        return;
      }
      files();
      final r = Process.runSync('zip', [
        '-qr',
        'a.zip',
        'src',
      ], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      final l = readArchive(
        File('${dir.path}/a.zip').readAsBytesSync(),
        ArchiveKind.zip,
      );
      expect(l.fileCount, 3);
      expect(l.totalSize, 71001);
      expect(l.names, contains('zażółć gęślą.txt'));
      expect(l.names, contains('długa nazwa ${'x' * 120}.txt'));

      // Hasło (ZipCrypto) i dowiązanie zapisane jako dowiązanie (-y).
      Link('${dir.path}/src/skrót').createSync('zażółć gęślą.txt');
      final e = Process.runSync('zip', [
        '-qry',
        '-P',
        'próba',
        'e.zip',
        'src/sub',
        'src/skrót',
      ], workingDirectory: dir.path);
      expect(e.exitCode, 0, reason: '${e.stderr}');
      final locked = readArchive(
        File('${dir.path}/e.zip').readAsBytesSync(),
        ArchiveKind.zip,
      );
      int node(String name) => locked.names.indexOf(name);
      expect(locked.notices, contains(ArchiveNotice.encrypted));
      expect(locked.flags[node('b.bin')] & ArchiveFlag.encrypted, isNonZero);
      expect(locked.flags[node('skrót')] & ArchiveFlag.link, isNonZero);
    });

    test('tar (GNU, pax) i tar.gz', () {
      if (!has('tar')) {
        markTestSkipped('brak polecenia tar');
        return;
      }
      files();
      for (final (format, file, flag) in [
        ('gnu', 'a.tar', 'cf'),
        ('pax', 'b.tar', 'cf'),
        ('ustar', 'c.tgz', 'czf'),
      ]) {
        final args = ['--format=$format', '-$flag', file, 'src'];
        if (format == 'ustar') {
          // Długich nazw ustar nie zapisze: tylko krótkie pliki.
          args[args.length - 1] = 'src/sub';
        }
        final r = Process.runSync('tar', args, workingDirectory: dir.path);
        expect(r.exitCode, 0, reason: '$format: ${r.stderr}');
        final bytes = File('${dir.path}/$file').readAsBytesSync();
        final l = readArchive(
          bytes,
          file.endsWith('.tgz') ? ArchiveKind.tarGz : ArchiveKind.tar,
        );
        expect(l.problem, isNull, reason: format);
        expect(l.notices, isEmpty, reason: format);
        if (format == 'ustar') {
          expect(l.fileCount, 1);
          expect(l.totalSize, 70000);
        } else {
          expect(l.fileCount, 3, reason: format);
          expect(l.totalSize, 71001, reason: format);
          expect(
            l.names,
            contains('długa nazwa ${'x' * 120}.txt'),
            reason: format,
          );
          expect(l.names, contains('zażółć gęślą.txt'), reason: format);
        }
      }
    });

    test('gzip: nazwa z polskimi znakami w nagłówku', () {
      if (!has('gzip')) {
        markTestSkipped('brak polecenia gzip');
        return;
      }
      File('${dir.path}/Łódź gęślą.txt').writeAsStringSync('treść');
      final r = Process.runSync('gzip', [
        '-k',
        'Łódź gęślą.txt',
      ], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      final l = readArchive(
        File('${dir.path}/Łódź gęślą.txt.gz').readAsBytesSync(),
        ArchiveKind.gz,
        fileName: 'inna.gz',
      );
      expect(tree(l), ['Łódź gęślą.txt 7']);
      expect(l.notices, isEmpty);
    });

    test('daty sprzed 1970 i po 2038: zip i tar GNU', () {
      if (!has('zip') || !has('tar')) {
        markTestSkipped('brak polecenia zip albo tar');
        return;
      }
      final dates = {
        'stary.txt': DateTime.utc(1960, 6, 1, 12),
        'przyszły.txt': DateTime.utc(2050, 3, 1, 10),
      };
      dates.forEach((name, date) {
        File('${dir.path}/d/$name')
          ..createSync(recursive: true)
          ..setLastModifiedSync(date);
      });
      for (final (command, args, kind) in [
        ('zip', ['-qr', 'd.zip', 'd'], ArchiveKind.zip),
        ('tar', ['--format=gnu', '-cf', 'd.tar', 'd'], ArchiveKind.tar),
      ]) {
        final r = Process.runSync(command, args, workingDirectory: dir.path);
        expect(r.exitCode, 0, reason: '$command: ${r.stderr}');
        final l = readArchive(
          File('${dir.path}/${args[args.length - 2]}').readAsBytesSync(),
          kind,
        );
        dates.forEach((name, date) {
          expect(
            l.times[l.names.indexOf(name)],
            date.millisecondsSinceEpoch,
            reason: '$command $name',
          );
        });
      }
    });

    test('plik rzadki (tar -S, GNU i pax): prawdziwa nazwa i rozmiar, reszta spisu', () {
      if (!has('tar')) {
        markTestSkipped('brak polecenia tar');
        return;
      }
      // 100 MB z siedmioma fragmentami danych: mapa GNU nie mieści się w nagłówku.
      final sparse = File('${dir.path}/src/rzadki.img')
        ..createSync(recursive: true);
      final raf = sparse.openSync(mode: FileMode.write);
      for (var k = 0; k < 7; k++) {
        raf
          ..setPositionSync(k * (8 << 20))
          ..writeFromSync(List.filled(4096, 7));
      }
      raf
        ..truncateSync(100 << 20)
        ..closeSync();
      File('${dir.path}/src/po.txt').writeAsStringSync('po');
      for (final format in ['gnu', 'posix']) {
        final r = Process.runSync('tar', [
          '--format=$format',
          '-S',
          '-cf',
          '$format.tar',
          'src/rzadki.img',
          'src/po.txt',
        ], workingDirectory: dir.path);
        expect(r.exitCode, 0, reason: '$format: ${r.stderr}');
        final l = readArchive(
          File('${dir.path}/$format.tar').readAsBytesSync(),
          ArchiveKind.tar,
        );
        expect(l.notices, isEmpty, reason: format);
        expect(tree(l), [
          'src/ 2 ${(100 << 20) + 2}',
          '  po.txt 2',
          '  rzadki.img ${100 << 20}',
        ], reason: format);
      }
    });
  });
}

/// Suma kontrolna nagłówka tar od nowa (po zmianie pól).
void _resum(Uint8List h) {
  h.fillRange(148, 156, 0x20);
  var sum = 0;
  for (final b in h) {
    sum += b;
  }
  h.setRange(
    148,
    156,
    ascii.encode('${sum.toRadixString(8).padLeft(6, '0')}\u0000 '),
  );
}

int _indexOf(Uint8List b, List<int> magic, int from) {
  outer:
  for (var i = from; i + magic.length <= b.length; i++) {
    for (var k = 0; k < magic.length; k++) {
      if (b[i + k] != magic[k]) continue outer;
    }
    return i;
  }
  return -1;
}

int _nth(Uint8List b, List<int> magic, int n) {
  var at = -1;
  for (var i = 0; i <= n; i++) {
    at = _indexOf(b, magic, at + 1);
  }
  return at;
}

/// gz z nagłówkiem: nazwa (FNAME) i czas.
