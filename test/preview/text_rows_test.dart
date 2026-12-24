import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:flutchat/src/preview/text/text_rows.dart';
import 'package:flutchat/src/preview/text/text_work.dart';
import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

Uint8List _utf8(String text) => utf8.encode(text);

List<String> _texts(
  Uint8List bytes,
  TextRows rows, [
  TextCharset cs = TextCharset.utf8,
]) => [
  for (var i = 0; i < rows.length; i++)
    rowText(bytes, cs, rows.starts[i], rows.starts[i + 1]),
];

void main() {
  group('wiersze', () {
    test(
      'LF, CRLF i samo CR; końcowy znak nowego wiersza bez pustego wiersza',
      () {
        final bytes = _utf8('a\nbb\r\nccc\rd\n');
        final rows = buildRows(bytes, TextCharset.utf8, maxRowColumns);
        expect(_texts(bytes, rows), ['a', 'bb', 'ccc', 'd']);
        expect(rows.lineCount, 4);
        expect(
          [for (var i = 0; i < rows.length; i++) rows.startsLine(i)],
          [true, true, true, true],
        );
      },
    );

    test('plik z samych końców wiersza: liczba wierszy ekranu ograniczona', () {
      // 16 MB samych LF to 16 mln wierszy, czyli bez limitu 128 MB indeksu (a dla 64 MB
      // pół gigabajta) przy pliku, który mieści się w limicie podglądu.
      final bytes = Uint8List(16 << 20)..fillRange(0, 16 << 20, 0x0A);
      final rows = buildRows(bytes, TextCharset.utf8, maxRowColumns);
      expect(rows.length, maxTextRows);
      expect(rows.truncated, isTrue);
      expect(rows.starts.last, maxTextRows);
      expect(rows.lineCount, maxTextRows);
      expect(
        rows.starts.lengthInBytes + rows.lines.lengthInBytes,
        lessThanOrEqualTo(8 * maxTextRows + 8),
      );
    });

    test('limit w środku długiego wiersza dzielonego na wiersze ekranu', () {
      final bytes = _utf8('ab\n${'x' * 10}\nc');
      final rows = buildRows(bytes, TextCharset.utf8, 4, maxRows: 3);
      expect(_texts(bytes, rows), ['ab', 'xxxx', 'xxxx']);
      expect(rows.truncated, isTrue);
      expect(rows.lineCount, 2);
      final whole = buildRows(bytes, TextCharset.utf8, 4);
      expect(whole.truncated, isFalse);
      expect(_texts(bytes, whole), ['ab', 'xxxx', 'xxxx', 'xx', 'c']);
    });

    test('ostatni wiersz bez końca wiersza i puste wiersze', () {
      final bytes = _utf8('a\n\n\nb');
      final rows = buildRows(bytes, TextCharset.utf8, maxRowColumns);
      expect(_texts(bytes, rows), ['a', '', '', 'b']);
      expect(rows.lineCount, 4);
    });

    test(
      'długi wiersz dzieli się na wiersze ekranu; numer tylko na pierwszym',
      () {
        final bytes = _utf8('${'x' * 2500}\nkoniec');
        final rows = buildRows(bytes, TextCharset.utf8, maxRowColumns);
        expect(rows.length, 4);
        expect(_texts(bytes, rows).map((t) => t.length), [1000, 1000, 500, 6]);
        expect(
          [for (var i = 0; i < 4; i++) rows.startsLine(i)],
          [true, false, false, true],
        );
        expect(rows.lines.toList(), [0, 0, 0, 1]);
        expect(rows.rowOfLine(1), 3);
        expect(rows.widest, 1000);
      },
    );

    test('zawijanie liczy tabulatory i szerokie znaki', () {
      final bytes = _utf8('\tab漢字漢字');
      final rows = buildRows(bytes, TextCharset.utf8, 8);
      // Tabulator do kolumny 4, „ab” do 6, „漢” do 8, reszta w kolejnych wierszach.
      expect(_texts(bytes, rows), ['    ab漢', '字漢字']);
    });

    test('UTF-16 z BOM: wiersze od za BOM, granice parzyste', () {
      final units = 'ą\nb'.codeUnits;
      final bytes = Uint8List.fromList([
        0xFF,
        0xFE,
        for (final u in units) ...[u & 0xFF, u >> 8],
      ]);
      final rows = buildRows(bytes, TextCharset.utf16le, 80, begin: 2);
      expect(_texts(bytes, rows, TextCharset.utf16le), ['ą', 'b']);
      expect(rows.starts.toList(), [2, 6, 8]);
    });

    test('znaki sterujące widać jako znak zastępczy', () {
      final bytes = _utf8('a\x01b');
      final rows = buildRows(bytes, TextCharset.utf8, 80);
      expect(_texts(bytes, rows), ['a�b']);
    });
  });

  group('kolorowanie wierszy', () {
    test('przedziały z całego tekstu trafiają do fragmentów wiersza', () {
      // Tekst „ab\n\tcd”: przedział 0–1 i 3–5 (tabulator i „c”) w jednostkach całego tekstu.
      final bytes = _utf8('ab\n\tcd');
      final rows = buildRows(bytes, TextCharset.utf8, 80, withChars: true);
      expect(rows.charStarts!.toList(), [0, 3]);
      final runs = Int32List.fromList([0, 1, 2, 3, 5, 4]);
      final first = rowSegments(
        bytes,
        TextCharset.utf8,
        rows.starts[0],
        rows.starts[1],
        charStart: rows.charStarts![0],
        runs: runs,
      );
      expect(first, [(text: 'a', kind: 2), (text: 'b', kind: -1)]);
      final second = rowSegments(
        bytes,
        TextCharset.utf8,
        rows.starts[1],
        rows.starts[2],
        charStart: rows.charStarts![1],
        runs: runs,
      );
      expect(second, [(text: '    c', kind: 4), (text: 'd', kind: -1)]);
    });

    test('kolorowanie kodu daje przedziały rodzajów', () async {
      final runs = await CodeHighlighting.runs('void main() {}\n// x', 'dart');
      expect(runs, isNotNull);
      final kinds = {
        for (var i = 0; i < runs!.length; i += 3)
          'void main() {}\n// x'.substring(runs[i], runs[i + 1]):
              CodeTokenKind.values[runs[i + 2]],
      };
      expect(kinds['void'], CodeTokenKind.keyword);
      expect(kinds['// x'], CodeTokenKind.comment);
    });

    // Komentarz z długim ciągiem spacji: wzorzec zwrotów w komentarzach highlight.js
    // wracał do każdej spacji (bez poprawki 20 000 spacji to ponad minuta, 512 KB godziny).
    test(
      'komentarz z długim ciągiem spacji w czasie liniowym, te same kolory',
      () async {
        final code = 'int a;\n//${' ' * 20000}koniec\nint b; // x  y';
        final sw = Stopwatch()..start();
        final runs = await CodeHighlighting.runs(code, 'java');
        expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
        final kinds = {
          for (var i = 0; i < runs!.length; i += 3)
            code.substring(runs[i], runs[i + 1]).trim():
                CodeTokenKind.values[runs[i + 2]],
        };
        expect(kinds['int'], CodeTokenKind.builtIn);
        expect(kinds['//${' ' * 20000}koniec'.trim()], CodeTokenKind.comment);
        expect(kinds['// x  y'], CodeTokenKind.comment);

        const style = TextStyle(fontSize: 10);
        final span = CodeHighlighting.highlight(
          code,
          'java',
          const RcCodeColors.github(border: Color(0xFFE1E4E8)),
          style,
        );
        expect(sw.elapsed, lessThan(const Duration(seconds: 6)));
        // Pokazany (i kopiowany) tekst to oryginał, bez twardych spacji.
        expect(span.toPlainText(), code);
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );
  });

  group('kolorowanie w tle', () {
    // Klucze INI/TOML `a.b.c…` bez `=`: wzorzec klucza gramatyki sprawdza przy każdej
    // kropce cały dalszy łańcuch (18 KB to 9 s, 180 KB to kwadrans).
    test('za długie kolorowanie jest przerywane, zwykłe działa', () async {
      TextWork.highlightTimeLimit = const Duration(seconds: 1);
      addTearDown(
        () => TextWork.highlightTimeLimit = const Duration(seconds: 30),
      );
      final sw = Stopwatch()..start();
      final runs = await TextWork.highlight(
        _utf8('ab.' * 60000),
        TextCharset.utf8,
        begin: 0,
        language: 'ini',
      );
      expect(runs, isNull);
      expect(sw.elapsed, lessThan(const Duration(seconds: 10)));
      final ok = await TextWork.highlight(
        _utf8('[sekcja]\nklucz = 1\n'),
        TextCharset.utf8,
        begin: 0,
        language: 'ini',
      );
      expect(ok, isNotNull);
      expect(ok, isNotEmpty);
    }, timeout: const Timeout(Duration(seconds: 60)));
  });

  group('szukanie', () {
    test(
      'bez względu na wielkość liter, z polskimi znakami, pozycje w wierszu',
      () {
        final bytes = _utf8('Łódź i ŁÓDŹ\n\tłódź\ninne');
        final rows = buildRows(bytes, TextCharset.utf8, maxRowColumns);
        final found = searchRows(bytes, TextCharset.utf8, rows, 'łódź');
        expect(found.matches.toList(), [0, 0, 4, 0, 7, 4, 1, 4, 4]);
        expect(found.truncated, isFalse);
      },
    );

    test('limit wyników', () {
      final bytes = _utf8('a' * 50);
      final rows = buildRows(bytes, TextCharset.utf8, maxRowColumns);
      final found = searchRows(
        bytes,
        TextCharset.utf8,
        rows,
        'a',
        maxMatches: 10,
      );
      expect(found.matches.length, 30);
      expect(found.truncated, isTrue);
    });

    test('Windows-1250', () {
      final bytes = Uint8List.fromList([
        0x9C,
        0x77,
        0x69,
        0x74,
        0x0A,
        0x8C,
        0x57,
      ]);
      final rows = buildRows(bytes, TextCharset.windows1250, 80);
      final found = searchRows(bytes, TextCharset.windows1250, rows, 'św');
      expect(found.matches.toList(), [0, 0, 2, 1, 0, 2]);
    });
  });

  group('duże pliki (pomiar)', () {
    test('milion wierszy i wiersz 10 MB: podział w rozsądnym czasie', () {
      final lines = StringBuffer();
      for (var i = 0; i < 1000000; i++) {
        lines.writeln('2026-12-24 12:00:00 INFO wiersz numer $i zażółć');
      }
      final big = _utf8(lines.toString());
      final watch = Stopwatch()..start();
      final rows = buildRows(big, TextCharset.utf8, maxRowColumns);
      final layout = watch.elapsedMilliseconds;
      expect(rows.length, 1000000);
      expect(rows.lineCount, 1000000);
      watch.reset();
      final found = searchRows(big, TextCharset.utf8, rows, 'numer 999999');
      final search = watch.elapsedMilliseconds;
      expect(found.matches.toList(), [999999, 32, 12]);

      final one = Uint8List(10 << 20)..fillRange(0, 10 << 20, 0x61);
      watch.reset();
      final long = buildRows(one, TextCharset.utf8, maxRowColumns);
      final longLayout = watch.elapsedMilliseconds;
      expect(long.length, ((10 << 20) / maxRowColumns).ceil());
      // Pomiar trafia do raportu; próg jest luźny (maszyna testowa, tryb JIT).
      // ignore: avoid_print
      print(
        'pomiar: ${big.length >> 20} MB, ${rows.length} wierszy: podział '
        '$layout ms, szukanie $search ms; wiersz 10 MB: podział $longLayout ms',
      );
      expect(layout, lessThan(20000));
    });
  });
}
