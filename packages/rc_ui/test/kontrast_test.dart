import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

Color _hex(String hex) {
  var h = hex.substring(1);
  if (h.length == 3) h = h.split('').map((c) => c * 2).join();
  final alpha = h.length == 8 ? h.substring(6, 8) : 'ff';
  return Color(int.parse('$alpha${h.substring(0, 6)}', radix: 16));
}

void main() {
  final pairs = [
    ...kRequiredTextPairs,
    ...kRequiredLargeTextPairs,
    ...kRequiredUiPairs,
    ...kRequiredFocusPairs,
  ];

  test('wyniki zgodne z kontrast.py dla wszystkich par z kontrast.json', () {
    final json = jsonDecode(
      File('../../docs/design/kontrast.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final rows = (json['pairs']! as List<Object?>).cast<Map<String, Object?>>();
    expect(rows, hasLength(196));
    for (final r in rows) {
      final ratio = contrastRatio(
        _hex(r['fgHex']! as String),
        _hex(r['bgHex']! as String),
      );
      expect(
        ratio,
        closeTo((r['ratio']! as num).toDouble(), .01),
        reason: '${r['set']} ${r['theme']} ${r['id']}',
      );
    }
  });

  test('kolor z alfą jest najpierw nakładany na tło', () {
    const white = Color(0xFFFFFFFF);
    // 0x80 = 128/255; 255·(1 − 128/255) = 127 na każdym kanale.
    expect(
      contrastRatio(const Color(0x80000000), white),
      contrastRatio(const Color(0xFF7F7F7F), white),
    );
    expect(contrastRatio(white, white), 1);
    expect(contrastRatio(const Color(0xFF000000), white), closeTo(21, 1e-9));
  });

  test('poziomy WCAG', () {
    expect(WcagLevel.of(2.99), WcagLevel.fail);
    expect(WcagLevel.of(3), WcagLevel.aaLarge);
    expect(WcagLevel.of(4.5), WcagLevel.aa);
    expect(WcagLevel.of(7), WcagLevel.aaa);
  });

  test('identyfikatory par są unikalne', () {
    expect(pairs.map((p) => p.id).toSet(), hasLength(pairs.length));
  });

  test('high-contrast spełnia AA we wszystkich parach, bez wyjątków', () {
    final b = RcThemes.highContrast();
    final failing = [
      for (final p in pairs)
        if (!p.passes(b)) '${p.id} ${p.ratio(b).toStringAsFixed(2)}',
    ];
    expect(failing, isEmpty);
    expect(
      kAcceptedOriginalExceptions.keys.where((k) => k.startsWith('high')),
      isEmpty,
    );
  });

  for (final id in ['light', 'dark', 'black']) {
    test('$id: poniżej progu tylko przyjęte wyjątki', () {
      final b = RcThemes.byId(id)!;
      final failing = {
        for (final p in pairs)
          if (!p.passes(b)) '$id/${p.id}',
      };
      final accepted = kAcceptedOriginalExceptions.keys
          .where((k) => k.startsWith('$id/'))
          .toSet();
      // Równość: także żaden wyjątek nie jest już zbędny.
      expect(failing, accepted);
    });
  }

  test('każdy wyjątek ma uzasadnienie', () {
    for (final MapEntry(key: k, value: why)
        in kAcceptedOriginalExceptions.entries) {
      expect(why.trim(), isNotEmpty, reason: k);
    }
  });

  group('poprawki z §4.3', () {
    test(
      'badge warning: ciemny tekst w light, biały w dark i high-contrast',
      () {
        expect(
          RcThemes.light().components.badgeWarningFont,
          rcPaletteLight.fontTitlesLabels,
        );
        expect(
          RcThemes.dark().components.badgeWarningFont,
          rcPaletteDark.fontPureWhite,
        );
        expect(
          RcThemes.highContrast().components.badgeWarningFont,
          rcPaletteHighContrast.fontPureWhite,
        );
        expect(
          RcThemes.light().nav.components.badgeWarningFont,
          rcPaletteNav.fontPureWhite,
        );
      },
    );

    test('ramka pola: strokeDark tylko w high-contrast', () {
      expect(
        RcThemes.highContrast().components.inputBorder,
        rcPaletteHighContrast.strokeDark,
      );
      expect(
        RcThemes.light().components.inputBorder,
        rcPaletteLight.strokeLight,
      );
      final input = buildThemeData(RcThemes.highContrast())
          .inputDecorationTheme;
      expect(
        input.enabledBorder!.borderSide.color,
        rcPaletteHighContrast.strokeDark,
      );
    });

    test('banery nawigacji w kolorach palety light; success g900 w HC', () {
      for (final b in [RcThemes.light(), RcThemes.dark(), RcThemes.black()]) {
        expect(b.nav.bannerBackgroundInfo, rcPaletteLight.statusBackgroundInfo);
        expect(b.nav.bannerColorDanger, rcPaletteLight.statusFontOnDanger);
        expect(b.nav.bannerColorSuccess, rcPaletteLight.statusFontOnSuccess);
      }
      expect(
        RcThemes.highContrast().nav.bannerColorSuccess,
        const Color(0xFF106D4F),
      );
    });

    test('licznik reakcji i godzina na hover: fontDefault', () {
      for (final id in RcThemes.ids) {
        final b = RcThemes.byId(id)!;
        expect(b.components.reactionCount, b.colors.fontDefault);
        expect(b.components.messageTimeHover, b.colors.fontDefault);
      }
    });

    test(
      'pierścień fokusu: kolor ramki fokusu tylko w high-contrast (A11Y-05)',
      () {
        final hc = RcThemes.highContrast();
        expect(
          hc.colors.shadowHighlight,
          rcPaletteHighContrast.strokeHighlight,
        );
        expect(hc.nav.colors.strokeHighlight, rcPaletteNav.shadowHighlight);
        // Pozostałe motywy z wartościami oryginału.
        expect(
          RcThemes.light().colors.shadowHighlight,
          rcPaletteLight.shadowHighlight,
        );
        expect(
          RcThemes.light().nav.colors.strokeHighlight,
          rcPaletteNav.strokeHighlight,
        );
        expect(RcThemes.dark().colors, rcPaletteDark);
        // Każda para fokusu, sterowania i dużego tekstu jest sprawdzana.
        expect(kRequiredFocusPairs, isNotEmpty);
        expect(
          kRequiredLargeTextPairs.every((p) => p.kind.threshold == 3),
          isTrue,
        );
        expect(kRequiredFocusPairs.every((p) => p.kind.threshold == 3), isTrue);
      },
    );

    test('obwódka kropek statusu tylko w high-contrast', () {
      expect(
        RcThemes.light().components.statusBulletBorder,
        Colors.transparent,
      );
      expect(
        RcThemes.highContrast().nav.components.statusBulletBorder,
        rcPaletteNav.fontTitlesLabels,
      );
    });
  });

  test('RcComponentColors: copyWith i lerp', () {
    final a = RcThemes.light().components;
    final b = RcThemes.dark().components;
    expect(a.copyWith(), a);
    expect(a.copyWith(inputBorder: b.inputBorder).inputBorder, b.inputBorder);
    expect(a.copyWith(inputBorder: b.inputBorder).badgeFont, a.badgeFont);
    expect(a.lerp(b, 0), a);
    expect(a.lerp(b, 1), b);
    expect(a.lerp(null, .5), same(a));
    expect(a.hashCode, a.copyWith().hashCode);
  });
}
