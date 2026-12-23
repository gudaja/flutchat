import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'generated/rc_colors_fields.g.dart';

Map<String, Object?> _obj(Object? o) => o! as Map<String, Object?>;

Color _hex(String hex) {
  final rgb = hex.substring(1, 7);
  final alpha = hex.length == 9 ? hex.substring(7, 9) : 'ff';
  return Color(int.parse('$alpha$rgb', radix: 16));
}

/// `#c66` -> `#cc6666`
Color _css(String hex) => _hex(
  hex.length == 4
      ? '#${hex.substring(1).split('').map((c) => c * 2).join()}'
      : hex,
);

/// Wszystkie kolory [ColorScheme] z nazwami (z diagnostyki, więc obejmuje
/// także pola dodane w przyszłych wersjach Fluttera).
Map<String, Color> _schemeColors(ColorScheme scheme) => {
  for (final p in scheme.toDiagnosticsNode().getProperties())
    if (p.value case final Color c) p.name!: c,
};

Set<Color> _allColors(RcThemeBundle b) => {
  for (final f in rcColorFields) f.get(b.colors),
  for (final v in rcButtonVariants) ...[
    v.get(b.colors).background,
    v.get(b.colors).backgroundHover,
    v.get(b.colors).backgroundPress,
    v.get(b.colors).backgroundFocus,
    v.get(b.colors).backgroundKeyfocus,
    v.get(b.colors).backgroundDisabled,
    v.get(b.colors).font,
    v.get(b.colors).fontDisabled,
  ],
  ...b.code.fields.values,
  ...b.nav.fields.values,
};

void main() {
  final tokens = _obj(
    jsonDecode(File('../../docs/design/tokens.json').readAsStringSync()),
  );

  group('motywy wbudowane', () {
    test('palety, jasność i paleta nawigacji (§2.4)', () {
      final light = RcThemes.light();
      final dark = RcThemes.dark();
      final hc = RcThemes.highContrast();
      final black = RcThemes.black();
      expect(light.colors, rcPaletteLight);
      expect(dark.colors, rcPaletteDark);
      // Wysoki kontrast: paleta oryginału poza pierścieniem fokusu (A11Y-05).
      expect(
        hc.colors,
        rcPaletteHighContrast.copyWith(
          shadowHighlight: rcPaletteHighContrast.strokeHighlight,
        ),
      );
      expect(black.colors, rcPaletteBlack);
      expect([light, dark, hc, black].map((b) => b.brightness), [
        Brightness.light,
        Brightness.dark,
        Brightness.light,
        Brightness.dark,
      ]);
      for (final b in [light, dark]) {
        expect(b.nav.colors, rcPaletteNav, reason: b.id);
      }
      expect(
        hc.nav.colors,
        rcPaletteNav.copyWith(strokeHighlight: rcPaletteNav.shadowHighlight),
      );
      expect(black.nav.colors, rcPaletteBlack);
      expect(black.nav.surfaceDefault, const Color(0xFF000000));
      expect(RcThemes.ids, ['light', 'dark', 'high-contrast', 'black']);
      for (final id in [...RcThemes.ids, 'canary']) {
        expect(RcThemes.byId(id)!.id, id);
      }
      expect(RcThemes.byId('nieznany'), isNull);
    });

    test('zmienne sidebara zgodne z componentVariablesResolved', () {
      final resolved = _obj(
        _obj(tokens['sidebar'])['componentVariablesResolved'],
      );
      final original = RcNavTheme.fromPalette(
        rcPaletteNav,
        brightness: Brightness.dark,
      );
      final themes = {
        'light': RcThemes.light(),
        'dark': RcThemes.dark(),
        'high-contrast': RcThemes.highContrast(),
      };
      for (final MapEntry(key: id, value: bundle) in themes.entries) {
        final expected = _obj(resolved[id]);
        expect(original.fields.keys.toSet(), expected.keys.toSet());
        for (final MapEntry(key: name, value: color)
            in original.fields.entries) {
          expect(color, _hex(expected[name]! as String), reason: '$id $name');
          // Banery motywy wbudowane poprawiają (§4.3, kontrast_test.dart).
          if (!name.contains('-banner-')) {
            expect(bundle.nav.fields[name], color, reason: '$id $name');
          }
        }
      }
    });

    test('kod: Tomorrow Night z codeBlockDark, github w jasnych', () {
      final rules = _obj(_obj(tokens['codeBlockDark'])['rules']);
      Color rule(String selector, String prop) =>
          _css(_obj(rules[selector])[prop]! as String);
      final code = RcThemes.dark().code;
      expect(code.background, rule('.hljs', 'background'));
      expect(code.text, rule('.hljs', 'color'));
      expect(
        code.selection,
        rule('.hljs span::selection, .hljs::selection', 'background'),
      );
      // Reguła, której lista selektorów zawiera dokładnie [selector].
      Color sel(String selector) => rule(
        rules.keys.firstWhere(
          (k) => k.split(',').map((s) => s.trim()).contains(selector),
        ),
        'color',
      );
      expect(code.title, sel('div.rcx-box span.hljs-title'));
      expect(code.comment, sel('.hljs-comment'));
      expect(code.number, sel('.hljs-number'));
      expect(code.deletion, sel('.hljs-deletion'));
      expect(code.string, sel('.hljs-string'));
      expect(code.addition, sel('.hljs-addition'));
      expect(code.attribute, sel('.hljs-attribute'));
      expect(code.keyword, sel('.hljs-keyword'));
      expect(code.variable, sel('.hljs-variable'));
      expect(code.builtIn, sel('.hljs-built_in'));
      expect(code.border, rcPaletteDark.strokeExtraLight);

      expect(RcThemes.black().code.background, const Color(0xFF000000));
      expect(RcThemes.light().code.background, const Color(0xFFFFFFFF));
      expect(RcThemes.light().code.text, const Color(0xFF24292E));
      expect(RcThemes.highContrast().code.text, const Color(0xFF24292E));
    });

    test('profil i skala pochodzą z metrics, kolory od nich nie zależą', () {
      final touch = RcThemes.light(metrics: RcMetrics.touch().scaled(1.5));
      expect(touch.metrics.isTouch, isTrue);
      expect(touch.metrics.scale, 1.5);
      expect(touch.colors, RcThemes.light().colors);
    });
  });

  group('canary', () {
    final canary = RcThemes.canary();
    final colors = _allColors(canary);

    test('każde pole ma unikalny, nieprzezroczysty kolor', () {
      final palette = [
        for (final f in rcColorFields) f.get(canary.colors),
        for (final v in rcButtonVariants) ...[
          v.get(canary.colors).background,
          v.get(canary.colors).backgroundHover,
          v.get(canary.colors).backgroundPress,
          v.get(canary.colors).backgroundFocus,
          v.get(canary.colors).backgroundKeyfocus,
          v.get(canary.colors).backgroundDisabled,
          v.get(canary.colors).font,
          v.get(canary.colors).fontDisabled,
        ],
      ];
      expect(palette.toSet(), hasLength(105));
      final code = canary.code.fields.entries.where((e) => e.key != 'border');
      expect({...palette, ...code.map((e) => e.value)}, hasLength(105 + 13));
      expect(colors.every((c) => c.a == 1), isTrue);
    });

    test('żaden kolor kanarka nie występuje w motywach wbudowanych', () {
      for (final id in RcThemes.ids) {
        final overlap = _allColors(RcThemes.byId(id)!).intersection(colors);
        expect(overlap, isEmpty, reason: id);
      }
    });

    test('tekst ma rozmiar 13,37', () {
      expect(canary.type.styles.values.map((s) => s.fontSize).toSet(), {
        RcThemes.canaryFontSize,
      });
    });
  });

  group('buildThemeData', () {
    test('ColorScheme według tabeli §2.3', () {
      const c = rcPaletteLight;
      final s = buildThemeData(RcThemes.light()).colorScheme;
      expect(s.brightness, Brightness.light);
      expect(s.primary, c.primary.background);
      expect(s.onPrimary, c.primary.font);
      expect(s.primaryContainer, c.statusBackgroundInfo);
      expect(s.onPrimaryContainer, c.statusFontOnInfo);
      expect(s.secondary, c.secondary.background);
      expect(s.onSecondary, c.secondary.font);
      expect(s.secondaryContainer, c.surfaceSelected);
      expect(s.onSecondaryContainer, c.fontTitlesLabels);
      expect(s.tertiary, c.surfaceFeatured);
      expect(s.onTertiary, c.fontPureWhite);
      expect(s.error, c.danger.background);
      expect(s.onError, c.danger.font);
      expect(s.errorContainer, c.statusBackgroundDanger);
      expect(s.onErrorContainer, c.statusFontOnDanger);
      expect(s.surface, c.surfaceRoom);
      expect(s.onSurface, c.fontDefault);
      expect(s.onSurfaceVariant, c.fontSecondaryInfo);
      expect(
        [
          s.surfaceContainerLowest,
          s.surfaceContainerLow,
          s.surfaceContainer,
          s.surfaceContainerHigh,
          s.surfaceContainerHighest,
        ],
        [
          c.surfaceRoom,
          c.surfaceTint,
          c.surfaceLight,
          c.surfaceNeutral,
          c.surfaceSelected,
        ],
      );
      expect(s.outline, c.strokeLight);
      expect(s.outlineVariant, c.strokeExtraLight);
      expect(s.inverseSurface, c.surfaceDark);
      expect(s.onInverseSurface, c.fontWhite);
      expect(s.inversePrimary, c.fontInfo);
      expect(s.scrim, c.surfaceOverlay);
      expect(s.shadow, const Color(0xFF000000));
      expect(s.surfaceTint, Colors.transparent);
      expect(
        buildThemeData(RcThemes.black()).colorScheme.brightness,
        Brightness.dark,
      );
      expect(
        buildThemeData(RcThemes.highContrast()).colorScheme.brightness,
        Brightness.light,
      );
    });

    test('żadne pole ColorScheme nie jest wartością domyślną Material', () {
      final canary = RcThemes.canary();
      final scheme = buildThemeData(canary).colorScheme;
      final defaults = _schemeColors(ThemeData(useMaterial3: true).colorScheme);
      final fields = _schemeColors(scheme);
      expect(fields.length, greaterThan(45));
      // Dwa pola celowo stałe (tabela §2.3): czerń cienia i brak zabarwienia.
      const fixed = {'shadow', 'surfaceTint'};
      final allowed = _allColors(canary);
      for (final MapEntry(key: name, value: color) in fields.entries) {
        if (fixed.contains(name)) continue;
        expect(allowed, contains(color), reason: '$name spoza motywu');
        expect(
          color,
          isNot(defaults[name]),
          reason: '$name = domyślny Material',
        );
      }
    });

    test('żaden kolor ThemeData nie jest spoza motywu', () {
      final canary = RcThemes.canary();
      final allowed = {..._allColors(canary), Colors.transparent};
      final theme = buildThemeData(canary);
      final colors = {
        for (final p in theme.toDiagnosticsNode().getProperties())
          if (p.value case final Color c) p.name!: c,
      };
      expect(colors.length, greaterThan(15));
      for (final MapEntry(key: name, value: color) in colors.entries) {
        // Czerń cienia jak ColorScheme.shadow (tabela §2.3).
        if (name == 'shadowColor') {
          expect(color, theme.colorScheme.shadow);
          continue;
        }
        expect(allowed, contains(color), reason: '$name spoza motywu');
      }
    });

    test('tekst, tła i rozszerzenia z motywu', () {
      final bundle = RcThemes.dark();
      final t = buildThemeData(bundle);
      expect(t.useMaterial3, isTrue);
      expect(t.scaffoldBackgroundColor, rcPaletteDark.surfaceRoom);
      expect(t.dividerColor, rcPaletteDark.strokeExtraLight);
      expect(t.hoverColor, rcPaletteDark.surfaceHover);
      expect(t.focusColor, Colors.transparent);
      expect(t.textTheme.bodyMedium!.fontSize, 14);
      expect(t.textTheme.bodyMedium!.color, rcPaletteDark.fontDefault);
      expect(t.textTheme.bodyMedium!.fontFamily, rcInterFamily);
      expect(t.textTheme.displayLarge!.fontSize, 48);
      expect(t.textTheme.labelSmall!.fontSize, 10);
      expect(t.extension<RcColors>(), rcPaletteDark);
      expect(t.extension<RcNavTheme>(), bundle.nav);
      expect(t.extension<RcCodeColors>(), bundle.code);
      expect(t.extension<RcTypography>(), bundle.type);
      expect(t.extension<RcMetrics>(), bundle.metrics);
      expect(t.extension<RcShadows>(), RcShadows.fromColors(rcPaletteDark));
    });

    test('ripple tylko na dotyku', () {
      final desktop = buildThemeData(RcThemes.light());
      final touch = buildThemeData(RcThemes.light(metrics: RcMetrics.touch()));
      expect(desktop.splashFactory, NoSplash.splashFactory);
      expect(touch.splashFactory, InkRipple.splashFactory);
      expect(touch.materialTapTargetSize, MaterialTapTargetSize.padded);
    });

    test('przejście motywów interpoluje rozszerzenia', () {
      final a = buildThemeData(RcThemes.light());
      final b = buildThemeData(RcThemes.dark());
      final mid = ThemeData.lerp(a, b, .5);
      expect(
        mid.extension<RcColors>()!.surfaceRoom,
        Color.lerp(rcPaletteLight.surfaceRoom, rcPaletteDark.surfaceRoom, .5),
      );
    });
  });

  group('RcNavScope', () {
    Future<(RcColors, ColorScheme, RcColors)> pumpScope(
      WidgetTester tester,
      RcThemeBundle bundle,
    ) async {
      late RcColors outside;
      late RcColors inside;
      late ColorScheme insideScheme;
      await tester.pumpWidget(
        Theme(
          data: buildThemeData(bundle),
          child: Builder(
            builder: (context) {
              outside = RcColors.of(context);
              return RcNavScope(
                child: RcNavScope(
                  child: Builder(
                    builder: (context) {
                      inside = RcColors.of(context);
                      insideScheme = Theme.of(context).colorScheme;
                      return const SizedBox.shrink();
                    },
                  ),
                ),
              );
            },
          ),
        ),
      );
      return (outside, insideScheme, inside);
    }

    testWidgets('podmienia paletę na paletę nawigacji', (tester) async {
      final (outside, scheme, inside) = await pumpScope(
        tester,
        RcThemes.light(),
      );
      expect(outside, rcPaletteLight);
      expect(inside, rcPaletteNav);
      expect(scheme.brightness, Brightness.dark);
      expect(scheme.surface, rcPaletteNav.surfaceRoom);
    });

    testWidgets('w motywie black nawigacja jest czarna', (tester) async {
      final (_, _, inside) = await pumpScope(tester, RcThemes.black());
      expect(inside.surfaceSidebar, const Color(0xFF000000));
    });

    testWidgets('zmiana motywu nie gubi stanu poddrzewa', (tester) async {
      // W black treść ma już paletę nawigacji, w light nie: drzewo musi
      // zostać takie samo.
      Widget app(RcThemeBundle bundle) => Theme(
        data: buildThemeData(bundle),
        child: const RcNavScope(child: _Stateful()),
      );
      await tester.pumpWidget(app(RcThemes.light()));
      final state = tester.state(find.byType(_Stateful));

      await tester.pumpWidget(app(RcThemes.black()));
      expect(tester.state(find.byType(_Stateful)), same(state));
      await tester.pumpWidget(app(RcThemes.dark()));
      expect(tester.state(find.byType(_Stateful)), same(state));
    });
  });

  test('RcCodeColors: copyWith i lerp', () {
    final a = RcThemes.light().code;
    final b = RcThemes.dark().code;
    expect(a.copyWith(), a);
    expect(a.copyWith(keyword: b.keyword).keyword, b.keyword);
    expect(a.copyWith(keyword: b.keyword).title, a.title);
    expect(a.lerp(b, 0), a);
    expect(a.lerp(b, 1), b);
    expect(a.lerp(null, .5), same(a));
  });

  test('RcNavTheme: copyWith i lerp', () {
    final a = RcThemes.light().nav;
    final b = RcThemes.black().nav;
    expect(a.copyWith(), a);
    expect(a.copyWith(link: b.link).link, b.link);
    expect(a.lerp(b, 0), a);
    expect(a.lerp(b, 1), b);
    expect(a.lerp(null, .5), same(a));
    expect(a.lerp(b, .5).colors, rcPaletteNav.lerp(rcPaletteBlack, .5));
  });

  test('RcThemeBundle: copyWith i ==', () {
    final a = RcThemes.light();
    expect(a.copyWith(), a);
    expect(a.copyWith().hashCode, a.hashCode);
    expect(a.copyWith(id: 'x'), isNot(a));
    expect(RcThemes.light(), a);
  });
}

class _Stateful extends StatefulWidget {
  const _Stateful();

  @override
  State<_Stateful> createState() => _StatefulState();
}

class _StatefulState extends State<_Stateful> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
