# Wygląd i motywy flutchat: specyfikacja dla agentów kodujących

Stan na 2026-12-22. Dotyczy zadań INF-06, INF-07, PRF-04 (część o motywie), THM-01…04 i A11Y-05 z [BACKLOG.md](../BACKLOG.md).
Decyzja właściciela: **domyślny wygląd ma być podobny do oryginalnego Rocket.Chat, a aplikacja od początku przygotowana na motywy.**

Dokument opiera się na plikach z tego katalogu. Każde twierdzenie ma podstawę: ścieżkę w kodzie (`server/` to Rocket.Chat 9.1.2,
`fuselage/` to `server/packages/fuselage/src`, `mobile/` to Rocket.Chat.ReactNative 4.80.0), pomiar DOM z [ekrany.md](ekrany.md),
zrzut z `zrzuty/` albo wynik skryptu z `scripts/`.

| Plik | Zawartość |
|---|---|
| [tokens.json](tokens.json) | Paleta trzech motywów web (105 nazw), paleta paska bocznego, typografia, odstępy, promienie, cienie, breakpointy, kolory kodu (dark), zasady wyboru motywu |
| [tokens-mobile.json](tokens-mobile.json) | Motywy klienta mobilnego: light, dark, black (79 kluczy) |
| [mapping-web-mobile.json](mapping-web-mobile.json) | Przypisanie nazw mobilnych do webowych i różnice wartości |
| [ekrany.md](ekrany.md) | 18 ekranów, wymiary z DOM, zachowanie przy różnych szerokościach, mapa komponentów |
| [kontrast.json](kontrast.json) | Kontrast WCAG 196 par tokenów (wynik `scripts/kontrast.py`) |
| `zrzuty/` (poza repo) | 148 zrzutów oryginału (jasny i ciemny, 1400/1024/768/390) |
| `wzorce/` | 30 wycinków komponentów × 2 motywy (`scripts/crop_wzorce.py`), indeks w `wzorce/indeks.json` |

## 0. Weryfikacja materiałów wejściowych

Przed napisaniem specyfikacji wyniki obu badaczy sprawdziłem niezależnie, własnymi skryptami
(skrypty tymczasowe, poza repo).

**Tokeny a źródło.** Napisałem osobny resolver dla `fuselage-tokens/src/colors/*.json` i mapowania nazw z `getPalette.ts`.
- Losowa próba 30 tokenów (ziarno 20261222) zgadza się w 30 przypadkach na 30.
- Porównałem też wszystkie wartości: 315 wpisów palety (105 × 3 motywy) razem z ich formą ARGB, wszystkie surowe kategorie, 71 kolorów bazowych, paletę sidebara (równa palecie dark), typografię, odstępy, ramki i breakpointy. Nie ma ani jednej rozbieżności.
- `tokens-mobile.json`: 79 + 79 kluczy light i dark zgadza się z `mobile/app/lib/constants/colors.ts`.

**Błąd znaleziony i poprawiony.**
- `tokens.json` → `theming.preference.values` zawierało `"auto"` dwa razy. Przyczyna: `core-typings/src/themes.ts` ma już `'auto'` w `ThemePreference`, a skrypt dopisywał je jeszcze raz.
- Poprawka jest w `scripts/extract_tokens.py:540` (usuwanie powtórzeń). Po ponownym wygenerowaniu z porównaniem z kodem z żywego serwera (`--bundle`) jedyna różnica w `tokens.json` to usunięty duplikat. `tokens-mobile.json` i `mapping-web-mobile.json` są bez zmian.

**Kolory na zrzutach a tokeny.** Próbkowałem piksele (najczęstszy kolor w prostokącie) na zrzutach 1400 w obu motywach.
- **Tła, linie, ramki, przyciski i badge.** Ponad 60 próbek. Wszystkie oprócz jednej mają dokładny odpowiednik w tokenach (Δ = 0 na każdym kanale). Wyjątek to tło paska akcji wiadomości (`#f8f8f8` / `#1c1f25`): próbka trafiła w cień albo w ikonę, a kod podaje `surface-room` (`MessageToolbar.styles.scss:14`). Sprawdzone elementy:
  - navbar i sidebar `#2f343d` w obu motywach;
  - zaznaczony pokój `#4c5362`;
  - tło treści `surface-room`;
  - linia pod nagłówkiem i separator dnia `stroke-extra-light`;
  - ramka fokusu kompozytora `stroke-highlight` z pierścieniem 2 px `shadow-highlight`;
  - pasek kompozytora i kod inline `surface-neutral`;
  - cytat `surface-tint`;
  - blok kodu: light `#ffffff`, dark `#1d1f21` (zgodnie z `codeBlockDark`);
  - separator nieprzeczytanych `stroke-error`;
  - dymek dnia, tag i „View thread” `button-background-secondary-default`;
  - przyciski primary i secondary;
  - tło modala `surface-light`;
  - menu, hover wiersza `surface-hover`;
  - aktywna ikona w nagłówku `button-background-secondary-press`;
  - badge `badge-background-level-4` z palety dark.
- **Zasłona modala.** Zmierzony kolor to wynik nałożenia `surface-overlay` na tło: light `#93969c` = rgba(47,52,61,.5) na `#f7f8fa`; dark `#0c0e10` = rgba(0,0,0,.6) na `#1f2329`.
- **Tekst.** Rdzenie dużych glifów zgadzają się z tokenami (`font-default`, `font-titles-labels`, `font-secondary-info`, `font-info`, `font-danger`, Δ 0). Kolorów małego tekstu nie da się zmierzyć z pikseli, bo Chrome wygładza go subpikselowo (kolorowe obwódki). Dla nich podstawą jest pomiar DOM z ekrany.md i kod SCSS.

**Zrzuty a hasła i tokeny.**
- Wszystkie 148 PNG mają tylko segmenty `IHDR`, `IDAT` i `IEND`, więc nie zawierają metadanych tekstowych.
- Bajty żadnego pliku nie zawierają wartości `RC_ADMIN_PASSWORD` ani `RC_TEST_PASSWORD` z `.env`, ani wzorców `X-Auth-Token`, `authToken`, `loginToken`, `resume`.
- Obejrzałem arkusze ekranów 01 (pola hasła puste), 12 (wpisany tylko szkic wiadomości), 17 i 18 (profil pokazuje testowy adres `alice@example.com`) oraz mozaikę ekranów 02, 07, 08, 10, 11, 14, 15 i 16. Nie widać na nich haseł ani tokenów.
- Ograniczenie: nie było dostępnego OCR (brak `tesseract`), więc tekst na obrazach sprawdziłem tylko wzrokowo.

## 1. Zasady

### 1.1 Podobny, ale nie udający oryginału

- Nazwa aplikacji to **flutchat**. W opisach wolno napisać „klient dla serwerów Rocket.Chat”. Nie kopiujemy:
  - nazwy „Rocket.Chat” jako nazwy, tytułu okna ani ikony;
  - logo i znaku słownego (`server/packages/logo`);
  - ikony `rocket` z `@rocket.chat/icons`;
  - ikon aplikacji i ekranów startowych oryginalnych klientów;
  - stopki sidebara z logo i napisem „Powered by Rocket.Chat” (zrzut 04, dół sidebara).

  Podstawa: `tokens.json` → `legal`.
- Z oryginału bierzemy kolory, odstępy, typografię i układ (tokeny i kod fuselage są na licencji MIT). Font Inter jest na SIL OFL 1.1: dołączamy go z plikiem licencji (`fuselage/fonts/LICENSE-Inter.txt`).
- Ekran logowania: układ karty jak w oryginale (wzorzec `wzorce/logowanie-karta_*.png`), ale z własnym logo flutchat zamiast logo i nagłówka „Welcome to Rocket.Chat workspace”. Nazwę i logo workspace pobieramy z serwera (KS-01).

### 1.2 Co przejmujemy 1:1

| Obszar | Wartość | Podstawa |
|---|---|---|
| Kolory light, dark, high-contrast | cała paleta 105 nazw | `tokens.json` → `themes` |
| Nawigacja zawsze ciemna | navbar, sidebar, rail i panel boczny dostają paletę **dark** w każdym motywie treści | `MainLayoutStyleTags.tsx`; zrzuty 04 |
| Typografia | Inter, skala hero…micro (15 stopni), kod `Menlo, Monaco, Consolas, Liberation Mono, Courier New, monospace` | `tokens.json` → `typography` |
| Odstępy, promienie, ramki | x4…x40; 0/1/2/4/8/20/9999; 0/1/2/4/8 | `tokens.json` → `spacing`, `border` |
| Cienie | elevation-1, elevation-2, pierścień fokusu 2 px | `tokens.json` → `shadows` |
| Wymiary desktop/web | navbar 45, sidebar 280/320/336, wiersz pokoju 28/36/44, nagłówek pokoju 44, wiadomość: padding 4/24 i awatar 36, separator 36, reakcja 22, badge 16, panel 380/38%, modal 640 | ekrany.md §4 |
| Breakpointy | 600 / 768 / 1024 / 1280 / 1600 / 1920 | `fuselage-tokens/src/breakpoints.json`, ekrany.md §5 |
| Reguła grupowania wiadomości | ten sam autor, < `Message_GroupingPeriod` (300 s), ten sam dzień | `isMessageSequential.ts` |
| Kolorowanie kodu | light: highlight.js `github.css`; dark: Tomorrow Night z `codeBlockStyles.ts` | `client/startup/startup.ts:3`, `tokens.json` → `codeBlockDark` |
| Warianty badge | wzmianka → danger, wątek → primary, wzmianka grupowa → warning, inne → secondary | `apps/meteor/lib/getSubscriptionUnreadData.ts:54-55` |
| Wzmianki w treści | o mnie `status-font-on-danger`, o innych `status-font-on-warning`, @all/@here `status-font-on-service-1`, #kanał `status-font-on-info` | `fuselage/components/Message/Messages.styles.scss:19-25`; `gazzodown/src/mentions/UserMentionElement.tsx:47` |

### 1.3 Co dostosowujemy

| Sytuacja | Zmiana | Podstawa |
|---|---|---|
| Telefon (Android, iOS, web < 600 px na ekranie dotykowym) | Profil **touch**: wiersz listy 76/52 (extended/condensed, medium 64 to nasza wartość pośrednia), tekst wiadomości 16/22, nazwa 16/22 w grubości 600, godzina 13/18, menu i emoji w arkuszu od dołu, pozycja menu 48 | klient RN: `useResponsiveLayout.tsx:21-22`, `containers/message/styles.ts`, `ActionSheet` (ekrany.md §6) |
| Cele dotyku | Każdy element klikalny ma na dotyku co najmniej 48×48 obszaru trafienia. Rozmiar wizualny może zostać 28, a obszar trafienia rozszerza się przez `RcTapTarget` | WCAG 2.5.8, Material |
| Akcje wiadomości | desktop/web: pasek nad wiadomością (hover i fokus); dotyk: długie przytrzymanie i `RcActionSheet` z szybkimi reakcjami | ekrany.md §4 i §6 |
| Tablet > 700 px | master-detail: lista 321 px i treść | `mobile/app/lib/constants/tablet.ts` |
| Desktop (Windows, Linux, macOS) | Profil **desktop** jak web; na macOS odstęp 76 px na przyciski okna, jeśli rysujemy własny pasek | `desktop/src/ui/components/windowChrome/appearance.ts:23` |
| Ripple Material | brak na desktopie i web (`NoSplash`), `InkRipple` na dotyku | oryginał nie ma ripple |
| Motyw czarny (AMOLED) | Nowy względem web, oparty na `black` z klienta mobilnego, z naszymi poprawkami (§2.4) | `mobile/.../colors.ts:190-218` |
| Kontrast | Domyślne light i dark zostają wierne oryginałowi poza parami tekstu, które oryginał sam poprawia albo które łatwo poprawić bez zmiany wyglądu (§4.3). High-contrast spełnia AA wszędzie | §4.3 |

## 2. System motywów we Flutterze

### 2.1 Pakiety i pliki

Właścicielem motywów jest `packages/rc_ui` (PLAN: zadanie f1-motywy). Wybór motywu przez użytkownika, zapis i
synchronizacja z serwerem należą do aplikacji (`lib/`), bo potrzebują repozytoriów.

```text
packages/rc_ui/lib/src/theme/
  generated/rc_palettes.g.dart  stałe palet z tokens.json (GENEROWANE, nie edytować)
  generated/rc_colors.g.dart    klasa RcColors: pola, copyWith, lerp, ==, hashCode (GENEROWANE)
  rc_button_colors.dart         RcButtonColors (5 wariantów przycisków)
  rc_nav_theme.dart             RcNavTheme + RcNavScope (powierzchnie nawigacji)
  rc_code_colors.dart           RcCodeColors (kolorowanie składni)
  rc_typography.dart            RcTypography (style tekstu)
  rc_metrics.dart               RcMetrics (wymiary, profile desktop/touch, gęstość, skala)
  rc_shadows.dart               RcShadows (elevation-1/2, pierścień fokusu)
  rc_theme_data.dart            RcThemeBundle -> ThemeData (most do Material 3)
  rc_builtin_themes.dart        light, dark, highContrast, black
  rc_display_prefs.dart         RcDisplayPrefs (gęstość listy, rozmiar czcionki; niezależne od motywu)
  custom/rc_custom_theme.dart   format JSON, walidacja, kolory pochodne
  contrast.dart                 contrastRatio(), WcagLevel (używane w walidacji i testach)
packages/rc_ui/fonts/            Inter-{Regular,Medium,SemiBold,Bold,ExtraBold}.ttf + LICENSE-Inter.txt
tool/gen_theme.dart              generator: docs/design/tokens.json -> generated/*.g.dart
lib/theme/                       ThemeBloc, ThemeStore, synchronizacja, start bez błysku
```

Uzasadnienie generatora: `RcColors` ma 65 pól kolorów i 5 wariantów przycisków po 8 kolorów (razem 105 nazw palety), a każde trzeba powtórzyć w `copyWith`, `lerp`, `==` i `hashCode`. Pisanie tego ręcznie
prowadzi do błędów. Generator czyta `tokens.json`, czyli to samo źródło, które sprawdziłem w §0. Test pilnuje, żeby wygenerowany kod
był aktualny (§4.1).

### 2.2 Tokeny semantyczne jako `ThemeExtension`

Nazwy pól to nazwy z palety w zapisie camelCase (`surface-room` → `surfaceRoom`). Dzięki temu da się je porównać
z `tokens.json`, z CSS (`--rcx-color-surface-room`) i z klientem mobilnym (mapping-web-mobile.json).

```dart
@immutable
final class RcColors extends ThemeExtension<RcColors> {
  // surface (12)
  final Color surfaceLight, surfaceTint, surfaceRoom, surfaceNeutral, surfaceDisabled, surfaceHover,
      surfaceSelected, surfaceDark, surfaceFeatured, surfaceFeaturedHover, surfaceOverlay, surfaceSidebar;
  // stroke (9)
  final Color strokeExtraLight, strokeLight, strokeMedium, strokeDark, strokeExtraDark,
      strokeExtraLightHighlight, strokeHighlight, strokeExtraLightError, strokeError;
  // font (11)
  final Color fontWhite, fontDisabled, fontAnnotation, fontHint, fontSecondaryInfo, fontDefault,
      fontTitlesLabels, fontInfo, fontDanger, fontPureBlack, fontPureWhite;
  // status (16) + statusBullet (6)
  final Color statusBackgroundInfo, statusBackgroundSuccess, statusBackgroundDanger, statusBackgroundWarning,
      statusBackgroundWarning2, statusBackgroundService1, statusBackgroundService2, statusBackgroundService3;
  final Color statusFontOnInfo, statusFontOnSuccess, statusFontOnDanger, statusFontOnWarning,
      statusFontOnWarning2, statusFontOnService1, statusFontOnService2, statusFontOnService3;
  final Color statusBulletOnline, statusBulletAway, statusBulletBusy, statusBulletDisabled,
      statusBulletOffline, statusBulletLoading;
  // badge (5), shadow (6)
  final Color badgeLevel0, badgeLevel1, badgeLevel2, badgeLevel3, badgeLevel4;
  final Color shadowHighlight, shadowDanger, shadowElevationBorder, shadowElevation1,
      shadowElevation2x, shadowElevation2y;
  // przyciski: 5 wariantów po 8 kolorów
  final RcButtonColors primary, secondary, secondaryDanger, danger, success;

  static RcColors of(BuildContext context) => Theme.of(context).extension<RcColors>()!;
  @override RcColors copyWith({Color? surfaceLight, /* … wszystkie pola … */ RcButtonColors? success});
  @override RcColors lerp(RcColors? other, double t); // Color.lerp pole po polu, RcButtonColors.lerp dla wariantów
}

@immutable
final class RcButtonColors {
  final Color background, backgroundHover, backgroundPress, backgroundFocus, backgroundKeyfocus,
      backgroundDisabled, font, fontDisabled;
  static RcButtonColors lerp(RcButtonColors a, RcButtonColors b, double t);
  RcButtonColors copyWith({…});
}
```

Ustalenia dla generatora:
- `RcButtonColors` bierze wartości z surowej kategorii `raw.button`, nie z palety CSS. W palecie CSS `button-background-secondary-danger-disabled` przez błąd ma wartość z przycisku danger (`tokens.json` → `$meta.quirks`). Kolor tła wyłączonego przycisku secondary-danger to więc light `#ebecef`, a nie `#ffc1c9`. To jedyna świadoma różnica względem CSS oryginału. Opisujemy ją w komentarzu generatora.
- Spacje na końcu nazw `status-font-on-service-2 ` i `-3 ` w oryginale ignorujemy, bo `tokens.json` ma już nazwy bez spacji.
- `lerp` przy `other == null` zwraca `this`. `t` nie jest przycinane, tak jak w `Color.lerp`.
- Zawsze używamy `RcColors.of(context)`. Wyjątek: komponenty rysowane poza drzewem `Theme` (np. overlay) dostają `RcColors` parametrem.

Pozostałe rozszerzenia:

| Klasa | Pola (wybrane) | `lerp` |
|---|---|---|
| `RcNavTheme` | `RcColors colors` (pełna paleta dla nawigacji), `surfaceDefault`, `surfaceHover`, `surfaceSelected`, `fontDefault`, `fontActive`, `itemHighlighted`, `strokeExtraLight` (zmienne `--rcx-sidebar-*`, `tokens.json` → `sidebar.componentVariables`) | `RcColors.lerp` + `Color.lerp` |
| `RcCodeColors` | `background`, `text`, `selection`, `keyword`, `title`, `string`, `number`, `comment`, `builtIn`, `attribute`, `variable`, `addition`, `deletion`, `border` | `Color.lerp` |
| `RcTypography` | `hero`, `h1`…`h5`, `p1`, `p1m`, `p1b`, `p2`, `p2m`, `p2b`, `c1`, `c2`, `micro`, `mono`, `monoBlock` (`TextStyle` bez koloru) | `TextStyle.lerp` |
| `RcMetrics` | wymiary z §3 (np. `topBarHeight`, `sidebarWidth`, `roomRowHeight`, `messageAvatar`, `messagePadding`, `radiusSmall`…`radiusFull`, `spacing(x)`) i profil `RcInputProfile.desktop/touch` | `lerpDouble`; przy różnych profilach zwraca `t < .5 ? a : b` |
| `RcShadows` | `elevation1`, `elevation2` (`List<BoxShadow>` z kolorów `RcColors`), `focusRing(Color)` | `BoxShadow.lerpList` |

`RcNavScope` to widżet, który dla swojego poddrzewa podmienia `RcColors` na `RcNavTheme.colors` (`Theme(data: theme.copyWith(extensions: …))`).
Dzięki temu te same komponenty (`RcIconButton`, `RcBadge`, `RcAvatar`) w sidebarze i navbarze automatycznie biorą paletę nawigacji.
Tak samo działa oryginał: `PaletteStyleTag theme='dark'` na `.rcx-sidebar--main, .rcx-navbar`.

### 2.3 Most do `ThemeData` i `ColorScheme` (Material 3)

`RcThemeBundle { RcColors colors; RcNavTheme nav; RcCodeColors code; RcTypography type; RcMetrics metrics; Brightness brightness; String id; }`
→ `ThemeData buildThemeData(RcThemeBundle b)`. Import wyłącznie z `package:material_ui/material_ui.dart` (PLAN, „Material”).

| `ColorScheme` | Token | Uwagi |
|---|---|---|
| `brightness` | light, high-contrast: `light`; dark, black: `dark` | |
| `primary` / `onPrimary` | `primary.background` / `primary.font` | |
| `primaryContainer` / `onPrimaryContainer` | `statusBackgroundInfo` / `statusFontOnInfo` | |
| `secondary` / `onSecondary` | `secondary.background` / `secondary.font` | |
| `secondaryContainer` / `onSecondaryContainer` | `surfaceSelected` / `fontTitlesLabels` | |
| `tertiary` / `onTertiary` | `surfaceFeatured` / `fontPureWhite` | |
| `error` / `onError` | `danger.background` / `danger.font` | |
| `errorContainer` / `onErrorContainer` | `statusBackgroundDanger` / `statusFontOnDanger` | |
| `surface` / `onSurface` | `surfaceRoom` / `fontDefault` | |
| `onSurfaceVariant` | `fontSecondaryInfo` | |
| `surfaceContainerLowest`, `surfaceContainerLow`, `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest` | `surfaceRoom`, `surfaceTint`, `surfaceLight`, `surfaceNeutral`, `surfaceSelected` | |
| `outline` / `outlineVariant` | `strokeLight` / `strokeExtraLight` | |
| `inverseSurface` / `onInverseSurface` / `inversePrimary` | `surfaceDark` / `fontWhite` / `fontInfo` | tooltip |
| `scrim` | `surfaceOverlay` | z alfą, jak w oryginale |
| `shadow` | `Color(0xFF000000)` | cienie rysuje `RcShadows` |
| `surfaceTint` | `Colors.transparent` | wyłącza zabarwienie elevacji w M3, którego oryginał nie ma |

`ThemeData`:
- `useMaterial3: true`;
- `fontFamily: 'Inter'` z pakietu (`package: 'rc_ui'`), `fontFamilyFallback` z `tokens.json` → `typography.fontFamily.sans` (bez `Inter`);
- `textTheme` z `RcTypography`: `displayLarge`=hero, `headlineLarge`=h1, `headlineMedium`=h2, `titleLarge`=h3, `titleMedium`=h4, `titleSmall`=h5, `bodyLarge`=p1, `bodyMedium`=p2, `bodySmall`=c1, `labelLarge`=p2m, `labelMedium`=c2, `labelSmall`=micro, wszystkie z kolorem `fontDefault`;
- `scaffoldBackgroundColor: surfaceRoom`, `dividerColor: strokeExtraLight`, `hoverColor: surfaceHover`, `focusColor: Colors.transparent` (fokus rysujemy pierścieniem), `splashFactory` według profilu (§1.3);
- motywy komponentów Material (`filledButtonTheme`, `outlinedButtonTheme`, `textButtonTheme`, `iconButtonTheme`, `inputDecorationTheme`, `checkboxTheme`, `switchTheme`, `tooltipTheme`, `popupMenuTheme`, `bottomSheetTheme`, `dialogTheme`, `scrollbarTheme`) liczone z tych samych tokenów. Dzięki temu widżet Material użyty awaryjnie wygląda spójnie. Nasze komponenty i tak nie zależą od `ColorScheme`;
- `extensions: [colors, nav, code, type, metrics, shadows]`.

### 2.4 Motywy wbudowane

| id | Treść | Nawigacja | Kod | Uwagi |
|---|---|---|---|---|
| `light` | paleta `light` | paleta `dark` | github (light) | domyślny przy jasnym systemie |
| `dark` | paleta `dark` | paleta `dark` | Tomorrow Night (`codeBlockDark`) | domyślny przy ciemnym systemie |
| `high-contrast` | paleta `high-contrast` (różni się od light tylko kolorami font, status, statusBullet, badge i button) | paleta `dark` (jak oryginał) + poprawki z §4.3 | github | `brightness: light`; system nie przełącza go na ciemny (`useThemeMode.ts`) |
| `black` | `dark` z 8 tłami z `tokens-mobile.json` → `black`: `surfaceLight #1c1c1c`, `surfaceTint #000000`, `surfaceRoom #000000`, `surfaceNeutral #2a2a2a`, `surfaceDisabled #121212`, `surfaceSelected #333333`, **`surfaceHover #121212`** (nasza zmiana, opis niżej) | `black`, z `surfaceSidebar #000000` | Tomorrow Night z tłem `#000000` | wariant ciemnego, nie osobny tryb |

Decyzje dla `black`:
- W kliencie RN `surfaceHover` jest `#000000`, tak samo jak tło. Na dotyku to nie przeszkadza, ale na desktopie i web hover byłby niewidoczny. Bierzemy więc `#121212`, czyli wartość `surfaceDisabled` z tej samej palety. Tekst `fontSecondaryInfo` ma na tym tle kontrast 7,30, a tło względem `#000000` 1,12, czyli tyle, ile różnica hover/tło w motywie light (1,11; pomiar `kontrast.py`).
- Nawigacja w `black` jest czarna, a nie `#2f343d`, bo celem motywu jest oszczędzanie energii na ekranach OLED. To nasza decyzja: oryginał web nie ma motywu `black`.

### 2.5 Wybór motywu, tryb systemowy, motyw per serwer

Model w `lib/theme/` (Bloc: `ThemeBloc`, stan `ThemeState`):

```dart
enum ThemeAppearance { auto, light, dark, highContrast }     // wartości serwera: auto|light|dark|high-contrast
enum DarkVariant { dark, black }                              // tylko lokalnie, jak w kliencie RN (domyślnie dark)
sealed class ThemeChoice { }                                  // Builtin(ThemeAppearance) | Custom(String customId)
final class ThemeSelection { ThemeChoice choice; DarkVariant darkVariant; bool followSystemHighContrast; }
final class ThemeState {
  ThemeSelection global;                                      // przed zalogowaniem i na listach serwerów
  Map<ServerKey, ThemeSelection?> perServer;                  // null = dziedziczy global
  Map<String, RcCustomTheme> customThemes;
  RcDisplayPrefs display;                                     // gęstość i rozmiar czcionki (§2.7)
}
```

Rozstrzyganie motywu aktywnego ekranu:
1. `selection = perServer[aktywny] ?? global`.
2. `Custom(id)`: motyw własny, a gdy go nie ma, `auto`.
3. `auto`:
   - `MediaQuery.platformBrightnessOf(context) == dark` daje `dark` albo `black` (według `darkVariant`);
   - w przeciwnym razie `followSystemHighContrast && MediaQuery.highContrastOf(context)` daje `high-contrast`;
   - inaczej `light`.
   - Oryginał przy `auto` patrzy tylko na `prefers-color-scheme`. Uwzględnienie systemowego wysokiego kontrastu (iOS, Android, Windows) to nasze rozszerzenie, domyślnie włączone. Ciemnego wariantu wysokiego kontrastu nie ma, tak jak w oryginale.
4. `dark` daje `dark` albo `black`. `highContrast` daje `high-contrast` niezależnie od systemu (`useThemeMode.ts`).

`MaterialApp`:
- dostaje `theme` (jasny wynik), `darkTheme` (ciemny wynik), `highContrastTheme` i `themeMode`;
- przy `auto` `themeMode` ma wartość `system`, więc przełączenie systemu nie wymaga przebudowy stanu;
- przy wyborze ręcznym `ThemeMode.light` albo `ThemeMode.dark`;
- `themeAnimationDuration` 200 ms, a przy `MediaQuery.disableAnimations` 0.

Motyw per serwer (THM-04):
- `ServerKey` to `ServerInfo.baseUrl.toString()` bez końcowego `/` (`rc_core/models/server.dart`);
- po przełączeniu serwera motyw zmienia się płynnie (lerp);
- ekran ustawień pokazuje „Jak globalnie” albo wybór dla tego serwera.

### 2.6 Własne motywy (THM-03): JSON

Format jest celowo mały: użytkownik podaje bazę i wybrane nadpisania, resztę liczy program.

```json
{
  "format": "flutchat-theme",
  "version": 1,
  "id": "8f0c2a7e-0d7b-4d47-9a77-1c2f7d3c9b10",
  "name": "Morski",
  "base": "dark",
  "seed": { "accent": "#1aa39a", "background": "#0f1c24", "text": "#d5e3ea" },
  "colors": { "fontInfo": "#5ed0c7", "badgeLevel4": "#c4455a" },
  "nav": { "followContent": false, "colors": { "surfaceSidebar": "#0a141a" } },
  "code": "tomorrow-night"
}
```

Zasady walidacji (`rc_ui/theme/custom/rc_custom_theme.dart`, czysta funkcja `RcCustomTheme.parse(String) -> Result`):
- rozmiar ≤ 64 KiB; poprawny JSON; `format == "flutchat-theme"`;
- `version`: całkowita. Wartość 1 przyjmujemy. Większą odrzucamy z komunikatem „motyw z nowszej wersji flutchat”. Migracje to funkcje `vN -> vN+1`;
- `id`: UUID; przy imporcie istniejącego `id` pytamy: zastąp czy zachowaj kopię (nowe `id`);
- `name`: 1–64 znaki po `trim`, bez znaków sterujących;
- `base` ∈ `light|dark|high-contrast|black`;
- kolory: `^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$` (`#rrggbbaa` jak w `tokens.json`). Klucze w `colors` i `nav.colors` muszą być polami `RcColors`. Nieznany klucz to ostrzeżenie i pominięcie, nie błąd: w ten sposób zachowujemy zgodność wstecz;
- `code` ∈ `github|tomorrow-night`;
- kontrast: po wyliczeniu pełnej palety liczymy pary tekstowe z §4.3 (lista `kRequiredTextPairs`):
  - para poniżej 4,5 daje ostrzeżenie z listą par, ale import jest dozwolony;
  - motyw z ostrzeżeniami nie może być wybrany jako „wysoki kontrast” systemu;
- brak wykonywania czegokolwiek z pliku (bez ścieżek, URL i obrazów w v1).

Kolory pochodne (kolejność: `base` → `seed` → `colors` → `nav`). `mix(a, b, p)` = `Color.lerp(a, b, p)` w sRGB:

| Dane wejściowe | Wyliczane pola |
|---|---|
| `seed.background` (B) i `seed.text` (T) | `surfaceRoom = surfaceLight = B`; `surfaceTint = mix(B,T,.03)`; `surfaceHover = mix(B,T,.05)`; `strokeExtraLight = mix(B,T,.08)`; `surfaceNeutral = mix(B,T,.10)`; `surfaceSelected = mix(B,T,.15)`; `strokeLight = mix(B,T,.20)`; `strokeMedium = mix(B,T,.35)`; `strokeDark = mix(B,T,.55)`; `fontDefault = T`; `fontTitlesLabels = mix(T, ekstremum, .5)`, gdzie ekstremum to biel albo czerń zależnie od jasności B; `fontSecondaryInfo = fontHint = mix(B,T,.62)`, podnoszone aż do kontrastu ≥ 4,5 |
| `seed.accent` (A) | `primary.background = strokeHighlight = A`; `primary.backgroundHover = mix(A, czerń, .15)`; `primary.backgroundPress = mix(A, czerń, .30)`; `primary.backgroundDisabled = mix(A, B, .75)`; `primary.font` = biel albo `#1f2329`, która ma większy kontrast; `shadowHighlight = strokeExtraLightHighlight = mix(A, B, .80)`; `fontInfo = statusFontOnInfo` = A przyciemniane (na jasnym tle) albo rozjaśniane (na ciemnym) krokami 5% aż do kontrastu ≥ 4,5 z `surfaceRoom` |
| brak `seed` | wszystko z `base` |

- Współczynniki dobrałem tak, żeby dla `B = #ffffff` i `T = #2f343d` wynik był blisko oryginału. Przykład: `surfaceHover` wychodzi `#f4f5f5`, a w oryginale jest `#f2f3f5`. Test porównuje to z tolerancją ΔE.
- Eksport zapisuje tylko `format`, `version`, `id`, `name`, `base`, `seed`, `colors`, `nav` i `code`, a nie całą paletę. Kolejność kluczy jest stała (diffy da się czytać), a JSON jest sformatowany z wcięciem 2.
- Import i eksport: plik (`file_selector` po akceptacji biblioteki, a do tego czasu schowek) i schowek.
- Przechowywanie: lokalnie (§2.8). Na serwer motyw własny nie trafia.

Opcja na później (THM-04+):
- motyw serwera z `theme-custom-css`: pobrać `GET /theme.css`, wyciągnąć deklaracje `--rcx-color-<nazwa>: <kolor>` i `--rcx-sidebar-*`, zamienić na `colors`/`nav.colors` i potraktować jako motyw własny „od administratora”;
- podstawa: `tokens.json` → `theming.serverCustomization`;
- parsowanie tylko tych zmiennych, z odrzuceniem reszty CSS.

### 2.7 Gęstość listy i rozmiar czcionki (THM-02), niezależne od motywu

`RcDisplayPrefs { SidebarViewMode viewMode; double uiScale; bool showAvatars; }`. Nie jest częścią `RcThemeBundle`, więc zmiana motywu go nie dotyka.

- `viewMode` ∈ `extended|medium|condensed`:
  - preferencja serwera `sidebarViewMode`; domyślna wartość serwera to `medium` (`server/settings/accounts.ts:552`);
  - klient web przy braku wartości przyjmuje `extended` (`sidebar/RoomList/RoomList.tsx:56`). My przyjmujemy wartość z `/me`, która zawiera domyślne serwera, a bez sieci `medium`.
- `uiScale` z preferencji `fontSize`:
  - parser przyjmuje oba formaty: procenty z UI (`87.5%`, `100%`, `112.5%`, `125%`, `150%`) i piksele z typu REST (`14px`, `18px`, `20px`, `24px`);
  - skala = procent/100 albo px/16; brak wartości lub nieznana daje 1,0; zakres przycinamy do 0,75–2,0;
  - zapisujemy w formacie procentowym, bo taki wysyła UI web (`tokens.json` → `theming.fontSize`).
- Zastosowanie, zgodnie z oryginałem, w którym zmienia się `html { font-size }` i rośnie cały interfejs:
  - `RcMetrics.scaled(uiScale)` mnoży wszystkie wymiary (wiersze, awatary, paddingi);
  - `MediaQuery.textScaler` = `TextScaler.linear(uiScale)` złożony ze skalą systemową. Systemową przycinamy do 2,0 dla tekstu, a do 1,3 dla wysokości wierszy (jak `FONT_SCALE_LIMIT` w RN, `useResponsiveLayout.tsx:20`).
- Wiersze list mają **minimalną** wysokość z `RcMetrics`, a nie stałą. Tekst nigdy nie jest ucinany przez wysokość.

### 2.8 Zapis lokalny i synchronizacja z serwerem (THM-01)

Zapis przez interfejs `ThemeStore` (implementacja na `shared_preferences`, API `SharedPreferencesAsync`/`WithCache`):

| Klucz | Wartość |
|---|---|
| `flutchat.theme.v1.global` | JSON `ThemeSelection` |
| `flutchat.theme.v1.server.<ServerKey>` | JSON `ThemeSelection` albo brak |
| `flutchat.theme.v1.custom` | JSON: lista motywów własnych |
| `flutchat.theme.v1.display` | JSON `RcDisplayPrefs` (globalnie; per serwer pochodzi z serwera) |
| `flutchat.theme.v1.sync.<ServerKey>` | `{ "lastServerValue": "dark", "pending": "light" \| null }` |
| `flutchat.theme.boot` | `{ "bg": "#1f2329", "nav": "#2f343d", "brightness": "dark" }`: kolory ostatnio pokazanego ekranu (§2.9) |

Synchronizacja (tylko wartości standardowe; `black` to lokalny wariant `dark`; motyw własny nie trafia na serwer):
1. **Odczyt.** Po zalogowaniu i przy powrocie aplikacji na pierwszy plan:
   - wartość bierzemy z `GET /api/v1/me` → `settings.preferences.themeAppearence` (literówka oryginału, `rc_core`: `User.preferences`);
   - brak wartości albo wartość nieznana daje `auto`;
   - `users.getPreferences` się nie nadaje, bo zwraca tylko wartości zapisane przez użytkownika (pomiar: `{}` dla alice, `tokens.json` → `theming.read`).
2. **Zapis.** Gdy użytkownik zmienia wybór standardowy dla serwera, wołamy `RestApi.setPreferences({'themeAppearence': v})` (`rc_core/contracts/rest_api.dart:134`) i ustawiamy `pending`. Po sukcesie wpisujemy `lastServerValue = v` i `pending = null`.
3. **Konflikt.** Gdy przy odczycie `pending != null`:
   - jeśli wartość serwera `== lastServerValue`, nikt jej w międzyczasie nie zmienił, więc ponawiamy zapis;
   - w przeciwnym razie wygrywa serwer, a `pending` kasujemy.
4. To samo dotyczy `fontSize` i `sidebarViewMode` (wspólna implementacja, inne klucze).
5. Zmiana dokonana w innym kliencie dociera przy następnym odczycie z punktu 1. Jeśli `rc_realtime` udostępni zdarzenie zmiany danych użytkownika, podpinamy je bez zmiany modelu.
6. Uwaga z kodu: serwer nie sprawdza wartości `themeAppearence` (odrzuca tylko `null`). Klient zapisuje wyłącznie `auto|light|dark|high-contrast`. Zapisu nie testowano na żywym serwerze (`tokens.json` → `theming.write`), więc test `--live` musi go sprawdzić na koncie testowym i przywrócić wartość.

### 2.9 Start bez błysku złego motywu

- **Wszystkie platformy.**
  - `main()` przed `runApp` czeka na `ThemeStore.load()` (jeden odczyt z cache, cel < 20 ms) i buduje `ThemeState` synchronicznie;
  - pierwsza klatka ma już właściwy motyw; nie ma motywu domyślnego „na chwilę”;
  - po każdej zmianie wyniku zapisujemy `flutchat.theme.boot`.
- **Web** (`web/index.html`, przed `flutter_bootstrap.js`): skrypt inline czyta `localStorage['flutchat.theme.boot']`.
  - `shared_preferences_web` w API async zapisuje klucz bez prefiksu, a wartość jako JSON-owy string (`shared_preferences_web-2.4.3/lib/shared_preferences_web.dart:204`), więc trzeba `JSON.parse(JSON.parse(v))`. Starsze API `SharedPreferences` dodaje prefiks `flutter.`, dlatego używamy tylko API async;
  - gdy wartości brak, bierzemy `matchMedia('(prefers-color-scheme: dark)')` i kolory `#1f2329` / `#ffffff`;
  - skrypt ustawia `document.documentElement.style.background`, `<meta name="color-scheme">` i `<meta name="theme-color">`;
  - `manifest.json` → `background_color` i `theme_color` zmieniamy z niebieskiego szablonu na `#2f343d` (kolor nawigacji w każdym motywie).
- **Android.**
  - `launch_background.xml` w `drawable` (tło `#ffffff`) i `drawable-night` (`#1f2329`);
  - `LaunchTheme`/`NormalTheme` w `values` i `values-night` (`android:windowBackground`);
  - pasek systemowy ustawia `AnnotatedRegion<SystemUiOverlayStyle>` z jasności motywu.
- **iOS.** `LaunchScreen.storyboard` z kolorem z Asset Catalog z wariantem Any/Dark.
- **Desktop.**
  - Linux (`my_application.cc`): tło okna GTK z `flutchat.theme.boot` nie jest dostępne natywnie, więc okno pokazujemy dopiero po pierwszej klatce (`gtk_widget_show` po `FlutterView` first frame; w szablonie Fluttera już tak jest, trzeba to sprawdzić);
  - Windows (`flutter_window.cpp` też pokazuje okno po pierwszej klatce) i macOS (`MainFlutterWindow`, `backgroundColor` z `NSAppearance`): zachowujemy tę kolejność.
- **Test.**
  - widget test: `ThemeStore` z zapisanym `dark` → pierwszy `pump` → `Theme.of(context).brightness == dark` bez dodatkowej klatki;
  - test web (Chrome, `tool/check.sh --live` albo osobny skrypt): zrzut przed załadowaniem silnika ma kolor tła z `boot`.

### 2.10 Zakaz kolorów i rozmiarów na sztywno

**Reguła.** Poza `packages/rc_ui/lib/src/theme/**` i plikami `*.g.dart` nie wolno w `lib/**` ani w `packages/rc_ui/lib/**` używać:

| Wzorzec (regex na kodzie bez komentarzy) | Zamiast tego |
|---|---|
| `Color\(0x`, `Color\.from(ARGB\|RGBO)`, `Colors\.(?!transparent\b)\w+` | `RcColors.of(context).…` |
| `TextStyle\(` z `fontSize:` lub `color:` | `RcTypography.of(context).p2.copyWith(color: …)` |
| `fontSize:\s*[0-9]` | `RcTypography` |
| `EdgeInsets\.\w+\([^)]*[1-9]` (liczba różna od 0) | `RcMetrics.of(context).spacing(…)`, `metrics.messagePadding` |
| `SizedBox\((width\|height):\s*[1-9]`, `BorderRadius\.circular\([1-9]`, `Radius\.circular\([1-9]` | `metrics.gap4`, `metrics.radiusMedium` |
| `BoxShadow\(` | `RcShadows.of(context)` |

**Egzekwowanie.**
- Test `test/architektura/bez_stalych_test.dart` w pakiecie głównym i `packages/rc_ui/test/architektura/bez_stalych_test.dart`:
  - czyta pliki `.dart`, usuwa komentarze i stringi, dopasowuje wzorce;
  - wypisuje `plik:linia: wzorzec → zamiennik`.
- Uruchamia go `tool/check.sh`, więc blokuje scalenie. Nie potrzeba nowej zależności (`custom_lint` nie jest na zaakceptowanej liście).
- Wyjątek pojedynczej linii: komentarz `// rc-token-ok: <powód>` w tej samej linii. Test liczy wyjątki i nie dopuszcza więcej niż 10 w całym repo. Każdy nowy wyjątek widać w review.
- Uzupełnienie: **test kanarka**.
  - Golden każdego komponentu renderujemy też motywem `canary`: każde pole `RcColors` ma unikalny, nasycony kolor, a typografia ma nietypowy rozmiar 13,37.
  - Test liczy kolory pikseli w obszarach pełnych (pomija krawędzie wygładzania: tylko piksele, których 8 sąsiadów ma ten sam kolor).
  - Każdy kolor musi należeć do zbioru kanarka albo być ich złożeniem z przezroczystością.
  - Widżet z kolorem na sztywno wypada od razu, nawet jeśli regex go nie złapał (np. kolor z `ColorScheme` Material, którego nie zmapowaliśmy).

## 3. Katalog komponentów

Wymiary w px logicznych dla profilu **desktop** przy `uiScale = 1`. Profil **touch** podaje różnice. Kolory to nazwy pól `RcColors`
(w nawigacji z `RcNavTheme.colors`). Fokus klawiatury wszędzie oznacza ramkę 1 px `strokeHighlight` z cieniem 2 px
`strokeExtraLightHighlight` i promieniem 4 (`fuselage/styles/mixins/templates.scss:7-21`), chyba że podano inaczej. Wzorzec: `wzorce/<nazwa>_{jasny,ciemny}.png`;
pełny ekran: `zrzuty/`. Komponentowe zrzuty fuselage (tylko jasne, 602 PNG, MIT) są w
`server/packages/fuselage/test/snapshots/` w źródłach (nie w repo). Nazwy podane w kolumnie „fuselage”.

### 3.1 Podstawowe (f1-motywy, `packages/rc_ui/lib/src/components`)

| Widżet | Wymiary | Stany → tokeny | Wzorzec |
|---|---|---|---|
| `RcButton` (primary, secondary, secondaryDanger, danger, success; rozmiary 40/32/28) | wys. 40 (modal), 32 (karta), 28 (mały); radius 4; ramka 1; tekst p2b (40) albo c2 (32/28); padding poziomy 14/12/8 | domyślny `<v>.background`/`<v>.font`; hover `backgroundHover`; pressed `backgroundPress`; fokus `backgroundFocus` + pierścień `shadowHighlight`; disabled `backgroundDisabled`/`fontDisabled` (`fuselage/styles/mixins/button.scss:11-53`) | `przyciski-primary-secondary`, `karta-home`; fuselage `inputs-button--states` |
| `RcIconButton` (zwykły, mały, z badge) | 28×28 (navbar, nagłówek, pasek), ikona 20, radius 4; touch: obszar 48 | tło przezroczyste, ikona `secondary.font`; hover `secondary.backgroundHover`; pressed/aktywny (np. otwarty panel) `secondary.backgroundPress`; disabled ikona `secondary.fontDisabled` (`fuselage/styles/variables/buttons.scss:139-155`; zrzut 06: aktywna ikona `#9ea2a8`) | `naglowek-pokoju`; fuselage `inputs-iconbutton--states` |
| `RcBadge` (secondary, primary, warning, danger; `small` = kropka) | min. 16×16, pigułka, padding 2/4, tekst micro 10/12, 700 | tło `badgeLevel1/2/3/4`, tekst `fontPureWhite` (`fuselage/components/Badge/*.scss`); warning: patrz §4.3 | `sidebar-wiersz-zaznaczony-badge`; fuselage `data-display-badge--*` |
| `RcStatusBullet` | 12 (mały 8); kształt zależny od statusu (`fuselage/components/StatusBullet/icons/*`) | `statusBulletOnline/Away/Busy/Offline/Disabled/Loading` | fuselage `data-display-statusicon--statuses` |
| `RcAvatar` | 16…200; radius: 16–18 → 2, 20–48 → 4, 332 → 8 (`fuselage/components/Avatar/*.scss`) | tło zastępcze `surfaceNeutral`; inicjał w kolorze z nazwy (paleta jak w oryginale, do ustalenia w RL-12) | `element-czlonka` |
| `RcTag` (default, primary, secondary, danger, warning, featured, disabled) | wys. 18, padding 2/4, radius 2, micro 10/12, 700 | default: `secondary.background`/`secondary.font`, hover `secondary.backgroundHover`; secondary-info: tekst `statusFontOnInfo`; featured: `surfaceFeatured`/`primary.font`; disabled: `surfaceNeutral`/`fontSecondaryInfo` (`fuselage/components/Tag/*.scss`) | `wiadomosc-tag-roli`; fuselage `data-display-tag--variants` |
| `RcBubble` (dymek separatora dnia, „bob” w DM) | wys. 20, pigułka, c2 12/16, 700 | `secondary.background`/`secondary.font` (próbka zrzutu: light `#e4e7ea`/`#1f2329`, dark `#353b45`/`#e4e7ea`) | `separator-dnia`; fuselage `data-display-bubble--secondary` |
| `RcDivider` | 1 px | `strokeExtraLight` (`fuselage/components/Divider/*.scss`) | |
| `RcTextField`, `RcSearchField`, `RcPasswordField` | wys. 40 (formularz) / 28 (navbar), radius 4, ramka 1, padding 0/16 (formularz), tekst p2 | spoczynek: tło `surfaceLight`, ramka `strokeLight`, tekst `fontTitlesLabels`, placeholder `fontHint`; hover ramka `strokeDark`; fokus ramka `strokeHighlight` + cień 2 `shadowHighlight`; błąd ramka `strokeError`, fokus cień `shadowDanger`; disabled tło `surfaceDisabled`, tekst `fontDisabled` (`fuselage/styles/variables/input-colors.scss`) | `pole-tekstowe-fokus` |
| `RcToggle` | 36×18 | włączony `primary.background` (próbka: light `#156ff5`, dark `#095ad2`), wyłączony `strokeDark` (do sprawdzenia w `fuselage/components/ToggleSwitch`) | `toggle` |
| `RcCheckbox` | 20×20, radius 2 | jak toggle | zrzut 06 („Also send to channel”) |
| `RcMenu` + `RcMenuItem` (popover ≥ 768) / `RcActionSheet` (< 768 i dotyk) | pozycja 28 (desktop) / 48 (touch), szer. min. ok. 150, nagłówek sekcji c1 | tło `surfaceLight`, cień `elevation2`; hover `surfaceHover`; pozycja niebezpieczna `fontDanger`; disabled `fontDisabled` | `menu-utworz`, `menu-akcji-wiadomosci` |
| `RcModal` | szer. 640 (< 600 pełny ekran z marginesem 16), padding 40/24, tytuł h2 24/32, przyciski 40 | tło `surfaceLight`, zasłona `surfaceOverlay`, cień `elevation2` | `modal` |
| `RcTooltip` | padding 4/8, c1 | `surfaceDark`/`fontWhite` | |
| `RcCard` (Home) | padding 20, radius 4 | `surfaceLight`, hover `surfaceHover` | `karta-home` |

### 3.2 Nawigacja (f1-motywy + f1-aplikacja)

| Widżet | Wymiary | Stany → tokeny (`RcNavScope`) | Wzorzec |
|---|---|---|---|
| `RcAppTopBar` | wys. 45, padding 8/16, przyciski 28, pole szukania 28 | tło `surfaceSidebar`; ikony `secondary.font` palety nav | `navbar` |
| `RcRoomListPane` | 280 / 320 (≥ 1600) / 336 (≥ 1920); < 768 szuflada 280 z cieniem `0 0 15 1 rgba(0,0,0,.3)` i zasłoną czerni 0,8 | tło `surfaceSidebar` | `sidebar-lista` |
| `RcRoomGroupHeader` | wys. 30, padding 4/12, c1 12/16 | tekst `fontHint` | `sidebar-lista` |
| `RcRoomTile` | desktop: condensed 28 (awatar 20), medium 36 (28), extended 44 (36, dwie linie: tytuł 20 + podgląd 16, czas po prawej); padding 4/12; radius 2; odstęp awatar–treść 4 (extended 8). Touch: 52 / 64 / 76, awatar 36, padding poziomy 16, tytuł 16/20, podgląd 14/20, data 12/18 | domyślny tekst `fontDefault` 400; **unread** tekst `fontTitlesLabels` 500 + `RcBadge`; hover `surfaceHover`; **selected** `surfaceSelected`; fokus pierścień; menu ⋮ 20×20 tylko na hover lub fokus (`fuselage/components/Sidebar/SidebarItem/SidebarItem.styles.scss:12-78`; DOM ekrany.md §4) | `sidebar-lista`, `sidebar-wiersz-zaznaczony-badge`; `zrzuty/19-sidebar-tryb-*`; fuselage `navigation-sidebar-item--room-row-*` |

Wysokość extended: przyjmujemy **44** (pomiar DOM). Wirtualizacja oryginału liczy 48 (`RoomList.tsx:35`), a w DOM jest 44. Flutter nie potrzebuje
stałej wysokości do wirtualizacji (`super_sliver_list`), więc bierzemy rzeczywistą.

### 3.3 Pokój i wiadomości (f1-wiadomosc, `packages/rc_ui/lib/src/message`; tokeny z f1-motywy)

| Widżet | Wymiary | Stany → tokeny | Wzorzec |
|---|---|---|---|
| `RcRoomHeaderBar` | 43 + linia 1; ikony 28; tytuł h4 16/24, 700; temat p2 (link) | tło `surfaceRoom`, linia `strokeExtraLight`; aktywna akcja `secondary.backgroundPress`; < 1024 część akcji w ⋮ | `naglowek-pokoju`, `naglowek-pokoju-dm` |
| `RcMessageTile` (pełny) | padding 4/24, kolumna awatara 36 (awatar 36, 2 px niżej), odstęp 8, nagłówek 20 (nazwa p2b 14/20, godzina c1 12/16), treść p2 14/20; jedna linia = 52. Touch: padding 4/12, nazwa 16/22 600, godzina 13/18, treść 16/22 | tło przezroczyste; **hover/fokus** `surfaceHover`; nazwa `fontTitlesLabels`; godzina `fontSecondaryInfo`, na hover `fontDefault` (`Messages.styles.scss:66-69`); treść `fontDefault`; **edytowana** tło `statusBackgroundWarning2`, tekst `statusFontOnWarning2`; **oczekująca** treść z kryciem 0,4 (`Messages.styles.scss:52-61`); **zaznaczona** jak hover | `wiadomosc`, `wiadomosc-sekwencyjna`; fuselage `message-message--*` |
| `RcMessageTile` (sekwencyjny) | 32 dla jednej linii; pusta kolumna 36 także na hover | jw. | `wiadomosc-sekwencyjna`, `zrzuty/20-wiadomosc-sekwencyjna-hover_*` |
| `RcMessageHoverToolbar` (desktop/web) | 162×34, padding 2, radius 4, ramka 1, 5 przycisków 28; 24 px nad wierszem, 20 od prawej | tło `surfaceRoom`, ramka `strokeExtraLight`, cień `elevation1` (`MessageToolbar.styles.scss:11-14`) | `pasek-akcji-wiadomosci` |
| `RcRoleTag` | jak `RcTag` default | | `wiadomosc-tag-roli` |
| `RcDayDivider` | wys. 36; linia 1 po obu stronach; dymek 20 (`RcBubble`) | linia `strokeExtraLight`; tekst `fontDefault` c2 (`MessageDivider.styles.scss:6-7`) | `separator-dnia` |
| `RcUnreadDivider` | linia 1 na całą szerokość, etykieta 16 przy prawej krawędzi, c2 | linia `strokeError`, etykieta `fontDanger` (`MessageDivider.styles.scss:9-10`; próbka: light `#ec0d2a`/`#d40c26`) | `separator-nieprzeczytanych` |
| `RcReactionChip` + `RcAddReactionChip` | wys. 22, padding 2, radius 4, ramka 1, emoji 14, licznik c1; odstęp 4 | domyślny tło `surfaceHover`, tekst `fontHint`; hover ramka `strokeDark`; **mine** tło `surfaceSelected`, ramka `strokeDark`, tekst `fontDefault` (`MessageReactions.styles.scss:9-57`) | `reakcja`; fuselage `message-message--lots-of-reactions` |
| `RcThreadSummaryRow` | 28: „View thread” (`RcButton` secondary 28, c2), dzwonek 28, awatary 16–20, tekst micro | `secondary.*`; nieprzeczytany wątek: `RcBadge small` (wzmianka danger, @all warning, inne primary; `ThreadMetricsUnreadBadge.tsx:6-23`) | `metryki-watku` |
| `RcInlineCode` | padding 0.8/3.2, ramka 1, mono 13/20, 600 | tło `surfaceNeutral`, tekst `fontDefault`, ramka `strokeExtraLight` (DOM `kod_inline`) | `formatowanie-kod-inline` |
| `RcCodeBlock` | padding 13, ramka 1, przycisk kopiowania 28, mono 13/20 | `RcCodeColors`: light tło `#ffffff`, tekst `#24292e` (DOM), składnia `github.css` (wartości do skopiowania z `highlight.js/styles/github.css` w tej samej wersji co biblioteka kolorowania; w źródłach RC brak tego pliku); dark z `tokens.json` → `codeBlockDark` | `blok-kodu` |
| `RcQuote` | padding 0/8, radius 2, ramka 1, lewa krawędź `strokeMedium` | tło `surfaceTint`, ramka `strokeExtraLight`; hover tło `surfaceHover`, ramka `strokeLight` (`Messages.styles.scss:173-181`) | `cytat-lista-link-wzmianki` |
| `RcMention` | inline, bez tła | o mnie `statusFontOnDanger`, inni `statusFontOnWarning`, @all `statusFontOnService1`, #kanał `statusFontOnInfo`; fokus ramka 1 `strokeHighlight` + cień 3 `strokeExtraLightHighlight` | `cytat-lista-link-wzmianki` |
| `RcLink` | p2, podkreślenie | `fontInfo` | jw. |
| `RcLinkPreviewCard` | szer. 368, radius 4, ramka 1, obraz do ok. 191, tytuł p2 (link), opis c1 | ramka `strokeExtraLight` (do potwierdzenia w `MessageGenericPreview.styles.scss:9-19`) | `podglad-linku` |
| `RcComposer` | stopka 112, padding boczny 24; ramka 90, radius 4, ramka 1; pole min. 52 (padding 16/12), maks. jak RN 200; pasek 28 z przyciskami 28 i odstępem 4; ≥ 1280: 14 akcji, poniżej 6 + ⋯. Touch: pole min. 48 | tło pola `surfaceLight`, pasek `surfaceNeutral`, ramka `strokeLight`; **fokus** ramka `strokeHighlight` + cień 2 `shadowHighlight`; wysyłanie: nieaktywne `secondary.fontDisabled`, aktywne `primary.background` | `kompozytor`, `kompozytor-fokus` |
| `RcComposerSuggestions` | wiersz 28 (desktop) / 48 (touch), awatar 20 | tło `surfaceLight`; zaznaczony wiersz: ramka `strokeHighlight` | `zrzuty/12-kompozytor_*` |
| `RcContextPanel` | 380 (600–1279), 38% treści (≥ 1280), nakładka (600–1023), pełny ekran (< 600); nagłówek 44, tytuł p2b | tło `surfaceRoom`, lewa linia `strokeExtraLight` | `panel-kontekstowy` |
| `RcMemberTile` | 36, awatar 28 | jak `RcRoomTile` w palecie treści | `element-czlonka` |
| `RcEmojiPicker` | popover 340×480, emoji 20, 9 kolumn; touch: arkusz od dołu, przycisk 44, kolumny `floor(szer/44)` | tło `surfaceLight`, wyszukiwarka jak `RcTextField` | `emoji-picker` |

## 4. Testy

Wszystkie testy wyglądu mają tag `golden` albo są zwykłymi testami jednostkowymi. Uruchamia je `tool/check.sh` (goldeny: `--golden`).

### 4.1 Testy jednostkowe motywu

- **Generator.** `dart run tool/gen_theme.dart --check` generuje kod do pamięci i porównuje z plikami w repo. Różnica oznacza błąd z poleceniem regeneracji.
- **Zgodność z tokenami.** Każde pole `RcColors` wbudowanych `light`, `dark` i `high-contrast` jest równe wartości z `tokens.json` (test czyta JSON z `docs/design`). `black` = `dark` + nadpisania z §2.4.
- **`copyWith` i `lerp`.** Dla każdego pola:
  - `copyWith(pole: X)` zmienia tylko to pole;
  - `lerp(a, b, 0) == a`, `lerp(a, b, 1) == b`, a `lerp(a, b, .5)` daje `Color.lerp` pola;
  - `lerp(a, null, t) == a`.

  Test jest generowany razem z klasą, więc obejmuje wszystkie pola.
- **Rozstrzyganie motywu.** Tabela przypadków §2.5: `auto` × jasność systemu × wysoki kontrast systemu × `darkVariant` × serwer z nadpisaniem i bez.
- **Parser `fontSize`.** `87.5%`→0,875; `14px`→0,875; `150%`→1,5; `24px`→1,5; `''`, `null`, `abc`→1,0; `500%`→2,0.
- **Motywy własne.** Poprawny import. Odrzucenie: `version: 2`, zły hex, za duży plik, zła `base`. Ostrzeżenia: nieznany klucz, kontrast. Eksport → import daje ten sam motyw. Pochodne dla bieli i `#2f343d` są blisko oryginału (ΔE76 < 3 dla `surfaceHover`, `surfaceNeutral`, `strokeLight`).
- **Synchronizacja.** `ThemeBloc` z atrapą `RestApi` i `ThemeStore`: odczyt, zapis, `pending` po błędzie sieci, oba warianty konfliktu, `black` wysyłane jako `dark`, motyw własny niewysyłany.
- **Bez stałych.** §2.10.

### 4.2 Golden każdego komponentu w każdym motywie

- **Macierz.** Każdy komponent z §3 × stany z tabeli (default, hover, focus, pressed, disabled, selected, unread, jeśli dotyczą) × motywy `light`, `dark`, `high-contrast`, `black`, `canary` × profile `desktop` i `touch` (gdy różne). Dodatkowo `uiScale` 1,0 i 1,5 dla `RcRoomTile`, `RcMessageTile` i `RcComposer`.
- **Plik.** `packages/rc_ui/test/goldens/<komponent>/<stan>_<motyw>_<profil>.png`. Jeden test buduje siatkę stanów jednego komponentu w jednym motywie, czyli jeden PNG na komponent, motyw i profil. Ogranicza to liczbę plików.
- **Determinizm.**
  - Fonty Inter (te same TTF co w aplikacji) ładuje `FontLoader` w `flutter_test_config.dart`; mono w testach to Inter (systemowe fonty mono różnią się między maszynami);
  - `debugDisableShadows = false`; stan hover przez `TestGesture` myszy, fokus przez `FocusNode.requestFocus`, pressed przez `startGesture` bez `up`;
  - DPR 1,0 dla zgodności z wzorcami;
  - goldeny generujemy i porównujemy tylko na Linuksie (CI i komputer agentów), bo inne systemy różnie rasteryzują tekst. Nie potrzeba nowej zależności: `matchesGoldenFile` z `flutter_test`. `alchemist` (research/04) tylko po akceptacji.
- **Wymiary.** Osobno od obrazów: `tester.getSize` każdego komponentu jest równe tabeli §3 (dokładnie, bez tolerancji) w obu profilach i przy `uiScale` 1,5 (× 1,5).

### 4.3 Kontrast WCAG z tokenów

**Test.**
- `packages/rc_ui/test/kontrast_test.dart` liczy kontrast (WCAG 2.x, luminancja sRGB; kolor z alfą najpierw nakładany na tło) z `RcColors` każdego motywu wbudowanego, dla listy par `kRequiredTextPairs` i `kRequiredUiPairs`;
- lista jest ta sama co w `scripts/kontrast.py` (pary opisują realne użycie w SCSS fuselage) plus pary paska bocznego i bloku kodu;
- progi: tekst 4,5, elementy interfejsu (WCAG 1.4.11) 3,0;
- `high-contrast` musi przejść wszystko bez wyjątków;
- `light`, `dark` i `black` mogą mieć tylko wyjątki z listy `kAcceptedOriginalExceptions`, każdy z uzasadnieniem.

**Wynik dla oryginału** (`python3 -I docs/design/scripts/kontrast.py --design docs/design --md`, 196 par): **16 par poniżej AA**.

| Zestaw | Motyw | Para (tekst / tło) | Hex | Kontrast | Próg | Użycie | Decyzja flutchat |
|---|---|---|---|---|---|---|---|
| web | light | `font-secondary-info` / `surface-hover` | #6c737a / #f2f3f5 | 4,33 | 4,5 | godzina na podświetlonym wierszu | Jak oryginał: na hover godzina ma `fontDefault` (11,26) |
| web | light | `font-hint` / `surface-hover` | #6c737a / #f2f3f5 | 4,33 | 4,5 | licznik w dymku reakcji | Licznik reakcji `fontDefault` (11,26); różnica wizualna minimalna |
| web | light | `font-annotation` / `surface-room` | #9ea2a8 / #ffffff | 2,56 | 4,5 | adnotacje | Nie używać `fontAnnotation` do tekstu; tylko ikony dekoracyjne |
| web | light | `font-pure-white` / `badge-background-level-3` | #ffffff / #f38c39 | 2,44 | 4,5 | badge warning (@all) | Tekst badge warning `fontTitlesLabels` #1f2329 (6,48) w light i HC; w dark biały na #955828 ma 5,67 |
| web | light | `stroke-light` / `surface-light` | #cbced1 / #ffffff | 1,58 | 3,0 | ramka pola w spoczynku | Wyjątek oryginału w light i dark (pole ma etykietę i placeholder); w HC ramka `strokeDark` (4,80) |
| web | dark | `stroke-light` / `surface-light` | #404754 / #262931 | 1,56 | 3,0 | jw. | jw. (w dark `strokeDark` miałoby 5,67) |
| web | high-contrast | `stroke-light` / `surface-light` | #cbced1 / #ffffff | 1,58 | 3,0 | jw. | **Poprawiamy**: HC używa `strokeDark` |
| web | sidebar (dark) | `status-font-on-info` / `status-background-info` | #8db6fc / #a8c3eb | 1,14 | 4,5 | baner w sidebarze | Banery nawigacji z palety light (5,00 / 3,81 / 4,82 / 5,46); success przyciemnić do `g900` w HC |
| web | sidebar (dark) | `status-font-on-success` / `status-background-success` | #58ad90 / #c1ebdd | 2,08 | 4,5 | baner | jw. |
| web | sidebar (dark) | `status-font-on-warning` / `status-background-warning` | #cfb26c / #feefbe | 1,79 | 4,5 | baner | jw. |
| web | sidebar (dark) | `status-font-on-danger` / `status-background-danger` | #d88892 / #f7cfd4 | 1,89 | 4,5 | baner | jw. |
| web | sidebar (dark) | `status-bullet-busy` / `surface-sidebar` | #c75765 / #2f343d | 2,97 | 3,0 | status busy | Wyjątek (kształt ikony też niesie informację, `StatusBullet/icons`); w HC kropka z obwódką `fontTitlesLabels` |
| web | dark | `.hljs-comment` / `.hljs` tło | #707880 / #1d1f21 | 3,69 | 4,5 | komentarz w kodzie | Wyjątek w dark; HC ma kod github |
| web | dark | `.hljs-number` itd. / `.hljs` tło | #cc6666 / #1d1f21 | 4,46 | 4,5 | liczby, literały | Wyjątek w dark (różnica 0,04) |
| mobile | light | `fontAnnotation` / `surfaceRoom` | #9ea2a8 / #ffffff | 2,56 | 4,5 | adnotacja | jak web |
| mobile | light | `fontWhite` / `badgeBackgroundLevel3` | #ffffff / #f38c39 | 2,44 | 4,5 | badge level 3 | jak web |

Wszystkie 196 par z wynikami są w [kontrast.json](kontrast.json). Dodatkowe liczby do decyzji z tabeli (`kontrast.py`, funkcja `ratio`):
- biały na `primary` light: 4,54;
- `fontSecondaryInfo` na `surfaceTint` light: 4,52;
- `fontHint` w sidebarze: 4,88;
- motyw `black`: `fontDefault` 12,35; `statusBulletBusy` 4,98.

Uwaga: tło hover różni się od tła wiersza tylko w stosunku 1,06–1,12 (light, dark, black). WCAG tego nie wymaga (hover nie jest jedynym nośnikiem informacji), ale fokus klawiatury zawsze dostaje ramkę.

### 4.4 Porównanie z wzorcem

Wzorce to wycinki ze zrzutów oryginału (DPR 1, Chrome). Piksel w piksel się nie zgodzą (inna rasteryzacja tekstu, subpiksele w Chrome).
Porównujemy więc to, co da się porównać uczciwie:
1. **Wymiary**: test z §4.2 (dokładne liczby z §3, pochodzące z DOM).
2. **Kolory powierzchni.**
   - Skrypt `tool/design/porownaj_wzorzec.py` (Pillow, wzorowany na `px.py` z weryfikacji) bierze golden komponentu i odpowiadający mu wzorzec;
   - dla każdego liczy histogram kolorów w obszarach pełnych (piksel otoczony 8 identycznymi), czyli bez tekstu i krawędzi;
   - kolory sprowadza do nazw tokenów przez odwrotne wyszukiwanie w palecie motywu;
   - wymaga, żeby zbiór nazw tokenów tła i linii był taki sam. Np. dla `RcComposer` fokus: `surfaceLight`, `surfaceNeutral`, `strokeHighlight`, `shadowHighlight`.
3. **Przegląd wzrokowy.** Ten sam skrypt składa arkusz „wzorzec | golden” dla obu motywów (`build/porownanie/<komponent>.png`). Scalający ogląda go przy zmianach komponentu. Arkusza nie commitujemy.

## 5. Zadania dla agentów

Konwencja jak w [PLAN.md](../PLAN.md): zlecenie w `tool/agents/zlecenia/<id>.md`, osobny worktree, raport w `docs/raporty/`.
Zadania z jednej fali nie dzielą plików. Każde musi przejść `tool/check.sh` (a goldeny `--golden`). Wielkość: S (≤ ½ dnia), M (≤ 1 dzień).

| ID | Zakres plików | Po | Wielkość | Kryteria odbioru |
|---|---|---|---|---|
| **WYG-01** Generator palet | `tool/gen_theme.dart`, `packages/rc_ui/lib/src/theme/generated/` | — | M | Generuje `rc_palettes.g.dart` (light, dark, high-contrast, palety nav, black) i `rc_colors.g.dart` (`RcColors`: 65 pól + 5 × `RcButtonColors`, `copyWith`, `lerp`, `==`, `hashCode`, `of`) oraz test pól; `--check` wykrywa nieaktualny kod; komentarz o wyjątku `secondary-danger-disabled`; tylko `dart:` i `package:` z pubspec |
| **WYG-02** Typografia, metryki, cienie | `theme/rc_typography.dart`, `rc_metrics.dart`, `rc_shadows.dart`, `packages/rc_ui/fonts/`, `pubspec.yaml` rc_ui (sekcja `fonts`) | — | M | Inter 400/500/600/700/800 TTF z licencją OFL; 15 stylów z `tokens.json`; `RcMetrics.desktop()`/`touch()` z liczbami z §3; `scaled()`; testy `lerp`/`copyWith` |
| **WYG-03** Motywy wbudowane i most do Material | `theme/rc_builtin_themes.dart`, `rc_theme_data.dart`, `rc_nav_theme.dart`, `rc_code_colors.dart` | WYG-01, WYG-02 | M | 4 motywy (§2.4) + `canary`; `buildThemeData` według tabeli §2.3; `RcNavScope`; test zgodności z `tokens.json`; test „żadne pole `ColorScheme` nie jest wartością domyślną Material” |
| **WYG-04** Bramka „bez stałych” | `test/architektura/`, `packages/rc_ui/test/architektura/` | — | S | Wzorce z §2.10; wyjątek `// rc-token-ok:` z limitem 10; test na próbce z celowymi naruszeniami (fixture w `test/architektura/probki/`, wykluczona z analizy) |
| **WYG-05** Kontrast w Dart | `theme/contrast.dart`, `packages/rc_ui/test/kontrast_test.dart` | WYG-03 | S | Wyniki dla par z `kontrast.json` zgodne z Pythonem (±0,01); HC bez wyjątków; poprawki z §4.3 wprowadzone w motywach (badge warning, ramka pola w HC, banery nav, licznik reakcji) |
| **WYG-06** Infrastruktura golden | `packages/rc_ui/test/flutter_test_config.dart`, `test/support/golden_matrix.dart`, `tool/design/porownaj_wzorzec.py` | WYG-03 | M | Helper siatki stan × motyw × profil; ładowanie fontów; hover, fokus i pressed jednym wywołaniem; test kanarka (§2.10); skrypt porównania kolorów i arkusza (§4.4) działa na jednym przykładowym komponencie |
| **WYG-07** Przyciski i ikony | `components/rc_button.dart`, `rc_icon_button.dart`, `rc_tap_target.dart` | WYG-06 | S | Stany z §3.1; obszar trafienia 48 na touch; goldeny 5 motywów; porównanie z `przyciski-primary-secondary` |
| **WYG-08** (zrobione) Badge, status, tag, dymek, separator | `components/rc_badge.dart`, `rc_status_bullet.dart`, `rc_tag.dart`, `rc_bubble.dart`, `rc_divider.dart` | WYG-06 | S | Warianty z §3.1; kształty statusów jak w `fuselage/components/StatusBullet/icons`; goldeny |
| **WYG-09** (zrobione) Pola i przełączniki | `components/rc_text_field.dart`, `rc_search_field.dart`, `rc_toggle.dart`, `rc_checkbox.dart` | WYG-06 | M | Stany spoczynek/hover/fokus/błąd/disabled; pierścień fokusu 2 px; goldeny; porównanie z `pole-tekstowe-fokus`, `toggle` |
| **WYG-10** (zrobione) Menu, arkusz, modal, tooltip, karta | `components/rc_menu.dart`, `rc_action_sheet.dart`, `rc_modal.dart`, `rc_tooltip.dart`, `rc_card.dart` | WYG-07 | M | Popover ≥ 768, arkusz < 768 i na dotyku; modal 640 / pełny ekran < 600; goldeny |
| **WYG-11** (zrobione) Awatar | `components/rc_avatar.dart` | WYG-06 | S | Promienie według rozmiaru; zastępczy inicjał; obraz przez `cached_network_image` za interfejsem (bez sieci w testach) |
| **WYG-12** (zrobione) Nawigacja: top bar, lista pokoi | `components/nav/` | WYG-07, WYG-08, WYG-11 | M | `RcAppTopBar`, `RcRoomListPane` (szuflada < 768), `RcRoomGroupHeader`, `RcRoomTile` (3 gęstości × 2 profile, unread, selected, hover, fokus); zawsze `RcNavScope`; porównanie z `navbar`, `sidebar-lista`, `zrzuty/19-*` |
| **WYG-13** (zrobione) Wiadomość: kafelek, toolbar, separatory | `packages/rc_ui/lib/src/message/` (uzgodnić z f1-wiadomosc, jeden właściciel) | WYG-07, WYG-08, WYG-11 | M | `RcMessageTile` pełny i sekwencyjny, stany edycji i oczekiwania, `RcMessageHoverToolbar`, `RcDayDivider`, `RcUnreadDivider`, `RcRoleTag`; wymiary 52/32; porównanie z wzorcami `wiadomosc*`, `separator-*` |
| **WYG-14** Treść: kod, cytat, wzmianki, reakcje, podgląd linku | `message/` (jw.) | WYG-13 | M | Tokeny z §3.3; kolorowanie kodu po akceptacji biblioteki (`re_highlight` w research/04 jest „wybór”, nie ma go w `pubspec`); do tego czasu kod bez kolorowania w `RcCodeColors.text` |
| **WYG-15** (zrobione) Kompozytor (wygląd) | `components/composer/` | WYG-09 | M | Ramka 90, pole 52/48, pasek 14/6 akcji według szerokości, stan fokusu i aktywnego wysyłania; porównanie z `kompozytor*` |
| **WYG-16** Panel kontekstowy i lista członków | `components/rc_context_panel.dart`, `rc_member_tile.dart` | WYG-12 | S | 380 / 38% / nakładka / pełny ekran według §3.3; goldeny 4 szerokości |
| **WYG-17** `ThemeBloc` i `ThemeStore` | `lib/theme/` | WYG-03 | M | Model §2.5; rozstrzyganie z testem tabelarycznym; zapis kluczy §2.8; `MaterialApp` z `theme`/`darkTheme`/`highContrastTheme`/`themeMode`; przejście lerp 200 ms (0 przy `disableAnimations`) |
| **WYG-18** Start bez błysku | `lib/main.dart` (część startowa), `web/index.html`, `web/manifest.json`, `android/app/src/main/res/{drawable,drawable-night,values,values-night}`, `ios/Runner/Assets.xcassets`, `ios/Runner/Base.lproj/LaunchScreen.storyboard` | WYG-17 | S | §2.9; widget test pierwszej klatki; ręczny zrzut web (Chrome z `prefers-color-scheme: dark` i zapisanym `light`) bez białej/ciemnej klatki; iOS/macOS/Windows do sprawdzenia w INF-10 |
| **WYG-19** Gęstość i rozmiar czcionki | `packages/rc_ui/lib/src/theme/rc_display_prefs.dart`, `lib/theme/display_*` | WYG-17 | S | Parser `fontSize` (§4.1); `uiScale` skaluje metryki i tekst; limity 2,0 / 1,3; zmiana motywu nie zmienia gęstości ani skali |
| **WYG-20** Synchronizacja z serwerem (THM-01) | `lib/theme/sync/` | WYG-17, F-01, KS-02 | S | §2.8 punkty 1–6; testy z atrapą `RestApi`; test `--live`: zapis `themeAppearence` na koncie testowym i przywrócenie poprzedniej wartości (z `/me`) w `tearDown` |
| **WYG-21** Ekran wyboru motywu (część PRF-04) | `lib/features/settings/theme/` | WYG-17, WYG-19, WYG-12 | S | Auto/jasny/ciemny/wysoki kontrast, wariant ciemny (ciemny/czarny), „jak globalnie” albo motyw serwera, gęstość, rozmiar czcionki; podgląd na żywo; golden ekranu |
| **WYG-22** Motywy własne: format (THM-03 część 1) | `packages/rc_ui/lib/src/theme/custom/` | WYG-05 | M | Parser, walidacja, pochodne i eksport według §2.6; testy z §4.1; ostrzeżenia kontrastu |
| **WYG-23** Motywy własne: UI (THM-03 część 2) | `lib/features/settings/theme/custom/` | WYG-22, WYG-21 | M | Lista, import (schowek; plik po akceptacji `file_selector`), eksport, usuwanie, prosty edytor `seed` + wybrane pola z podglądem i wynikami kontrastu |
| **WYG-24** Motyw per serwer (THM-04) | `lib/theme/` (rozszerzenie) | WYG-17, KS-06 | S | Nadpisanie per `ServerKey`; przełączenie serwera zmienia motyw płynnie; test rozstrzygania |
| **WYG-25** (opcja) Paleta administratora z `/theme.css` | `packages/rc_ui/lib/src/theme/custom/server_css.dart`, `lib/theme/` | WYG-22, WYG-24 | S | Parsuje tylko `--rcx-color-*` i `--rcx-sidebar-*`; nieznane ignoruje; włączane w ustawieniach; test na próbce CSS |
| **WYG-26** (zrobione) Ikony | `packages/rc_ui/fonts/RocketChatIcons.ttf`, `theme/generated/rc_icons.g.dart`, `tool/gen_icons.py` | WYG-01 | S | Font z `@rocket.chat/icons` 0.53.0 (MIT) bez znaków firmowych: Rocket.Chat, Google, GitHub, Adobe i innych; stałe `RcIcons`; plik licencji |

Kolejność fal:
- **Fala A** (równolegle): WYG-01, WYG-02, WYG-04;
- **fala B**: WYG-03, potem równolegle WYG-05, WYG-06 i WYG-17;
- **fala C** (komponenty, równolegle, rozłączne pliki): WYG-07, 08, 09, 11, potem 10, 12, 13, 15, 16, 14;
- **fala D**: WYG-18, 19, 20, 21;
- **potem**: WYG-22–26 (etap 3 backlogu).

Pozycje backlogu:
- INF-06 = WYG-01…06 + WYG-17;
- INF-07 = WYG-07…16;
- A11Y-05 (część kontrastowa) = WYG-05;
- THM-01 = WYG-20;
- THM-02 = WYG-19;
- THM-03 = WYG-22 + 23;
- THM-04 = WYG-24.

## 6. Otwarte kwestie

- `theme-custom-css`, zapis `themeAppearence`, `fontSize` i `sidebarViewMode` nie były zapisywane na żywym serwerze (żeby nie zmieniać danych testowych). Sprawdzi to test `--live` z WYG-20.
- Kolory składni `github.css` dla motywu jasnego trzeba wziąć z paczki highlight.js w wersji użytej przez wybraną bibliotekę kolorowania. W źródłach RC i w pobranym CSS serwera ich nie ma; pewne są tylko kolory bazowe z DOM: `#ffffff` i `#24292e`.
- Kolor wyłączonego przełącznika (`RcToggle`) i ramki domyślnej reakcji (`#cbced1` w DOM) nie zostały potwierdzone w SCSS. Przed zamknięciem WYG-08 i WYG-09 trzeba sprawdzić `fuselage/components/ToggleSwitch` i `templates.focus-state`.
- Wysokość wiersza extended: przyjęte 44 (DOM) zamiast 48 (kod wirtualizacji).
- Medium na dotyku (64) i `surfaceHover` w `black` (`#121212`) to nasze wartości. Nie ma ich w oryginale.
- Dane innych agentów (pokój `r-flutter-cors`, użytkownicy `r-adv-*`) są widoczne na zrzutach i wzorcach. Nie przeszkadza to porównaniu, bo porównujemy wymiary i kolory, nie treść.
