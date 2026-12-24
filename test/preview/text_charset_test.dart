import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(List<int> list) => Uint8List.fromList(list);

/// Znak, który `iconv` daje z bajtu [byte] w [charset]; null, gdy bajtu nie ma w kodowaniu.
Future<int?> _iconv(String charset, int byte) async {
  final process = await Process.start('iconv', ['-f', charset, '-t', 'UTF-8']);
  process.stdin.add([byte]);
  await process.stdin.close();
  final out = await process.stdout.expand((chunk) => chunk).toList();
  await process.stderr.drain<void>();
  if (await process.exitCode != 0) return null;
  final text = utf8.decode(out);
  return text.runes.length == 1 ? text.runes.first : null;
}

bool get _hasIconv {
  try {
    return Process.runSync('iconv', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  group('tablice kodowania', () {
    test(
      'Windows-1250 zgadza się z iconv dla każdego bajtu 0x80–0xFF',
      () async {
        for (var b = 0x80; b <= 0xFF; b++) {
          final expected = await _iconv('WINDOWS-1250', b) ?? replacementChar;
          expect(
            windows1250High[b - 0x80],
            expected,
            reason: 'bajt 0x${b.toRadixString(16)}',
          );
        }
      },
      skip: _hasIconv ? false : 'brak iconv',
    );

    test('ISO-8859-2 zgadza się z iconv dla każdego bajtu 0xA0–0xFF', () async {
      for (var b = 0xA0; b <= 0xFF; b++) {
        expect(
          iso88592High[b - 0xA0],
          await _iconv('ISO-8859-2', b),
          reason: 'bajt 0x${b.toRadixString(16)}',
        );
      }
    }, skip: _hasIconv ? false : 'brak iconv');

    test('polskie litery w obu kodowaniach', () {
      // „Zażółć gęślą jaźń” i wielkie litery, bajty z tabel kodowań.
      final windows = _bytes([
        0x5A, 0x61, 0xBF, 0xF3, 0xB3, 0xE6, 0x20, 0x67, 0xEA, 0x9C, 0x6C, //
        0xB9, 0x20, 0x6A, 0x61, 0x9F, 0xF1, 0x20, 0xA5, 0xC6, 0xCA, 0xA3,
        0xD1, 0xD3, 0x8C, 0x8F, 0xAF,
      ]);
      final iso = _bytes([
        0x5A, 0x61, 0xBF, 0xF3, 0xB3, 0xE6, 0x20, 0x67, 0xEA, 0xB6, 0x6C, //
        0xB1, 0x20, 0x6A, 0x61, 0xBC, 0xF1, 0x20, 0xA1, 0xC6, 0xCA, 0xA3,
        0xD1, 0xD3, 0xA6, 0xAC, 0xAF,
      ]);
      const expected = 'Zażółć gęślą jaźń ĄĆĘŁŃÓŚŹŻ';
      expect(
        decodeText(windows, 0, windows.length, TextCharset.windows1250),
        expected,
      );
      expect(decodeText(iso, 0, iso.length, TextCharset.iso88592), expected);
    });
  });

  group('rozpoznanie kodowania', () {
    test('BOM UTF-8, UTF-16 LE i BE', () {
      expect(detectCharset(_bytes([0xEF, 0xBB, 0xBF, 0x61])), (
        charset: TextCharset.utf8,
        bom: 3,
      ));
      expect(detectCharset(_bytes([0xFF, 0xFE, 0x61, 0x00])), (
        charset: TextCharset.utf16le,
        bom: 2,
      ));
      expect(detectCharset(_bytes([0xFE, 0xFF, 0x00, 0x61])), (
        charset: TextCharset.utf16be,
        bom: 2,
      ));
    });

    test('UTF-16 bez BOM po zerach na co drugim bajcie', () {
      final le = <int>[];
      final be = <int>[];
      for (final unit in 'Dzień dobry, świecie!\n'.codeUnits) {
        le.addAll([unit & 0xFF, unit >> 8]);
        be.addAll([unit >> 8, unit & 0xFF]);
      }
      expect(detectCharset(_bytes(le)).charset, TextCharset.utf16le);
      expect(detectCharset(_bytes(be)).charset, TextCharset.utf16be);
      expect(
        decodeText(_bytes(le), 0, le.length, TextCharset.utf16le),
        'Dzień dobry, świecie!\n',
      );
    });

    test('poprawne UTF-8 bez BOM, także urwane na końcu próbki', () {
      final text = utf8.encode('Zażółć gęślą jaźń');
      expect(detectCharset(text).charset, TextCharset.utf8);
      expect(
        isValidUtf8(text, 0, text.length - 1, allowTruncatedEnd: true),
        isTrue,
      );
      expect(isValidUtf8(text, 0, text.length - 1), isFalse);
    });

    test('Windows-1250 i ISO-8859-2 po polskich literach', () {
      final windows = _bytes([
        ...'Pi'.codeUnits, 0xB9, 0x74, 0x65, 0x6B, 0x20, 0x9C, 0x77, 0x69, //
        0x74, 0x61, 0x20, 0x8C, 0x6C, 0xB9, 0x73, 0x6B,
      ]);
      final iso = _bytes([
        ...'Pi'.codeUnits, 0xB1, 0x74, 0x65, 0x6B, 0x20, 0xB6, 0x77, 0x69, //
        0x74, 0x61, 0x20, 0xA6, 0x6C, 0xB1, 0x73, 0x6B,
      ]);
      expect(detectCharset(windows).charset, TextCharset.windows1250);
      expect(detectCharset(iso).charset, TextCharset.iso88592);
      expect(
        decodeText(windows, 0, windows.length, TextCharset.windows1250),
        'Piątek świta Śląsk',
      );
      expect(
        decodeText(iso, 0, iso.length, TextCharset.iso88592),
        'Piątek świta Śląsk',
      );
    });

    test('błędne UTF-8: każdy zły bajt to jeden znak zastępczy', () {
      final bytes = _bytes([0x61, 0xC3, 0x28, 0xE2, 0x82, 0x62, 0xF0]);
      expect(decodeText(bytes, 0, bytes.length, TextCharset.utf8), 'a�(��b�');
    });

    test('UTF-16: para surogatów i niesparowany surogat', () {
      final bytes = _bytes([0x3D, 0xD8, 0x00, 0xDE, 0x3D, 0xD8, 0x61, 0x00]);
      expect(decodeText(bytes, 0, bytes.length, TextCharset.utf16le), '😀�a');
    });
  });

  group('tekst czy plik binarny', () {
    test('tekst z tabulatorami i końcami wierszy to tekst', () {
      final bytes = utf8.encode('a\tb\r\nc\x0c\n');
      expect(looksLikeText(bytes, 0, bytes.length, TextCharset.utf8), isTrue);
    });

    test('zero albo dużo znaków sterujących to nie tekst', () {
      final zero = _bytes([0x61, 0x00, 0x62]);
      expect(looksLikeText(zero, 0, 3, TextCharset.utf8), isFalse);
      final control = _bytes(List.generate(200, (i) => i.isEven ? 0x01 : 0x61));
      expect(looksLikeText(control, 0, 200, TextCharset.utf8), isFalse);
    });

    test('UTF-16 z zerami w znakach ASCII to tekst', () {
      final bytes = _bytes([0x61, 0x00, 0x0A, 0x00]);
      expect(looksLikeText(bytes, 0, 4, TextCharset.utf16le), isTrue);
    });
  });
}
