import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  group('tokeny motywu własnego', () {
    test('nazwy niepowtarzalne, wszystkie grupy niepuste', () {
      expect(rcThemeTokensByName, hasLength(rcThemeTokens.length));
      for (final group in RcTokenGroup.values) {
        expect(
          rcThemeTokens.where((t) => t.group == group),
          isNotEmpty,
          reason: group.name,
        );
      }
      // 65 kolorów palety, 5 przycisków po 8 stanów, nawigacja i blok kodu.
      expect(
        rcThemeTokens.where((t) => t.group == RcTokenGroup.button),
        hasLength(40),
      );
    });

    test('każdy token zmienia dokładnie swoje pole (motyw kontrolny: każdy '
        'kolor inny)', () {
      final canary = RcThemes.canary();
      const magic = Color(0xFF0A0B0C);
      for (final token in rcThemeTokens) {
        final tokens = {token.name: magic};
        final changed = canary.copyWith(
          colors: rcPaletteWithTokens(canary.colors, tokens),
          nav: canary.nav.copyWith(
            colors: rcPaletteWithTokens(
              canary.nav.colors,
              tokens,
              prefix: 'nav-',
            ),
          ),
          code: rcCodeWithTokens(canary.code, tokens),
        );
        expect(token.read(changed), magic, reason: token.name);
        for (final other in rcThemeTokens) {
          if (other == token) continue;
          expect(
            other.read(changed),
            other.read(canary),
            reason: '${token.name} zmienia ${other.name}',
          );
        }
      }
    });
  });

  group('plik motywu', () {
    RcCustomTheme decode(String text) =>
        RcCustomTheme.decodeText(text, id: 'nowy');

    Matcher fails(RcThemeFileError error, [String? detail]) => throwsA(
      isA<RcThemeFileException>()
          .having((e) => e.error, 'error', error)
          .having((e) => e.detail, 'detail', detail),
    );

    String file(Map<String, Object?> fields) => jsonEncode({
      'format': 'flutchat-theme',
      'version': 1,
      'name': 'Mój',
      'base': 'dark',
      ...fields,
    });

    test('eksport i import: wszystkie tokeny, przezroczystość, bez id', () {
      final dark = RcThemes.dark();
      final full = RcCustomTheme(
        id: 'a',
        name: 'Pełny „motyw”',
        base: 'dark',
        colors: {
          for (final (i, token) in rcThemeTokens.indexed)
            token.name: Color(0x80000000 | (i * 0x010203)),
        },
      );
      final text = full.encode();
      expect(utf8.encode(text).length, lessThan(rcThemeFileMaxBytes));
      expect(text, isNot(contains('"id"')));
      expect(jsonDecode(text), containsPair('version', 1));
      final back = RcCustomTheme.decode(
        Uint8List.fromList(utf8.encode(text)),
        id: 'b',
      );
      expect(back, full.copyWith(id: 'b'));
      // Puste kolory: motyw bazowy bez zmian.
      final empty = decode(file({'colors': <String, Object?>{}}));
      expect(empty.colors, isEmpty);
      expect(RcThemes.custom(empty).colors, dark.colors);
    });

    test('brakujące pola: motyw bazowy jasny, bez kolorów; BOM z Windows', () {
      final t = decode(
        '﻿{"format": "flutchat-theme", "version": 1, "name": " X "}',
      );
      expect(t.base, 'light');
      expect(t.name, 'X');
      expect(t.colors, isEmpty);
    });

    test('niezaufany plik: zrozumiały rodzaj błędu', () {
      expect(
        () => RcCustomTheme.decode(Uint8List(rcThemeFileMaxBytes + 1), id: 'x'),
        fails(RcThemeFileError.tooLarge),
      );
      expect(
        () => decode(' ' * (rcThemeFileMaxBytes + 1)),
        fails(RcThemeFileError.tooLarge),
      );
      expect(
        () => RcCustomTheme.decode(Uint8List.fromList([0xFF, 0xFE]), id: 'x'),
        fails(RcThemeFileError.notJson),
      );
      expect(() => decode('{nie json'), fails(RcThemeFileError.notJson));
      expect(() => decode('[]'), fails(RcThemeFileError.notTheme));
      expect(() => decode('{"name": "x"}'), fails(RcThemeFileError.notTheme));
      expect(
        () => decode(file({'version': '1'})),
        fails(RcThemeFileError.notTheme),
      );
      expect(
        () => decode(file({'version': 2})),
        fails(RcThemeFileError.newerVersion),
      );
      for (final name in [null, '', '   ', '\u0000\u0007', 7, 'x' * 61]) {
        expect(
          () => decode(file({'name': name})),
          fails(RcThemeFileError.badName),
          reason: '$name',
        );
      }
      expect(
        () => decode(file({'base': 'canary'})),
        fails(RcThemeFileError.badBase, 'canary'),
      );
      expect(
        () => decode(file({'colors': []})),
        fails(RcThemeFileError.notTheme),
      );
      expect(
        () => decode(
          file({
            'colors': {'surface-room': '#000000', 'surface-rom': '#000000'},
          }),
        ),
        fails(RcThemeFileError.unknownToken, 'surface-rom'),
      );
      for (final color in ['red', '#12345', '#GGGGGG', '#1234567', 7, null]) {
        expect(
          () => decode(
            file({
              'colors': {'font-default': color},
            }),
          ),
          fails(RcThemeFileError.badColor, 'font-default'),
          reason: '$color',
        );
      }
    });

    test('zapis koloru: #rrggbb, z przezroczystością #rrggbbaa', () {
      expect(rcColorHex(const Color(0xFF1D74F5)), '#1d74f5');
      expect(rcColorHex(const Color(0x801D74F5)), '#1d74f580');
      expect(rcParseColorHex('#1D74F5'), const Color(0xFF1D74F5));
      expect(rcParseColorHex(' #1d74f580 '), const Color(0x801D74F5));
      expect(rcParseColorHex('1d74f5'), isNull);
    });
  });

  group('budowa motywu własnego', () {
    test('bez zmian: motyw bazowy z własnym id', () {
      for (final base in rcCustomThemeBases) {
        final built = RcThemes.custom(
          RcCustomTheme(id: 'm', name: 'M', base: base),
        );
        final expected = RcThemes.byId(base)!;
        expect(built, expected.copyWith(id: 'm'), reason: base);
      }
    });

    test('paleta: role komponentów, jasność z tła; nawigacja i kod osobno', () {
      final built = RcThemes.custom(
        const RcCustomTheme(
          id: 'm',
          name: 'M',
          base: 'light',
          colors: {
            'surface-room': Color(0xFF101010),
            'stroke-light': Color(0xFF00FF00),
            'nav-surface-sidebar': Color(0xFF123456),
            'code-keyword': Color(0xFFABCDEF),
          },
        ),
      );
      expect(built.brightness, Brightness.dark);
      expect(built.colors.surfaceRoom, const Color(0xFF101010));
      expect(built.components.inputBorder, const Color(0xFF00FF00));
      expect(built.nav.surfaceDefault, const Color(0xFF123456));
      expect(built.code.keyword, const Color(0xFFABCDEF));
      expect(built.colors.fontDefault, RcThemes.light().colors.fontDefault);
    });

    test('wysoki kontrast zachowuje swoje poprawki', () {
      final built = RcThemes.custom(
        const RcCustomTheme(
          id: 'm',
          name: 'M',
          base: 'high-contrast',
          colors: {
            'stroke-dark': Color(0xFF202020),
            'nav-surface-hover': Color(0xFF303030),
          },
        ),
      );
      expect(built.components.inputBorder, const Color(0xFF202020));
      expect(built.colors.shadowHighlight, built.colors.strokeHighlight);
      expect(
        built.nav.bannerColorSuccess,
        RcThemes.highContrast().nav.bannerColorSuccess,
      );
    });
  });
}
