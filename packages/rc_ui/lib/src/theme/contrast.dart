import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/rc_theme_data.dart';

/// Kontrast WCAG 2.x dwóch kolorów (luminancja sRGB).
///
/// Kolor z alfą najpierw nakładamy na tło, kanały zaokrąglamy do 8 bitów, jak
/// przeglądarka i `docs/design/scripts/kontrast.py`.
double contrastRatio(Color foreground, Color background) {
  final bg = _rgb8(background);
  final fg = foreground.a < 1
      ? _over(_rgb8(foreground), foreground.a, bg)
      : _rgb8(foreground);
  final l1 = _luminance(fg);
  final l2 = _luminance(bg);
  return (math.max(l1, l2) + .05) / (math.min(l1, l2) + .05);
}

typedef _Rgb = (int, int, int);

_Rgb _rgb8(Color c) =>
    ((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());

_Rgb _over(_Rgb fg, double alpha, _Rgb bg) {
  int ch(int f, int b) => _roundHalfEven(f * alpha + b * (1 - alpha));
  return (ch(fg.$1, bg.$1), ch(fg.$2, bg.$2), ch(fg.$3, bg.$3));
}

// Zaokrąglenie jak `round()` w Pythonie, żeby wyniki zgadzały się z kontrast.py.
int _roundHalfEven(double v) {
  final floor = v.floorToDouble();
  final diff = v - floor;
  if (diff > .5 || (diff == .5 && floor % 2 != 0)) return floor.toInt() + 1;
  return floor.toInt();
}

double _luminance(_Rgb c) {
  double ch(int v) {
    final s = v / 255;
    return s <= .04045
        ? s / 12.92
        : math.pow((s + .055) / 1.055, 2.4).toDouble();
  }

  return .2126 * ch(c.$1) + .7152 * ch(c.$2) + .0722 * ch(c.$3);
}

/// Poziom WCAG dla zwykłego tekstu.
enum WcagLevel {
  fail,

  /// ≥ 3: duży tekst i elementy interfejsu (1.4.11).
  aaLarge,

  /// ≥ 4,5
  aa,

  /// ≥ 7
  aaa;

  static WcagLevel of(double ratio) => switch (ratio) {
    >= 7 => aaa,
    >= 4.5 => aa,
    >= 3 => aaLarge,
    _ => fail,
  };
}

/// Rodzaj pary: tekst (próg 4,5), duży tekst (3,0: od 24 px albo od 18,66 px
/// pogrubiony), element sterujący i pierścień fokusu (3,0, WCAG 1.4.11).
enum RcContrastKind {
  text(4.5),
  large(3),
  ui(3),
  focus(3);

  const RcContrastKind(this.threshold);

  final double threshold;
}

/// Para kolorów z realnego użycia w komponentach.
final class RcContrastPair {
  const RcContrastPair(this.id, this.kind, this.fg, this.bg, this.usage);

  /// Identyfikator jak w `kontrast.py` (pary sidebara z przedrostkiem `sb-`,
  /// kodu z przedrostkiem `code-`).
  final String id;
  final RcContrastKind kind;
  final Color Function(RcThemeBundle b) fg;
  final Color Function(RcThemeBundle b) bg;
  final String usage;

  double ratio(RcThemeBundle b) => contrastRatio(fg(b), bg(b));

  bool passes(RcThemeBundle b) => ratio(b) >= kind.threshold;
}

const _text = RcContrastKind.text;
const _large = RcContrastKind.large;
const _ui = RcContrastKind.ui;
const _focus = RcContrastKind.focus;

/// Pary tekstu: lista z `kontrast.py` z rolami flutchat, pasek boczny
/// i blok kodu. Bez `font-annotation`: nie używamy go do tekstu, tylko do
/// ikon dekoracyjnych (2,56 w motywie jasnym).
final List<RcContrastPair> kRequiredTextPairs = [
  RcContrastPair(
    'body-on-room',
    _text,
    (b) => b.colors.fontDefault,
    (b) => b.colors.surfaceRoom,
    'treść wiadomości',
  ),
  RcContrastPair(
    'title-on-room',
    _text,
    (b) => b.colors.fontTitlesLabels,
    (b) => b.colors.surfaceRoom,
    'autor, tytuły',
  ),
  RcContrastPair(
    'time-on-room',
    _text,
    (b) => b.colors.fontSecondaryInfo,
    (b) => b.colors.surfaceRoom,
    'godzina',
  ),
  RcContrastPair(
    'time-on-hover',
    _text,
    (b) => b.components.messageTimeHover,
    (b) => b.colors.surfaceHover,
    'godzina na podświetlonym wierszu',
  ),
  RcContrastPair(
    'hint-on-room',
    _text,
    (b) => b.colors.fontHint,
    (b) => b.colors.surfaceRoom,
    'podpowiedzi, placeholder',
  ),
  RcContrastPair(
    'hint-on-hover',
    _text,
    (b) => b.components.reactionCount,
    (b) => b.colors.surfaceHover,
    'licznik w dymku reakcji',
  ),
  RcContrastPair(
    'info-on-room',
    _text,
    (b) => b.colors.fontInfo,
    (b) => b.colors.surfaceRoom,
    'link',
  ),
  RcContrastPair(
    'danger-on-room',
    _text,
    (b) => b.colors.fontDanger,
    (b) => b.colors.surfaceRoom,
    'nieprzeczytane, błędy',
  ),
  RcContrastPair(
    'mention-me-on-room',
    _text,
    (b) => b.colors.statusFontOnDanger,
    (b) => b.colors.surfaceRoom,
    'wzmianka o mnie',
  ),
  RcContrastPair(
    'mention-other-on-room',
    _text,
    (b) => b.colors.statusFontOnWarning,
    (b) => b.colors.surfaceRoom,
    'wzmianka o innej osobie',
  ),
  RcContrastPair(
    'mention-all-on-room',
    _text,
    (b) => b.colors.statusFontOnService1,
    (b) => b.colors.surfaceRoom,
    '@all/@here',
  ),
  RcContrastPair(
    'mention-channel-on-room',
    _text,
    (b) => b.colors.statusFontOnInfo,
    (b) => b.colors.surfaceRoom,
    '#kanał',
  ),
  RcContrastPair(
    'body-on-tint',
    _text,
    (b) => b.colors.fontDefault,
    (b) => b.colors.surfaceTint,
    'cytat',
  ),
  RcContrastPair(
    'body-on-neutral',
    _text,
    (b) => b.colors.fontDefault,
    (b) => b.colors.surfaceNeutral,
    'kod inline',
  ),
  RcContrastPair(
    'body-on-light',
    _text,
    (b) => b.colors.fontDefault,
    (b) => b.colors.surfaceLight,
    'kompozytor, modal, menu',
  ),
  RcContrastPair(
    'tag-on-secondary',
    _text,
    (b) => b.colors.secondary.font,
    (b) => b.colors.secondary.background,
    'tag, dymek dnia, przycisk secondary',
  ),
  RcContrastPair(
    'on-primary',
    _text,
    (b) => b.colors.primary.font,
    (b) => b.colors.primary.background,
    'przycisk primary',
  ),
  RcContrastPair(
    'on-primary-hover',
    _text,
    (b) => b.colors.primary.font,
    (b) => b.colors.primary.backgroundHover,
    'przycisk primary, hover',
  ),
  RcContrastPair(
    'on-danger',
    _text,
    (b) => b.colors.danger.font,
    (b) => b.colors.danger.background,
    'przycisk danger',
  ),
  RcContrastPair(
    'on-success',
    _text,
    (b) => b.colors.success.font,
    (b) => b.colors.success.background,
    'przycisk success',
  ),
  RcContrastPair(
    'on-secondary-danger',
    _text,
    (b) => b.colors.secondaryDanger.font,
    (b) => b.colors.secondaryDanger.background,
    'przycisk secondary-danger',
  ),
  RcContrastPair(
    'badge-1',
    _text,
    (b) => b.components.badgeFont,
    (b) => b.colors.badgeLevel1,
    'badge secondary',
  ),
  RcContrastPair(
    'badge-2',
    _text,
    (b) => b.components.badgeFont,
    (b) => b.colors.badgeLevel2,
    'badge primary',
  ),
  RcContrastPair(
    'badge-3',
    _text,
    (b) => b.components.badgeWarningFont,
    (b) => b.colors.badgeLevel3,
    'badge warning',
  ),
  RcContrastPair(
    'badge-4',
    _text,
    (b) => b.components.badgeFont,
    (b) => b.colors.badgeLevel4,
    'badge danger',
  ),
  RcContrastPair(
    'tag-secondary-info',
    _text,
    (b) => b.colors.statusFontOnInfo,
    (b) => b.colors.secondary.background,
    'tag secondary-info',
  ),
  RcContrastPair(
    'tag-secondary-warning',
    _text,
    (b) => b.colors.statusFontOnWarning,
    (b) => b.colors.secondary.background,
    'tag secondary-warning',
  ),
  RcContrastPair(
    'tag-secondary-danger',
    _text,
    (b) => b.colors.secondaryDanger.font,
    (b) => b.colors.secondary.background,
    'tag secondary-danger',
  ),
  RcContrastPair(
    'input-text',
    _text,
    (b) => b.colors.fontTitlesLabels,
    (b) => b.colors.surfaceLight,
    'tekst w polu',
  ),
  RcContrastPair(
    'input-placeholder',
    _text,
    (b) => b.colors.fontHint,
    (b) => b.colors.surfaceLight,
    'placeholder',
  ),
  RcContrastPair(
    'status-warning-2',
    _text,
    (b) => b.colors.statusFontOnWarning2,
    (b) => b.colors.statusBackgroundWarning2,
    'edytowana wiadomość',
  ),
  // Pasek boczny i navbar (paleta nawigacji).
  RcContrastPair(
    'sb-item',
    _text,
    (b) => b.nav.fontDefault,
    (b) => b.nav.surfaceDefault,
    'nazwa pokoju',
  ),
  RcContrastPair(
    'sb-item-unread',
    _text,
    (b) => b.nav.fontActive,
    (b) => b.nav.surfaceDefault,
    'pokój z nieprzeczytanymi',
  ),
  RcContrastPair(
    'sb-group',
    _text,
    (b) => b.nav.colors.fontHint,
    (b) => b.nav.surfaceDefault,
    'nagłówek grupy',
  ),
  RcContrastPair(
    'sb-item-selected',
    _text,
    (b) => b.nav.fontActive,
    (b) => b.nav.surfaceSelected,
    'zaznaczony pokój',
  ),
  RcContrastPair(
    'sb-item-hover',
    _text,
    (b) => b.nav.fontDefault,
    (b) => b.nav.surfaceHover,
    'pokój pod kursorem',
  ),
  RcContrastPair(
    'sb-badge-4',
    _text,
    (b) => b.nav.components.badgeFont,
    (b) => b.nav.colors.badgeLevel4,
    'badge wzmianki',
  ),
  RcContrastPair(
    'sb-badge-3',
    _text,
    (b) => b.nav.components.badgeWarningFont,
    (b) => b.nav.colors.badgeLevel3,
    'badge @all',
  ),
  RcContrastPair(
    'sb-badge-2',
    _text,
    (b) => b.nav.components.badgeFont,
    (b) => b.nav.colors.badgeLevel2,
    'badge wątku',
  ),
  RcContrastPair(
    'sb-badge-1',
    _text,
    (b) => b.nav.components.badgeFont,
    (b) => b.nav.colors.badgeLevel1,
    'badge zwykły',
  ),
  RcContrastPair(
    'sb-banner-info',
    _text,
    (b) => b.nav.bannerColorInfo,
    (b) => b.nav.bannerBackgroundInfo,
    'baner info',
  ),
  RcContrastPair(
    'sb-banner-success',
    _text,
    (b) => b.nav.bannerColorSuccess,
    (b) => b.nav.bannerBackgroundSuccess,
    'baner success',
  ),
  RcContrastPair(
    'sb-banner-warning',
    _text,
    (b) => b.nav.bannerColorWarning,
    (b) => b.nav.bannerBackgroundWarning,
    'baner warning',
  ),
  RcContrastPair(
    'sb-banner-danger',
    _text,
    (b) => b.nav.bannerColorDanger,
    (b) => b.nav.bannerBackgroundDanger,
    'baner danger',
  ),
  // Blok kodu.
  for (final (id, color) in _codeColors)
    RcContrastPair(
      'code-$id',
      _text,
      color,
      (b) => b.code.background,
      'kolorowanie składni',
    ),
];

final List<(String, Color Function(RcThemeBundle))> _codeColors = [
  ('text', (b) => b.code.text),
  ('keyword', (b) => b.code.keyword),
  ('title', (b) => b.code.title),
  ('string', (b) => b.code.string),
  ('number', (b) => b.code.number),
  ('comment', (b) => b.code.comment),
  ('builtIn', (b) => b.code.builtIn),
  ('attribute', (b) => b.code.attribute),
  ('variable', (b) => b.code.variable),
  ('addition', (b) => b.code.addition),
  ('deletion', (b) => b.code.deletion),
];

/// Kropka statusu: liczy się obwódka, jeśli motyw ją rysuje.
Color Function(RcThemeBundle) _bullet(
  Color Function(RcThemeBundle) dot, {
  bool nav = false,
}) => (b) {
  final border = nav
      ? b.nav.components.statusBulletBorder
      : b.components.statusBulletBorder;
  return border.a > 0 ? border : dot(b);
};

/// Elementy interfejsu (WCAG 1.4.11).
final List<RcContrastPair> kRequiredUiPairs = [
  RcContrastPair(
    'input-border',
    _ui,
    (b) => b.components.inputBorder,
    (b) => b.colors.surfaceLight,
    'ramka pola w spoczynku',
  ),
  RcContrastPair(
    'input-border-hover',
    _ui,
    (b) => b.colors.strokeDark,
    (b) => b.colors.surfaceLight,
    'ramka pola pod kursorem',
  ),
  RcContrastPair(
    'focus-border',
    _ui,
    (b) => b.colors.strokeHighlight,
    (b) => b.colors.surfaceLight,
    'ramka fokusu',
  ),
  RcContrastPair(
    'bullet-online',
    _ui,
    _bullet((b) => b.colors.statusBulletOnline),
    (b) => b.colors.surfaceRoom,
    'status online',
  ),
  RcContrastPair(
    'bullet-away',
    _ui,
    _bullet((b) => b.colors.statusBulletAway),
    (b) => b.colors.surfaceRoom,
    'status away',
  ),
  RcContrastPair(
    'bullet-busy',
    _ui,
    _bullet((b) => b.colors.statusBulletBusy),
    (b) => b.colors.surfaceRoom,
    'status busy',
  ),
  RcContrastPair(
    'bullet-offline',
    _ui,
    _bullet((b) => b.colors.statusBulletOffline),
    (b) => b.colors.surfaceRoom,
    'status offline',
  ),
  RcContrastPair(
    'reaction-mine-border',
    _ui,
    (b) => b.colors.strokeDark,
    (b) => b.colors.surfaceRoom,
    'ramka mojej reakcji',
  ),
  RcContrastPair(
    'sb-bullet-online',
    _ui,
    _bullet((b) => b.nav.colors.statusBulletOnline, nav: true),
    (b) => b.nav.surfaceDefault,
    'status online w sidebarze',
  ),
  RcContrastPair(
    'sb-bullet-away',
    _ui,
    _bullet((b) => b.nav.colors.statusBulletAway, nav: true),
    (b) => b.nav.surfaceDefault,
    'status away w sidebarze',
  ),
  RcContrastPair(
    'sb-bullet-busy',
    _ui,
    _bullet((b) => b.nav.colors.statusBulletBusy, nav: true),
    (b) => b.nav.surfaceDefault,
    'status busy w sidebarze',
  ),
  RcContrastPair(
    'sb-bullet-offline',
    _ui,
    _bullet((b) => b.nav.colors.statusBulletOffline, nav: true),
    (b) => b.nav.surfaceDefault,
    'status offline w sidebarze',
  ),
  // Elementy sterujące (RcToggle, RcCheckbox): stan musi być widoczny.
  RcContrastPair(
    'toggle-off',
    _ui,
    (b) => b.colors.strokeDark,
    (b) => b.colors.surfaceLight,
    'tor wyłączonego przełącznika',
  ),
  RcContrastPair(
    'toggle-on',
    _ui,
    (b) => b.colors.primary.background,
    (b) => b.colors.surfaceLight,
    'tor włączonego przełącznika',
  ),
  RcContrastPair(
    'toggle-thumb-on',
    _ui,
    (b) => b.colors.surfaceLight,
    (b) => b.colors.primary.background,
    'gałka na włączonym torze',
  ),
  RcContrastPair(
    'checkbox-border',
    _ui,
    (b) => b.colors.strokeDark,
    (b) => b.colors.surfaceLight,
    'ramka pola wyboru',
  ),
  RcContrastPair(
    'checkbox-checked',
    _ui,
    (b) => b.colors.primary.background,
    (b) => b.colors.surfaceLight,
    'zaznaczone pole wyboru',
  ),
];

/// Duży tekst (WCAG 1.4.3: od 24 px albo od 18,66 px pogrubiony): tytuły
/// stron, okien i nagłówków pokoju, duże emoji.
final List<RcContrastPair> kRequiredLargeTextPairs = [
  RcContrastPair(
    'heading-on-room',
    _large,
    (b) => b.colors.fontTitlesLabels,
    (b) => b.colors.surfaceRoom,
    'tytuł strony (h1–h4)',
  ),
  RcContrastPair(
    'heading-on-light',
    _large,
    (b) => b.colors.fontTitlesLabels,
    (b) => b.colors.surfaceLight,
    'tytuł okna',
  ),
  RcContrastPair(
    'heading-secondary-on-room',
    _large,
    (b) => b.colors.fontSecondaryInfo,
    (b) => b.colors.surfaceRoom,
    'duży tekst pomocniczy (pusty stan)',
  ),
  RcContrastPair(
    'sb-heading',
    _large,
    (b) => b.nav.fontActive,
    (b) => b.nav.surfaceDefault,
    'tytuł panelu w nawigacji',
  ),
];

/// Pierścień fokusu (WCAG 1.4.11): kolor pierścienia `shadowHighlight`
/// i ramki `strokeHighlight` na tłach, przy których się pojawia.
final List<RcContrastPair> kRequiredFocusPairs = [
  RcContrastPair(
    'focus-ring-room',
    _focus,
    (b) => b.colors.shadowHighlight,
    (b) => b.colors.surfaceRoom,
    'pierścień fokusu na tle treści',
  ),
  RcContrastPair(
    'focus-ring-light',
    _focus,
    (b) => b.colors.shadowHighlight,
    (b) => b.colors.surfaceLight,
    'pierścień fokusu w oknie i menu',
  ),
  RcContrastPair(
    'focus-ring-hover',
    _focus,
    (b) => b.colors.shadowHighlight,
    (b) => b.colors.surfaceHover,
    'pierścień fokusu na podświetlonym wierszu',
  ),
  RcContrastPair(
    'focus-edge-room',
    _focus,
    (b) => b.colors.strokeHighlight,
    (b) => b.colors.surfaceRoom,
    'ramka fokusu na tle treści',
  ),
  RcContrastPair(
    'focus-edge-hover',
    _focus,
    (b) => b.colors.strokeHighlight,
    (b) => b.colors.surfaceHover,
    'ramka fokusu na podświetlonym wierszu',
  ),
  RcContrastPair(
    'sb-focus-ring',
    _focus,
    (b) => b.nav.colors.shadowHighlight,
    (b) => b.nav.surfaceDefault,
    'pierścień fokusu w nawigacji',
  ),
  RcContrastPair(
    'sb-focus-edge',
    _focus,
    (b) => b.nav.colors.strokeHighlight,
    (b) => b.nav.surfaceDefault,
    'ramka fokusu w nawigacji',
  ),
  RcContrastPair(
    'sb-focus-edge-selected',
    _focus,
    (b) => b.nav.colors.strokeHighlight,
    (b) => b.nav.surfaceSelected,
    'ramka fokusu na zaznaczonym pokoju',
  ),
];

/// Pary poniżej progu przyjęte świadomie w motywach light, dark i black
/// (klucz `motyw/para`). Wysoki kontrast nie ma wyjątków.
const Map<String, String> kAcceptedOriginalExceptions = {
  'light/input-border':
      'Ramka pola strokeLight (1,58) jak w oryginale; pole ma etykietę '
      'i placeholder, a hover i fokus mają mocniejszą ramkę.',
  'dark/input-border': 'Jak light/input-border (1,56).',
  'black/input-border': 'Jak dark/input-border na czarnym tle (1,82).',
  'light/sb-bullet-busy':
      'Kropka busy w nawigacji (2,97, o 0,03 poniżej progu); stan niesie też '
      'kształt ikony (StatusBullet/icons).',
  'dark/sb-bullet-busy': 'Jak light/sb-bullet-busy (ta sama paleta nawigacji).',
  'light/sb-banner-success':
      'Baner success w kolorach palety light (3,81), jak baner w treści '
      'oryginału; w palecie dark miałby 2,08.',
  'dark/sb-banner-success': 'Jak light/sb-banner-success.',
  'black/sb-banner-success': 'Jak light/sb-banner-success.',
  'light/code-builtIn':
      'Kolor built_in z github.css highlight.js (3,49), którego używa '
      'oryginał; high-contrast ma poprawiony kolor.',
  'dark/code-comment':
      'Komentarz w Tomorrow Night oryginału (3,69); high-contrast ma github.',
  'dark/code-number': 'Liczby w Tomorrow Night oryginału (4,46).',
  'dark/code-deletion': 'Ten sam kolor co liczby w Tomorrow Night (4,46).',
  'light/focus-ring-room':
      'Pierścień fokusu shadowHighlight oryginału (#d1ebfe, 1,23). Przyciski, '
      'pola i wiersze nawigacji mają obok ramkę strokeHighlight (4,6); '
      'high-contrast rysuje pierścień w kolorze ramki.',
  'light/focus-ring-light': 'Jak light/focus-ring-room.',
  'light/focus-ring-hover': 'Jak light/focus-ring-room (1,11).',
  'light/sb-focus-edge-selected':
      'Ramka fokusu nawigacji oryginału (#6292da) na zaznaczonym pokoju '
      '(2,44); pod nią pierścień #d1ebfe (6,9). High-contrast: ramka #d1ebfe.',
  'dark/sb-focus-edge-selected': 'Jak light/sb-focus-edge-selected.',
  'dark/toggle-on':
      'Tor włączonego przełącznika w kolorze primary oryginału (2,36 na '
      'surfaceLight); stan niesie też położenie gałki.',
  'dark/toggle-thumb-on': 'Gałka na torze primary oryginału (2,36).',
  'dark/checkbox-checked':
      'Zaznaczone pole w kolorze primary oryginału (2,36); stan niesie też '
      'znak zaznaczenia.',
  'black/toggle-on': 'Jak dark/toggle-on (2,76).',
  'black/toggle-thumb-on': 'Jak dark/toggle-thumb-on (2,76).',
  'black/checkbox-checked': 'Jak dark/checkbox-checked (2,76).',
};
