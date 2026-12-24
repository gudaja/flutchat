import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  final type = RcTypography.standard();

  test('15 stopni skali zgodnych z tokens.json', () {
    final tokens = jsonDecode(
      File('../../docs/design/tokens.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final scale =
        (tokens['typography']! as Map<String, Object?>)['fontScale']!
            as Map<String, Object?>;
    expect(scale, hasLength(15));
    for (final MapEntry(key: name, value: spec) in scale.entries) {
      final s = spec! as Map<String, Object?>;
      final style = type.styles[name]!;
      final size = (s['fontSize']! as num).toDouble();
      expect(style.fontSize, size, reason: name);
      expect(style.height! * size, closeTo(s['lineHeight']! as num, 1e-9));
      expect(style.fontWeight!.value, s['fontWeight'], reason: name);
      expect(style.letterSpacing, (s['letterSpacing']! as num).toDouble());
    }
  });

  test('Inter z pakietu, fonty zapasowe bez przedrostka pakietu', () {
    for (final MapEntry(key: name, value: s) in type.styles.entries) {
      if (name.startsWith('mono')) {
        expect(s.fontFamily, rcMonoFamily);
        expect(s.fontFamilyFallback, rcMonoFallback);
      } else {
        expect(s.fontFamily, 'packages/rc_ui/Inter', reason: name);
        expect(s.fontFamilyFallback, isNot(contains('Inter')));
        expect(s.fontFamilyFallback!.first, '-apple-system');
      }
      expect(s.color, isNull, reason: 'styl $name nie ma koloru');
      expect(s.leadingDistribution, TextLeadingDistribution.even);
    }
  });

  test('Linux: kolorowe emoji z Noto Color Emoji za Inter, inne bez zmian', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final linux = RcTypography.standard();
    final linuxTheme = buildThemeData(RcThemes.light());
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final windows = RcTypography.standard();
    debugDefaultTargetPlatformOverride = null;
    for (final MapEntry(key: name, value: s) in linux.styles.entries) {
      if (name.startsWith('mono')) continue;
      // Cyfry, # i * ma Inter, więc nie biorą wersji emoji.
      expect(s.fontFamily, 'packages/rc_ui/Inter', reason: name);
      expect(s.fontFamilyFallback, ['Noto Color Emoji', ...rcSansFallback]);
      expect(windows.styles[name]!.fontFamilyFallback, rcSansFallback);
    }
    expect(
      linuxTheme.textTheme.bodyMedium!.fontFamilyFallback!.first,
      'Noto Color Emoji',
    );
  });

  test(
    'znak emoji nie z Inter (tam ❤ jest czarno-białe) na każdym systemie',
    () {
      final style = RcTypography.standard().p2;
      String? family(TargetPlatform platform) {
        debugDefaultTargetPlatformOverride = platform;
        final emoji = rcEmojiStyle(style);
        debugDefaultTargetPlatformOverride = null;
        expect(emoji.fontSize, style.fontSize);
        return emoji.fontFamily;
      }

      expect(family(TargetPlatform.linux), 'Noto Color Emoji');
      expect(family(TargetPlatform.android), 'Noto Color Emoji');
      expect(family(TargetPlatform.iOS), 'Apple Color Emoji');
      expect(family(TargetPlatform.macOS), 'Apple Color Emoji');
      expect(family(TargetPlatform.windows), 'Segoe UI Emoji');
    },
  );

  test('web: ❤ z kroju emoji, nie czarne z Inter (jak na Linuksie)', () {
    for (final platform in TargetPlatform.values) {
      expect(
        rcEmojiFamily(platform, web: true),
        'Noto Color Emoji',
        reason: '$platform',
      );
    }
    expect(rcEmojiFamily(TargetPlatform.linux, web: false), 'Noto Color Emoji');
  });

  test('zwykły tekst dostaje krój emoji tylko na znakach z wariantem', () {
    final style = RcTypography.standard().p2;
    const text = 'Emoji 😀 ❤️ 1️⃣ ❤️‍🔥 #1 ❤ koniec';
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final linux = rcTextWithEmoji(text, style);
    final plain = rcTextWithEmoji('bez emoji', style);
    debugDefaultTargetPlatformOverride = TargetPlatform.fuchsia;
    final other = rcTextWithEmoji(text, style);
    debugDefaultTargetPlatformOverride = null;
    expect(linux.toPlainText(), text);
    final emoji = [
      for (final span in linux.children!.cast<TextSpan>())
        if (span.style?.fontFamily == 'Noto Color Emoji') span.text,
    ];
    expect(emoji, ['❤️', '1️⃣', '❤️‍🔥']);
    expect(plain.children, isNull);
    expect(other.children, isNull);
    expect(other.style, style);
  });

  test('style kodu 13/20', () {
    expect(type.mono.fontSize, 13);
    expect(type.mono.fontWeight, FontWeight.w600);
    expect(type.monoBlock.height! * 13, closeTo(20, 1e-9));
  });

  test('copyWith zmienia tylko wskazany styl', () {
    const probe = TextStyle(fontSize: 99);
    final changed = type.copyWith(c2: probe);
    for (final MapEntry(key: name, value: s) in changed.styles.entries) {
      expect(s, name == 'c2' ? probe : type.styles[name]);
    }
    expect(type.copyWith(), type);
  });

  test('map zmienia wszystkie style', () {
    final big = type.map((s) => s.copyWith(fontSize: 13.37));
    expect(big.styles.values.map((s) => s.fontSize).toSet(), {13.37});
  });

  test('lerp', () {
    final other = type.map((s) => s.copyWith(fontSize: s.fontSize! * 2));
    expect(type.lerp(other, 0), type);
    expect(type.lerp(other, 1), other);
    expect(type.lerp(null, .5), same(type));
    expect(type.lerp(other, .5).p2.fontSize, 21);
  });
}
