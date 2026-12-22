import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'generated/rc_colors_fields.g.dart';

/// Pola [RcButtonColors] i przyrostki kluczy `raw.button` w tokens.json.
final _buttonStates =
    <
      (
        String,
        Color Function(RcButtonColors),
        RcButtonColors Function(RcButtonColors, Color),
      )
    >[
      ('Default', (b) => b.background, (b, v) => b.copyWith(background: v)),
      (
        'Hover',
        (b) => b.backgroundHover,
        (b, v) => b.copyWith(backgroundHover: v),
      ),
      (
        'Press',
        (b) => b.backgroundPress,
        (b, v) => b.copyWith(backgroundPress: v),
      ),
      (
        'Focus',
        (b) => b.backgroundFocus,
        (b, v) => b.copyWith(backgroundFocus: v),
      ),
      (
        'Keyfocus',
        (b) => b.backgroundKeyfocus,
        (b, v) => b.copyWith(backgroundKeyfocus: v),
      ),
      (
        'Disabled',
        (b) => b.backgroundDisabled,
        (b, v) => b.copyWith(backgroundDisabled: v),
      ),
      ('font', (b) => b.font, (b, v) => b.copyWith(font: v)),
      (
        'fontDisabled',
        (b) => b.fontDisabled,
        (b, v) => b.copyWith(fontDisabled: v),
      ),
    ];

Map<String, Object?> _tokens() =>
    jsonDecode(File('../../docs/design/tokens.json').readAsStringSync())
        as Map<String, Object?>;

Color _hex(String hex) {
  final rgb = hex.substring(1, 7);
  final alpha = hex.length == 9 ? hex.substring(7, 9) : 'ff';
  return Color(int.parse('$alpha$rgb', radix: 16));
}

String _rawButtonKey(String variant, String state) => switch (state) {
  'font' => 'fontOn$variant',
  'fontDisabled' when variant == 'SecondaryDanger' => 'on${variant}Disabled',
  'fontDisabled' => 'fontOn${variant}Disabled',
  _ => 'background$variant$state',
};

/// Kolor różny od wszystkich kolorów palety.
const _probe = Color(0xFF123457);

void main() {
  test('RcColors ma 65 pól palety i 5 wariantów przycisków', () {
    expect(rcColorFields, hasLength(65));
    expect(rcColorFields.map((f) => f.token).toSet(), hasLength(65));
    expect(rcButtonVariants, hasLength(5));
  });

  group('zgodność z tokens.json', () {
    final tokens = _tokens();
    final themes = tokens['themes']! as Map<String, Object?>;
    final cases = {
      'light': rcPaletteLight,
      'dark': rcPaletteDark,
      'high-contrast': rcPaletteHighContrast,
    };
    for (final MapEntry(key: name, value: colors) in cases.entries) {
      test('paleta $name', () {
        final theme = themes[name]! as Map<String, Object?>;
        final palette = theme['palette']! as Map<String, Object?>;
        final raw =
            (theme['raw']! as Map<String, Object?>)['button']!
                as Map<String, Object?>;
        for (final f in rcColorFields) {
          expect(
            f.get(colors),
            _hex(palette[f.token]! as String),
            reason: '$name.${f.name}',
          );
        }
        for (final v in rcButtonVariants) {
          for (final (state, get, _) in _buttonStates) {
            final key = _rawButtonKey(v.raw, state);
            expect(
              get(v.get(colors)),
              _hex(raw[key]! as String),
              reason: '$name.${v.name}.$key',
            );
          }
        }
      });
    }

    test('nawigacja ma paletę sidebara (równą dark)', () {
      final sidebar =
          (tokens['sidebar']! as Map<String, Object?>)['palette']!
              as Map<String, Object?>;
      for (final f in rcColorFields) {
        expect(f.get(rcPaletteNav), _hex(sidebar[f.token]! as String));
      }
      expect(rcPaletteNav, rcPaletteDark);
    });

    test('secondaryDanger.backgroundDisabled z raw.button, nie z CSS', () {
      expect(
        rcPaletteLight.secondaryDanger.backgroundDisabled,
        const Color(0xFFEBECEF),
      );
    });

    test('black = dark + tła z §2.4', () {
      const changed = {
        'surfaceLight': Color(0xFF1C1C1C),
        'surfaceTint': Color(0xFF000000),
        'surfaceRoom': Color(0xFF000000),
        'surfaceNeutral': Color(0xFF2A2A2A),
        'surfaceDisabled': Color(0xFF121212),
        'surfaceSelected': Color(0xFF333333),
        'surfaceHover': Color(0xFF121212),
        'surfaceSidebar': Color(0xFF000000),
      };
      for (final f in rcColorFields) {
        expect(
          f.get(rcPaletteBlack),
          changed[f.name] ?? f.get(rcPaletteDark),
          reason: f.name,
        );
      }
      for (final v in rcButtonVariants) {
        expect(v.get(rcPaletteBlack), v.get(rcPaletteDark));
      }
    });
  });

  group('copyWith', () {
    test('bez argumentów zwraca równy obiekt', () {
      expect(rcPaletteLight.copyWith(), rcPaletteLight);
    });

    for (final f in rcColorFields) {
      test('${f.name} zmienia tylko to pole', () {
        final changed = f.set(rcPaletteLight, _probe);
        expect(f.get(changed), _probe);
        for (final other in rcColorFields.where((o) => o != f)) {
          expect(
            other.get(changed),
            other.get(rcPaletteLight),
            reason: other.name,
          );
        }
        for (final v in rcButtonVariants) {
          expect(v.get(changed), v.get(rcPaletteLight));
        }
        expect(changed, isNot(rcPaletteLight));
      });
    }

    for (final v in rcButtonVariants) {
      test('${v.name} zmienia tylko ten wariant', () {
        final changed = v.set(rcPaletteLight, rcPaletteDark.danger);
        expect(v.get(changed), rcPaletteDark.danger);
        for (final other in rcButtonVariants.where((o) => o != v)) {
          expect(other.get(changed), other.get(rcPaletteLight));
        }
        for (final f in rcColorFields) {
          expect(f.get(changed), f.get(rcPaletteLight));
        }
      });
    }
  });

  group('lerp', () {
    const a = rcPaletteLight;
    const b = rcPaletteDark;

    test('t = 0 daje a, t = 1 daje b, null daje this', () {
      expect(a.lerp(b, 0), a);
      expect(a.lerp(b, 1), b);
      expect(a.lerp(null, .5), same(a));
    });

    test('t = 0.5 to Color.lerp każdego pola', () {
      final mid = a.lerp(b, .5);
      for (final f in rcColorFields) {
        expect(f.get(mid), Color.lerp(f.get(a), f.get(b), .5), reason: f.name);
      }
      for (final v in rcButtonVariants) {
        for (final (state, get, _) in _buttonStates) {
          expect(
            get(v.get(mid)),
            Color.lerp(get(v.get(a)), get(v.get(b)), .5),
            reason: '${v.name}.$state',
          );
        }
      }
    });
  });

  group('RcButtonColors', () {
    for (final (state, get, set) in _buttonStates) {
      test('copyWith $state zmienia tylko to pole', () {
        final base = rcPaletteLight.primary;
        final changed = set(base, _probe);
        expect(get(changed), _probe);
        for (final (other, otherGet, _) in _buttonStates) {
          if (other != state) expect(otherGet(changed), otherGet(base));
        }
      });
    }

    test('== i hashCode zależą od wartości', () {
      final copy = rcPaletteLight.primary.copyWith();
      expect(copy, rcPaletteLight.primary);
      expect(copy.hashCode, rcPaletteLight.primary.hashCode);
      expect(rcPaletteLight.primary, isNot(rcPaletteLight.secondary));
    });
  });

  test('== i hashCode RcColors zależą od wartości', () {
    final copy = rcPaletteDark.copyWith(surfaceRoom: rcPaletteDark.surfaceRoom);
    expect(copy, rcPaletteDark);
    expect(copy.hashCode, rcPaletteDark.hashCode);
    expect(rcPaletteDark, isNot(rcPaletteLight));
  });

  testWidgets('RcColors.of czyta rozszerzenie motywu', (tester) async {
    late RcColors read;
    await tester.pumpWidget(
      Theme(
        data: ThemeData(extensions: const [rcPaletteDark]),
        child: Builder(
          builder: (context) {
            read = RcColors.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(read, same(rcPaletteDark));
  });
}
