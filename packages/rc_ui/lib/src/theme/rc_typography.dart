import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';

/// Rodzina Inter z pakietu rc_ui.
///
/// Nazwę z przedrostkiem podajemy wprost zamiast `package: 'rc_ui'`, bo
/// `TextStyle` dodałby ten przedrostek także do fontów zapasowych systemu.
const rcInterFamily = 'packages/rc_ui/Inter';

/// Fonty zapasowe z `tokens.json` -> `typography.fontFamily.sans` (bez Inter).
const rcSansFallback = [
  '-apple-system',
  'BlinkMacSystemFont',
  'Segoe UI',
  'Roboto',
  'Oxygen',
  'Ubuntu',
  'Cantarell',
  'Helvetica Neue',
  'Apple Color Emoji',
  'Segoe UI Emoji',
  'Segoe UI Symbol',
  'Meiryo UI',
  'Arial',
  'sans-serif',
];

/// [rcSansFallback] dla bieżącej platformy. Linux nie ma żadnego kolorowego kroju emoji
/// z listy oryginału, a system podsuwa wtedy czarno-białe znaki: Noto Color Emoji idzie
/// przed resztą listy. Jest za Inter, więc cyfry, `#`, `*` i tekst zostają w Inter.
List<String> get rcSansFallbackOfPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.linux
    ? const [_linuxEmojiFamily, ...rcSansFallback]
    : rcSansFallback;

/// Styl samego znaku emoji: znak, który ma też Inter (np. ❤️ ze znakiem wyboru wariantu),
/// inaczej wyszedłby czarno-biały z Inter. Krój z [rcEmojiFamily].
TextStyle rcEmojiStyle(TextStyle style) =>
    switch (rcEmojiFamily(defaultTargetPlatform)) {
      final family? => style.copyWith(fontFamily: family),
      null => style,
    };

/// Krój znaku emoji na [platform]. Linux: wprost z Noto Color Emoji; Android: rodzina bez
/// takiej nazwy, więc znak bierze domyślny krój systemu, a gdy go nie ma (❤), kolorowy krój
/// emoji z listy zapasowej systemu; iOS i macOS: Apple Color Emoji; Windows: Segoe UI Emoji.
/// Web ([web]): przeglądarka nie daje krojów systemu, a silnik Fluttera dociąga Noto Color
/// Emoji tylko dla znaków, których nie ma żaden krój stylu. Nazwa spoza zarejestrowanych
/// krojów wyłącza Inter, więc ❤ też idzie z dociągniętego kroju emoji, w kolorze jak na
/// Linuksie (nie czarny z Inter).
@visibleForTesting
String? rcEmojiFamily(TargetPlatform platform, {bool web = kIsWeb}) => web
    ? _linuxEmojiFamily
    : switch (platform) {
        TargetPlatform.linux || TargetPlatform.android => _linuxEmojiFamily,
        TargetPlatform.iOS || TargetPlatform.macOS => 'Apple Color Emoji',
        TargetPlatform.windows => 'Segoe UI Emoji',
        TargetPlatform.fuchsia => null,
      };

const _linuxEmojiFamily = 'Noto Color Emoji';

/// Zwykły tekst (podgląd, cytat), w którym znaki ze znakiem wyboru wariantu emoji (❤️, ☺️,
/// 1️⃣, razem z sekwencjami ZWJ) dostają [rcEmojiStyle]; resztę emoji fonty zapasowe
/// i tak rysują w kolorze.
TextSpan rcTextWithEmoji(String text, TextStyle style) {
  final emoji = rcEmojiStyle(style);
  if (identical(emoji, style)) return TextSpan(text: text, style: style);
  final spans = <TextSpan>[];
  var start = 0;
  for (final match in _variantEmoji.allMatches(text)) {
    if (match.start > start) {
      spans.add(TextSpan(text: text.substring(start, match.start)));
    }
    spans.add(TextSpan(text: match[0], style: emoji));
    start = match.end;
  }
  if (spans.isEmpty) return TextSpan(text: text, style: style);
  if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
  return TextSpan(style: style, children: spans);
}

final _variantEmoji = RegExp(
  r'.\uFE0F\u20E3?(?:\u200D.\uFE0F?)*',
  unicode: true,
);

/// Krój kodu z `tokens.json` -> `typography.fontFamily.mono`.
const rcMonoFamily = 'Menlo';

/// Pozostałe kroje kodu w kolejności z oryginału.
const rcMonoFallback = [
  'Monaco',
  'Consolas',
  'Liberation Mono',
  'Courier New',
  'monospace',
];

TextStyle _sans(double size, double lineHeight, FontWeight weight) => TextStyle(
  fontFamily: rcInterFamily,
  fontFamilyFallback: rcSansFallbackOfPlatform,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
  letterSpacing: 0,
  // Wysokość linii jak w CSS: dodatkowa przestrzeń po równo nad i pod tekstem.
  leadingDistribution: TextLeadingDistribution.even,
);

TextStyle _mono(double size, double lineHeight, FontWeight weight) => TextStyle(
  fontFamily: rcMonoFamily,
  fontFamilyFallback: rcMonoFallback,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
  letterSpacing: 0,
  leadingDistribution: TextLeadingDistribution.even,
);

/// Skala typografii fuselage (hero…micro) i style kodu.
///
/// Style nie mają koloru; kolor nadaje komponent z [ThemeData.extensions]
/// (`RcColors`). Rozmiar zmienia `MediaQuery.textScaler`, nie ta klasa.
@immutable
final class RcTypography extends ThemeExtension<RcTypography> {
  const RcTypography({
    required this.hero,
    required this.h1,
    required this.h2,
    required this.h3,
    required this.h4,
    required this.h5,
    required this.p1,
    required this.p1m,
    required this.p1b,
    required this.p2,
    required this.p2m,
    required this.p2b,
    required this.c1,
    required this.c2,
    required this.micro,
    required this.mono,
    required this.monoBlock,
    required this.messageBodyTouch,
    required this.messageNameTouch,
    required this.messageTimeTouch,
  });

  /// Wartości z `tokens.json` -> `typography.fontScale`.
  factory RcTypography.standard() => RcTypography(
    hero: _sans(48, 64, FontWeight.w800),
    h1: _sans(32, 40, FontWeight.w700),
    h2: _sans(24, 32, FontWeight.w700),
    h3: _sans(20, 28, FontWeight.w700),
    h4: _sans(16, 24, FontWeight.w700),
    h5: _sans(14, 20, FontWeight.w700),
    p1: _sans(16, 24, FontWeight.w400),
    p1m: _sans(16, 24, FontWeight.w500),
    p1b: _sans(16, 24, FontWeight.w700),
    p2: _sans(14, 20, FontWeight.w400),
    p2m: _sans(14, 20, FontWeight.w500),
    p2b: _sans(14, 20, FontWeight.w700),
    c1: _sans(12, 16, FontWeight.w400),
    c2: _sans(12, 16, FontWeight.w700),
    micro: _sans(10, 12, FontWeight.w700),
    // Kod inline (13/20, 600) i blok kodu (13/20, 400) z pomiaru DOM.
    mono: _mono(13, 20, FontWeight.w600),
    monoBlock: _mono(13, 20, FontWeight.w400),
    // Wiadomość na dotyku jak w kliencie RN (`containers/message/styles.ts`).
    messageBodyTouch: _sans(16, 22, FontWeight.w400),
    messageNameTouch: _sans(16, 22, FontWeight.w600),
    messageTimeTouch: _sans(13, 18, FontWeight.w400),
  );

  /// Typografia z najbliższego [Theme].
  static RcTypography of(BuildContext context) =>
      Theme.of(context).extension<RcTypography>() ??
      (throw FlutterError('Brak RcTypography w motywie: użyj buildThemeData.'));

  final TextStyle hero;
  final TextStyle h1;
  final TextStyle h2;
  final TextStyle h3;
  final TextStyle h4;
  final TextStyle h5;
  final TextStyle p1;
  final TextStyle p1m;
  final TextStyle p1b;
  final TextStyle p2;
  final TextStyle p2m;
  final TextStyle p2b;
  final TextStyle c1;
  final TextStyle c2;
  final TextStyle micro;

  /// Kod inline.
  final TextStyle mono;

  /// Blok kodu.
  final TextStyle monoBlock;

  /// Treść wiadomości w profilu dotykowym (na desktopie [p2]).
  final TextStyle messageBodyTouch;

  /// Autor wiadomości w profilu dotykowym (na desktopie [p2b]).
  final TextStyle messageNameTouch;

  /// Godzina wiadomości w profilu dotykowym (na desktopie [c1]).
  final TextStyle messageTimeTouch;

  /// Wszystkie style z nazwami, w kolejności skali.
  Map<String, TextStyle> get styles => {
    'hero': hero,
    'h1': h1,
    'h2': h2,
    'h3': h3,
    'h4': h4,
    'h5': h5,
    'p1': p1,
    'p1m': p1m,
    'p1b': p1b,
    'p2': p2,
    'p2m': p2m,
    'p2b': p2b,
    'c1': c1,
    'c2': c2,
    'micro': micro,
    'mono': mono,
    'monoBlock': monoBlock,
    'messageBodyTouch': messageBodyTouch,
    'messageNameTouch': messageNameTouch,
    'messageTimeTouch': messageTimeTouch,
  };

  /// Ta sama zmiana zastosowana do każdego stylu.
  RcTypography map(TextStyle Function(TextStyle style) f) => RcTypography(
    hero: f(hero),
    h1: f(h1),
    h2: f(h2),
    h3: f(h3),
    h4: f(h4),
    h5: f(h5),
    p1: f(p1),
    p1m: f(p1m),
    p1b: f(p1b),
    p2: f(p2),
    p2m: f(p2m),
    p2b: f(p2b),
    c1: f(c1),
    c2: f(c2),
    micro: f(micro),
    mono: f(mono),
    monoBlock: f(monoBlock),
    messageBodyTouch: f(messageBodyTouch),
    messageNameTouch: f(messageNameTouch),
    messageTimeTouch: f(messageTimeTouch),
  );

  @override
  RcTypography copyWith({
    TextStyle? hero,
    TextStyle? h1,
    TextStyle? h2,
    TextStyle? h3,
    TextStyle? h4,
    TextStyle? h5,
    TextStyle? p1,
    TextStyle? p1m,
    TextStyle? p1b,
    TextStyle? p2,
    TextStyle? p2m,
    TextStyle? p2b,
    TextStyle? c1,
    TextStyle? c2,
    TextStyle? micro,
    TextStyle? mono,
    TextStyle? monoBlock,
    TextStyle? messageBodyTouch,
    TextStyle? messageNameTouch,
    TextStyle? messageTimeTouch,
  }) => RcTypography(
    hero: hero ?? this.hero,
    h1: h1 ?? this.h1,
    h2: h2 ?? this.h2,
    h3: h3 ?? this.h3,
    h4: h4 ?? this.h4,
    h5: h5 ?? this.h5,
    p1: p1 ?? this.p1,
    p1m: p1m ?? this.p1m,
    p1b: p1b ?? this.p1b,
    p2: p2 ?? this.p2,
    p2m: p2m ?? this.p2m,
    p2b: p2b ?? this.p2b,
    c1: c1 ?? this.c1,
    c2: c2 ?? this.c2,
    micro: micro ?? this.micro,
    mono: mono ?? this.mono,
    monoBlock: monoBlock ?? this.monoBlock,
    messageBodyTouch: messageBodyTouch ?? this.messageBodyTouch,
    messageNameTouch: messageNameTouch ?? this.messageNameTouch,
    messageTimeTouch: messageTimeTouch ?? this.messageTimeTouch,
  );

  @override
  RcTypography lerp(RcTypography? other, double t) {
    if (other == null || identical(this, other)) return this;
    TextStyle l(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t)!;
    return RcTypography(
      hero: l(hero, other.hero),
      h1: l(h1, other.h1),
      h2: l(h2, other.h2),
      h3: l(h3, other.h3),
      h4: l(h4, other.h4),
      h5: l(h5, other.h5),
      p1: l(p1, other.p1),
      p1m: l(p1m, other.p1m),
      p1b: l(p1b, other.p1b),
      p2: l(p2, other.p2),
      p2m: l(p2m, other.p2m),
      p2b: l(p2b, other.p2b),
      c1: l(c1, other.c1),
      c2: l(c2, other.c2),
      micro: l(micro, other.micro),
      mono: l(mono, other.mono),
      monoBlock: l(monoBlock, other.monoBlock),
      messageBodyTouch: l(messageBodyTouch, other.messageBodyTouch),
      messageNameTouch: l(messageNameTouch, other.messageNameTouch),
      messageTimeTouch: l(messageTimeTouch, other.messageTimeTouch),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcTypography &&
          other.hero == hero &&
          other.h1 == h1 &&
          other.h2 == h2 &&
          other.h3 == h3 &&
          other.h4 == h4 &&
          other.h5 == h5 &&
          other.p1 == p1 &&
          other.p1m == p1m &&
          other.p1b == p1b &&
          other.p2 == p2 &&
          other.p2m == p2m &&
          other.p2b == p2b &&
          other.c1 == c1 &&
          other.c2 == c2 &&
          other.micro == micro &&
          other.mono == mono &&
          other.monoBlock == monoBlock &&
          other.messageBodyTouch == messageBodyTouch &&
          other.messageNameTouch == messageNameTouch &&
          other.messageTimeTouch == messageTimeTouch;

  @override
  int get hashCode => Object.hashAll(styles.values);
}
