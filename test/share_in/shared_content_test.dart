import 'dart:convert';

import 'package:flutchat/src/share_in/share_in_source.dart';
import 'package:flutchat/src/share_in/shared_content.dart';
import 'package:flutter_test/flutter_test.dart';

const _root = '/data/user/0/app/no_backup/share_in';
const _id = '1766570000000-0f8fad5b-d9cb-469f-a165-70867728950e';
const _dir = '$_root/$_id';

Map<String, Object?> _batch({
  Object? files = const [],
  Object? skipped = const [],
  String? text,
  String? subject,
  String id = _id,
  String dir = _dir,
}) => {
  'id': id,
  'dir': dir,
  'text': text,
  'subject': subject,
  'files': files,
  'skipped': skipped,
};

Map<String, Object?> _file(
  int index,
  String? name, {
  String? mimeType,
  int size = 3,
  String? path,
}) => {
  'path': path ?? '$_dir/$index/data',
  'name': name,
  'mimeType': mimeType,
  'size': size,
};

void main() {
  group('safeFileName', () {
    test('tylko ostatnia część ścieżki, bez wyjścia z katalogu', () {
      expect(safeFileName('../../shared_prefs/x.xml'), 'x.xml');
      expect(safeFileName(r'..\..\win.ini'), 'win.ini');
      expect(safeFileName('/etc/passwd'), 'passwd');
      expect(safeFileName('zdjęcie/'), 'zdjęcie');
      expect(safeFileName('..'), 'file');
      expect(safeFileName('.'), 'file');
      expect(safeFileName('../..'), 'file');
    });

    test('bez znaków sterujących i odwracających kierunek pisma', () {
      // U+202E pokazuje `raport<U+202E>gpj.exe` jako `raportexe.jpg`.
      expect(safeFileName('raport\u202Egpj.exe'), 'raport_gpj.exe');
      expect(safeFileName('a\u0000b\nc.txt'), 'a_b_c.txt');
      expect(safeFileName('pl<i>k?.txt'), 'pl_i_k_.txt');
      expect(safeFileName('\u2066x\u2069.png'), '_x_.png');
    });

    test('kropki i spacje na brzegach znikają (ukryte pliki, ..)', () {
      expect(safeFileName('.bashrc'), 'bashrc');
      expect(safeFileName('  plik.txt  '), 'plik.txt');
      expect(safeFileName('plik.txt...'), 'plik.txt');
    });

    test('pusta albo brak nazwy', () {
      expect(safeFileName(null), 'file');
      expect(safeFileName(''), 'file');
      expect(safeFileName('   '), 'file');
      expect(safeFileName(null, mimeType: 'image/jpeg'), 'file.jpg');
    });

    test('brak rozszerzenia uzupełnia typ, jeśli znany', () {
      expect(safeFileName('IMG_0001', mimeType: 'image/jpeg'), 'IMG_0001.jpg');
      expect(safeFileName('notatka', mimeType: 'text/plain'), 'notatka.txt');
      expect(safeFileName('dane', mimeType: 'application/x-nieznany'), 'dane');
      expect(safeFileName('dane'), 'dane');
      // Rozszerzenie podane przez aplikację zostaje, nawet gdy typ mówi co innego.
      expect(safeFileName('film.mov', mimeType: 'image/png'), 'film.mov');
    });

    test('długa nazwa: najwyżej 150 bajtów UTF-8, rozszerzenie zostaje', () {
      final long = safeFileName('${'ż' * 300}.pdf');
      expect(utf8.encode(long).length, lessThanOrEqualTo(maxSharedNameBytes));
      expect(long, endsWith('.pdf'));
      expect(long, startsWith('żżż'));
      // Bez rozcięcia znaku wielobajtowego.
      expect(long.replaceAll('ż', ''), '.pdf');
      final emoji = safeFileName('${'😀' * 100}.txt');
      expect(utf8.encode(emoji).length, lessThanOrEqualTo(maxSharedNameBytes));
      expect(emoji.runes.where((r) => r == 0xFFFD), isEmpty);
      // Za długie „rozszerzenie” to część nazwy.
      final weird = safeFileName('a.${'b' * 400}');
      expect(utf8.encode(weird).length, lessThanOrEqualTo(maxSharedNameBytes));
    });
  });

  group('safeMimeType', () {
    test('poprawne typy małymi literami, bez parametrów', () {
      expect(safeMimeType('image/JPEG'), 'image/jpeg');
      expect(safeMimeType('text/plain; charset=utf-8'), 'text/plain');
      expect(
        safeMimeType('application/vnd.ms-excel'),
        'application/vnd.ms-excel',
      );
    });

    test('wzorce i śmieci odrzucone', () {
      expect(safeMimeType('image/*'), isNull);
      expect(safeMimeType('*/*'), isNull);
      expect(safeMimeType('obraz'), isNull);
      expect(safeMimeType('../../x'), isNull);
      expect(safeMimeType('image/png\nX-Header: 1'), isNull);
      expect(safeMimeType('a/${'b' * 300}'), isNull);
      expect(safeMimeType(null), isNull);
    });
  });

  group('parseSharedBatch', () {
    test('tekst, pliki z bezpiecznymi nazwami i pominięte', () {
      final batch = parseSharedBatch(
        _batch(
          text: 'https://example.com/artykul',
          subject: 'Tytuł',
          files: [
            _file(0, '../../../databases/konto.sqlite'),
            _file(1, 'IMG_1', mimeType: 'image/jpeg', size: 1234),
            _file(2, 'zdjęcie.jpg', mimeType: 'image/*'),
          ],
          skipped: [
            {'reason': 'tooLarge', 'name': '../film.mp4', 'size': 5000000000},
            {'reason': 'forbidden'},
            {'reason': 'coś-nowego', 'name': 'x'},
          ],
        ),
        root: _root,
      )!;
      expect(batch.id, _id);
      expect(batch.dir, _dir);
      expect(batch.text, 'https://example.com/artykul');
      expect(batch.files, [
        const SharedFile(path: '$_dir/0/data', name: 'konto.sqlite', size: 3),
        const SharedFile(
          path: '$_dir/1/data',
          name: 'IMG_1.jpg',
          size: 1234,
          mimeType: 'image/jpeg',
        ),
        const SharedFile(path: '$_dir/2/data', name: 'zdjęcie.jpg', size: 3),
      ]);
      expect(batch.skipped, const [
        SkippedFile(
          ShareSkipReason.tooLarge,
          name: 'film.mp4',
          size: 5000000000,
        ),
        SkippedFile(ShareSkipReason.forbidden),
        SkippedFile(ShareSkipReason.unreadable, name: 'x'),
      ]);
      expect(
        batch.createdAt,
        DateTime.fromMillisecondsSinceEpoch(1766570000000, isUtc: true),
      );
    });

    test('temat zamiast pustego tekstu', () {
      final batch = parseSharedBatch(
        _batch(text: '  ', subject: 'Tylko temat'),
        root: _root,
      )!;
      expect(batch.text, 'Tylko temat');
    });

    test('plik spoza katalogu paczki nie jest wysyłany', () {
      final batch = parseSharedBatch(
        _batch(
          files: [
            _file(0, 'a.txt', path: '/data/user/0/app/databases/konto.sqlite'),
            _file(1, 'b.txt', path: '$_dir/1/../../../databases/konto.sqlite'),
            _file(2, 'c.txt', path: '$_dir/2/..'),
            _file(3, 'd.txt', path: '${_dir}x/3/data'),
          ],
        ),
        root: _root,
      )!;
      expect(batch.files, isEmpty);
      expect(batch.skipped.map((s) => (s.reason, s.name)), [
        (ShareSkipReason.unreadable, 'a.txt'),
        (ShareSkipReason.unreadable, 'b.txt'),
        (ShareSkipReason.unreadable, 'c.txt'),
        (ShareSkipReason.unreadable, 'd.txt'),
      ]);
    });

    test('paczka spoza katalogu kopii albo o obcym id jest odrzucona', () {
      expect(
        parseSharedBatch(_batch(dir: '/data/x/$_id'), root: _root),
        isNull,
      );
      expect(
        parseSharedBatch(
          _batch(id: '../x', dir: '$_root/../x'),
          root: _root,
        ),
        isNull,
      );
      expect(parseSharedBatch('nie mapa', root: _root), isNull);
    });

    test('dwa pliki o tej samej nazwie dostają numer', () {
      final batch = parseSharedBatch(
        _batch(files: [_file(0, 'a.jpg'), _file(1, 'x/a.jpg')]),
        root: _root,
      )!;
      expect(batch.files.map((f) => f.name), ['a.jpg', 'a (2).jpg']);
    });

    test('odpowiedź take: katalog i paczki, złe pominięte', () {
      final take = parseShareTake({
        'root': _root,
        'copying': 0,
        'batches': [
          _batch(text: 'a'),
          {'id': 'zły'},
        ],
      });
      expect(take.root, _root);
      expect(take.batches.single.text, 'a');
      expect(parseShareTake(null).batches, isEmpty);
    });
  });
}
