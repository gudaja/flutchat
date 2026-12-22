# Ekrany oryginalnego klienta Rocket.Chat: zrzuty, wymiary, mapa komponentów

Stan na 2026-12-22. Serwer testowy Rocket.Chat 9.1.2 (`docker/rocketchat`), klient web wbudowany w serwer,
konto `alice`. Cel: domyślny wygląd flutchat ma być podobny do oryginału, a kolory i wymiary mają pochodzić
z motywu (theme), nie ze stałych w widgetach.

Podstawą twierdzeń są:
- **[DOM]**: pomiar w headless Chrome (`getBoundingClientRect`, `getComputedStyle`), viewport 1400×900, DPR 1, jeśli nie podano inaczej;
- **[zrzut]**: plik w `zrzuty/`;
- **[kod]**: ścieżka w źródłach (`server/` = Rocket.Chat 9.1.2, `mobile/` = Rocket.Chat.ReactNative, `desktop/` = Rocket.Chat.Electron).

## 1. Jak powstały zrzuty

- Chrome headless + `playwright-core` (ze skilla `run-web`) sterowany własnym skryptem. Viewporty: 1400×900, 1024×768,
  768×1024 i 390×844.
- Motyw jest emulowany przez `prefers-color-scheme` (`colorScheme` w kontekście Playwright). Ustawienia konta zostały
  bez zmian, bo `alice` ma `themeAppearence: auto`, a w trybie `auto` klient czyta motyw systemowy
  [kod: `server/packages/ui-client/src/hooks/useThemeMode.ts`].
- Tryby sidebara condensed/medium/extended zostały zmierzone bez zapisu preferencji na serwerze. Skrypt podmieniał
  `sidebarViewMode` w odpowiedziach `/api/v1/me` i w ramkach DDP (WebSocket) po stronie przeglądarki.
- Żeby nie zmieniać stanu „nieprzeczytane”, skrypt przechwytywał `POST /api/v1/subscriptions.read` i `POST /api/v1/chat.readThread`
  i odpowiadał na nie lokalnie. Nic nie zostało wysłane: kompozytor był wypełniony, ale bez wysyłki, a modal kanału
  był otwarty, ale bez „Create”.
- **Skutek uboczny:** pierwszy, rozpoznawczy przebieg otworzył wątek w `flutchat-private` przed włączeniem blokady
  `chat.readThread`. Przez to `tunread` tej subskrypcji ma teraz wartość `[]`, a wcześniej sidebar pokazywał przy tym
  pokoju niebieski badge „1” [zrzut rozpoznawczy, `subscriptions.get` przed i po]. Stan przywróci `./rc.sh seed`.
  Pozostałe liczniki są bez zmian: `general` i DM `bob` mają `unread: 1` [`subscriptions.get` po zakończeniu].
- Na zrzutach widać też dane innych agentów: pokój `r-flutter-cors` i użytkowników `r-adv-call-b` oraz `r-adv-e2e-b`
  w podpowiedziach `@`.
- Każdy zrzut sprawdziłem wzrokowo na arkuszach kontaktowych (8 wariantów na ekran). Zrzuty z nieudanym ładowaniem
  (sam spinner, błąd wyszukiwania) zrobiłem ponownie.
- Skrypty leżą w scratchpadzie sesji, który może zostać wyczyszczony: `<katalog-roboczy>/wyglad/`
  (`shots.js`, `measure.js`, `extra.js`, `common.js`). Hasło jest czytane z `.env` w trakcie działania i nie trafia do plików.
  Surowe pomiary są w `.../wyglad/out/pomiary-*.json` i `.../wyglad/out/extra-*.json`.
- Uwaga dla powtórek: 8 równoległych przeglądarek często zostawiało aplikację na spinnerze. Bezpiecznie działają
  najwyżej 2 przeglądarki naraz.

## 2. Lista ekranów i plików

Nazwy plików: `zrzuty/NN-ekran_{jasny|ciemny}_{1400|1024|768|390}.png`. Jest 18 ekranów × 2 motywy × 4 szerokości,
czyli 144 pliki, a do tego 4 zrzuty pomocnicze. Razem około 13 MB.

| Nr | Ekran | Adres / akcja | Co widać |
|---|---|---|---|
| 01 | logowanie | `/home` bez sesji | Logo, „Welcome to Rocket.Chat workspace”, karta „Login” (e-mail lub login, hasło z przełącznikiem widoczności, „Forgot your password?”, niebieski „Login”, „Create an account”), stopka z regulaminem, tło z łukami |
| 02 | glowna | `/home` | Strona Home: tytuł, „Welcome to Rocket.Chat”, karty (Create channels, Join rooms, Mobile apps, Desktop apps, Documentation); siatka 3+2 kolumn na 1400, 2 na 1024, 1 na 768 i 390 |
| 03 | sidebar | na ≥768 klik „Display” w navbarze; na 390 hamburger | Menu Display (Extended/Medium/Condensed, Avatars, Sort by Activity/Name, Group by Unread/Favorites/Types); na 390 otwarta szuflada |
| 04 | pokoj | `/channel/flutchat-history` | Lista wiadomości (130 w historii), wiadomości sekwencyjne bez awatara, tag „Owner”, kompozytor |
| 05 | dm | `/direct/bob` | Nagłówek DM (status), „You have joined a new direct message with”, separator dnia, pogrubienie/kursywa/skreślenie/`kod`, blok kodu z kolorowaniem, cytat, lista, link, wzmianki, emoji, podgląd linku, linia „unread messages” |
| 06 | watek | `/group/flutchat-private/thread/seedpriv0001` | Wiadomość z reakcją 👍 1, metryki wątku („View thread”, dzwonek, awatary uczestników, „1 replies, 9:39 PM”), panel wątku z kompozytorem i „Also send to channel” |
| 07 | czlonkowie | `/channel/flutchat-history/members-list` | Panel Members: wyszukiwarka, filtr Online/All, grupa „Owners (1)”, „Invite link”, „Add” |
| 08 | info | `/channel/flutchat-history/channel-settings` | Panel Channel info: duży awatar, Hide / Edit / ⋮, nazwa |
| 09 | menu-akcji | hover na wiadomości + ⋮ | Menu: Start a discussion, Follow message, Star, Mark unread, Copy link, Copy text, Report (czerwone); na 390 bottom sheet |
| 10 | pasek-akcji-wiadomosci | hover na wiadomości | Pływający pasek: dodaj reakcję, cytuj, odpowiedz w wątku, przekaż, ⋮ |
| 11 | emoji | przycisk emoji w kompozytorze | Picker: szukaj, zakładki kategorii, „Frequently used”, „Smileys & People”, „Skin tone” |
| 12 | kompozytor | tekst `Szkic *pogrubiony* i \`kod\` @b` | Aktywny „Send”, podpowiedzi „People” nad kompozytorem (wiersz z „Suggestion from recent messages” / „Not in channel”) |
| 13 | tworzenie-kanalu | `+` → Channel | Modal „Create channel”: Name (ikona #), Topic, Members, Private (toggle), Advanced settings, Cancel / Create |
| 14 | menu-utworz | `+` | Menu „Create new”: Direct message, Discussion, Channel, Team, Category |
| 15 | wyszukiwanie-pokoi | pole „Search rooms (Ctrl+K)”, wpisane `flut` | Lista „Results” pod polem w navbarze; na 390 pole rozwija się na całą szerokość navbara |
| 16 | wyszukiwanie-wiadomosci | `/channel/flutchat-history/rocket-search`, wpisane `historyczna 12` | Panel „Search messages”, podpowiedź o regex, wyniki z podświetleniem (żółte tło) |
| 17 | preferencje | `/account/preferences` | Panel Account (Profile, Preferences, Security, Personal access tokens, Accessibility & appearance) i akordeony preferencji |
| 18 | profil | `/account/profile` | Avatar, Name/Username, Status, Clear status after, Nickname, Bio, Email |
| 19 | sidebar-tryb-{condensed,medium,extended} | jasny, 1400, wycinek 280×420 | Porównanie trzech gęstości listy pokoi |
| 20 | wiadomosc-sekwencyjna-hover | jasny, 1400, wycinek | Hover na wiadomości sekwencyjnej: tło wiersza i pasek akcji, bez godziny po lewej |

## 3. Szkielet układu (web, ≥1024 px)

```
┌──────────────────────────── navbar 45 px (zawsze ciemny) ─────────────────────────────┐
│ ⌂ ▦ 🏪 ⇅ ＋        [ Search rooms (Ctrl+K) ………… 🔍 ]   ‹ ›                     (A)• │
├──────────────┬────────────────────────────────────────────┬───────────────────────────┤
│ sidebar      │ nagłówek pokoju 43 px + linia 1 px         │ panel kontekstowy         │
│ 280 px       ├────────────────────────────────────────────┤ 380 px albo 38%           │
│ (zawsze      │ lista wiadomości (padding 21/0/10)         │ nagłówek 44 px            │
│ ciemny)      │                                            │ (wątek, członkowie, info, │
│ grupy +      │                                            │  szukaj…)                 │
│ pokoje       ├────────────────────────────────────────────┤                           │
│ stopka 94 px │ kompozytor 112 px (ramka 90 px)            │ kompozytor wątku          │
└──────────────┴────────────────────────────────────────────┴───────────────────────────┘
```

- **Navbar i sidebar mają zawsze ciemną paletę**, także w motywie jasnym. Paleta `dark` jest wstrzykiwana na
  `.rcx-sidebar--main, .rcx-sidebar-rail, .rcx-sidepanel, .rcx-navbar`, a paleta motywu tylko na `.rcx-content--main, .rcx-tile`
  [kod: `server/apps/meteor/client/views/root/MainLayout/MainLayoutStyleTags.tsx`; DOM: tło navbara i sidebara
  `rgb(47,52,61)` w obu motywach]. **Wniosek dla Fluttera:** motyw musi mieć osobny zestaw kolorów dla „powierzchni nawigacji”,
  np. zagnieżdżony `Theme` albo `ThemeExtension` `NavSurfaceColors`. Nie może to być wspólny `ColorScheme`.
- Szerokość sidebara to `--sidebar-width: 17.5rem` (280 px), od 1600 px `20rem` (320 px), a od 1920 px `21rem` (336 px)
  [kod: `server/apps/meteor/client/styles/imports/general/variables.css:48-50`, `sidebar/SidebarRegion.tsx`; DOM przy 1600 i 1920].
- Krój: **Inter** (zmienny 100–900, ładowany przez serwer), dalej systemowe; ikony z fontu `RocketChat`; emoji z
  `rc-emoji-noto`; kod: `Menlo, Monaco, Consolas, "Liberation Mono", "Courier New", monospace` [DOM: `document.fonts`, computed style].

## 4. Tabela wymiarów (web, 1400×900, tryb medium)

Wartości w px. „Typografia” to rozmiar/wysokość linii i grubość.

### Navbar i sidebar

| Element | Wymiar | Typografia / odstępy | Źródło |
|---|---|---|---|
| Navbar (topbar) | wys. 45, padding 8/16 | 14 | DOM `.rcx-navbar` |
| Przycisk w navbarze | 28×28, radius 4 | ikona 20 | DOM `.rcx-navbar button` |
| Pole „Search rooms” | 622×28 (przy 1400) | 14 | DOM `[role=search]` |
| Awatar użytkownika (navbar) | 28 (z kropką statusu) | | DOM |
| Sidebar | szer. 280 (320 od 1600 px, 336 od 1920 px) | | DOM, kod `variables.css` |
| Nagłówek grupy („Channels”) | wys. 30, padding 4/12 | 12/16 | DOM `.rcx-sidebar-collapse-group__bar` |
| Element listy, **condensed** | wys. **28**, awatar **20** | tytuł 14/20 | DOM (podmieniony tryb), kod `sidebar/RoomList/RoomList.tsx:33` |
| Element listy, **medium** | wys. **36**, awatar **28** | tytuł 14/20 | DOM, kod j.w. |
| Element listy, **extended** | wys. **44** w DOM (wirtualizacja w kodzie liczy 48), awatar **36**, dwie linie: tytuł 20 i podgląd ostatniej wiadomości 16, godzina po prawej | 14/20 | DOM, kod j.w. (`extended: 48`) |
| Padding elementu | 4/12, radius 2, odstęp awatar–treść 4 (extended 8) | | DOM `.rcx-sidebar-item` |
| Ikona typu pokoju / status | 20×20 (kropka statusu 12) | | DOM |
| Tytuł nieprzeczytanego pokoju | grubość 500, jaśniejszy kolor `rgb(242,243,245)`; zwykły 400 `rgb(193,199,208)` | | DOM |
| Zaznaczony pokój | tło `rgb(76,83,98)` | | DOM |
| Menu ⋮ elementu (na hover) | 20×20 | | DOM |
| **Badge** liczby nieprzeczytanych | min. 16×16, pigułka (radius 9999), padding 2/4; kolor wzmianki/DM: `rgb(180,60,76)`; badge wątku: niebieski (zrzut rozpoznawczy) | 10/12, 700 | DOM `.rcx-badge` |
| Stopka sidebara (logo, linki) | wys. 94, padding 12/16/8 | | DOM |

### Pokój

| Element | Wymiar | Typografia / odstępy | Źródło |
|---|---|---|---|
| **Nagłówek pokoju** | wys. 43 + linia 1 = 44; ikony 28×28, radius 4 | tytuł **16/24, 700**; temat/„Add topic” 14 (link) | DOM `.rcx-room-header` |
| Lista wiadomości | padding góra 21, dół 10 | | DOM `.messages-list` |
| **Wiadomość** (wiersz) | padding **4/24**, radius 2; jednolinijkowa = **52** | | DOM `.rcx-message` |
| **Awatar wiadomości** | **36×36** w kolumnie 36×40 (awatar 2 px niżej); odstęp do treści **8** | | DOM |
| Nagłówek wiadomości | wys. 20, odstęp 4 | nazwa 14/20 **700**; godzina **12/16**, kolor drugorzędny | DOM `.rcx-message-header` |
| Treść | padding 2/0 | **14/20**, 400 | DOM `.rcx-message-body` |
| **Wiadomość sekwencyjna** | wys. **32** (bez awatara i nagłówka, kolumna 36 pusta, także na hover) | | DOM `.rcx-message--sequential`, zrzut 20 |
| Reguła grupowania | ten sam autor i alias, < `Message_GroupingPeriod` (domyślnie 300 s), ten sam dzień, bez wiadomości systemowych; odpowiedź w wątku grupuje się z rodzicem | | kod `client/views/room/MessageList/lib/isMessageSequential.ts`, `server/settings/message.ts:178` |
| Hover wiersza | tło `rgb(242,243,245)` / ciemny `rgb(26,30,35)` | | DOM |
| **Pasek akcji (hover)** | 162×34, padding 2, radius 4, ramka 1; 5 przycisków 28×28; nachodzi ok. 24 px na górną krawędź wiersza, 20 px od prawej | | DOM `.rcx-message-toolbar` |
| Tag roli („Owner”) | wys. 18, padding 2/4, radius 2 | 10/12, 700 | DOM `.rcx-tag` |
| Kod inline | padding 0.8/3.2, ramka 1 | mono 13/20, 600 | DOM |
| Blok kodu | padding 13, ramka 1, przycisk kopiowania 28 | mono 13/20 | DOM `pre code` |
| Cytat | padding 0/8, radius 2, ramka 1 | 14/20 | DOM `blockquote` |
| Podgląd linku | stała szer. **368**, radius 4, ramka 1, obraz ok. 191 wys. | tytuł link 14, opis 12 | DOM `.rcx-message-generic-preview` |
| **Separator dnia** | wys. **36**; linia 1 px po obu stronach; dymek wys. 20 | **12/16, 700** | DOM `.rcx-message-divider` |
| **Znacznik nieprzeczytanych** | linia 1 px (czerwona) przez całą szerokość, etykieta „unread messages” przy prawej krawędzi, wys. 16, wycentrowana na linii (margin −8) | 12/16, 700, `rgb(212,12,38)` | DOM `.rcx-message-divider--unread` |
| **Dymek reakcji** | wys. **22**, padding 2, radius 4, ramka 1 `rgb(203,206,209)`, tło `rgb(242,243,245)`; emoji 14; obok przycisk „dodaj reakcję” 22×22 | licznik 12/16 | DOM `.rcx-message-reactions__reaction` |
| Metryki wątku | wiersz 28: „View thread” (28 wys., padding 4/6, radius 4, 12/16, 700), dzwonek 28, awatary uczestników, tekst „N replies, czas” | 10/12, 700 | DOM `.rcx-message-metrics__*` |
| **Kompozytor** | stopka 112, padding boczny 24; ramka **90** (radius 4, ramka 1, fokus `rgb(21,111,245)`); pole tekstowe min. **52** (padding 16/12) | 14/20 | DOM `footer.rc-message-box` |
| Pasek kompozytora | wys. 28, przyciski 28×28, odstęp 4; ≥1280 px: 14 przycisków (emoji, B, I, S, `</>`, blok kodu, lista, lista num., link, KaTeX, mikrofon, wideo, załącznik, +); ≤1024 px: 6 (emoji, B, ⋯, mikrofon, załącznik, +) | | DOM, pomiar responsywny |
| Przycisk wysyłania | 28×28, nieaktywny szary, aktywny niebieski | | DOM, zrzut 12 |

### Panele, modale i menu

| Element | Wymiar | Typografia | Źródło |
|---|---|---|---|
| **Panel kontekstowy (wątek, członkowie, info, szukaj)** | 380 (600–1279 px); 38% obszaru treści od 1280 px (np. 486 przy 1600, 602 przy 1920); poniżej 600 px cały ekran | | DOM przy 8 szerokościach, kod `client/providers/LayoutProvider.tsx:86` |
| Nagłówek panelu | wys. 44, padding 0/16 | tytuł 14/20, 700 | DOM `.rcx-vertical-bar__header` |
| Wiadomość w panelu wątku | jak w pokoju (awatar 36, padding 4/24) | | DOM |
| Kompozytor wątku | 158 (z checkboxem „Also send to channel” 20×20), ramka 90 | | DOM |
| Element listy członków | wys. 36, awatar 28 | 14/20 | DOM |
| Modal („Create channel”) | szer. **640** (przy 1400), wys. treści; padding ok. 40 | tytuł 24/32, 700; pola 14/20; przyciski 40 wys. | DOM `.rcx-modal` |
| Menu (Create new, Display, akcje wiadomości) | pozycja 28 wys., szer. ok. 150; na 390 bottom sheet na całą szerokość | 14/20; nagłówek sekcji 12 | DOM `[role=menu]`, zrzuty 03, 09, 14 |
| **Emoji picker** | 340×480 (wys. stała `x480`); emoji 1.25 rem = 20 px, 9 kolumn | | DOM, kod `server/packages/ui-emoji-picker/src/components/EmojiPickerContainer.tsx`, `EmojiElement.tsx` |
| Strona Home | tytuł 24/32; karty z przyciskami 32 wys. (12/16, 700) | | DOM |
| Przełącznik (toggle) | 36×18 | | DOM |

### Kolory pomocnicze (jasny | ciemny), zmierzone w DOM

Pełna paleta i tokeny są poza tym dokumentem. Tu są tylko kolory potrzebne do rozpoznania ekranów.

| Rola | Jasny | Ciemny |
|---|---|---|
| Navbar / sidebar | `rgb(47,52,61)` | `rgb(47,52,61)` (ta sama) |
| Tło treści / panelu | `#fff` | `rgb(31,35,41)` |
| Tekst wiadomości | `rgb(47,52,61)` | `rgb(193,199,208)` |
| Nazwa autora | `rgb(31,35,41)` | `rgb(242,243,245)` |
| Godzina | `rgb(108,115,122)` | `rgb(158,162,168)` |
| Linia pod nagłówkiem | `rgb(235,236,239)` | `rgb(51,56,66)` |
| Link | `rgb(9,90,210)` | `rgb(115,158,222)` |
| Wzmianka | `rgb(155,19,37)` | `rgb(216,136,146)` |
| Etykieta „unread messages” | `rgb(212,12,38)` | `rgb(216,136,146)` |
| Kod inline (tło) | `rgb(228,231,234)` | `rgb(45,48,57)` |
| Blok kodu (tło / tekst) | `#fff` / `rgb(36,41,46)` | `rgb(29,31,33)` / `rgb(197,200,198)` |
| Cytat (tło) | `rgb(247,248,250)` | `rgb(31,35,41)` |
| Ramka kompozytora (fokus) / tło | `rgb(21,111,245)` / `#fff` | `rgb(98,146,218)` / `rgb(38,41,49)` |
| Hover wiersza, tło reakcji | `rgb(242,243,245)` | `rgb(26,30,35)` |

## 5. Zachowanie przy różnych szerokościach (web)

Breakpointy fuselage: xs <600, sm ≥600, md ≥768, lg ≥1024, xl ≥1280, xxl ≥1600, xxxl ≥1920
[kod: `server/packages/fuselage-tokens/src/breakpoints.json`]. `isMobile = !md`, `isTablet = !lg`
[kod: `LayoutProvider.tsx:32-33`]. Pomiar z otwartą listą członków:

| Viewport | Sidebar | Panel kontekstowy | Nagłówek pokoju | Navbar | Pasek kompozytora |
|---|---|---|---|---|---|
| 1920 | 336, stały | 602 (38%), obok treści | 9 przycisków (z gwiazdką) | 8 przycisków | 14 |
| 1600 | 320, stały | 486 (38%), obok | 9 | 8 | 14 |
| 1280 | 280, stały | 380 (38%), obok | 9 | 8 | 14 |
| 1024 | 280, stały | 380, `position: absolute`, wizualnie obok treści (kompozytor się zwęża) | 9 | 8 | 6 |
| 768 | 280, stały | 488 = cały obszar treści, nakładka | 3 (gwiazdka, wideo, ⋮; reszta akcji w ⋮) | 7 (zamiast „Home” jest przycisk „Pages”) | 6 |
| 600 | szuflada (poza ekranem, −280) | 380 nakładka | 3 | 4 | 6 |
| 599, 390 | szuflada | **cały ekran** | 3 | 4: hamburger z badge, Pages, +, pole szukania, awatar | 6 |

Wąski ekran (<768, zrzuty `*_390`):
- **Sidebar jest szufladą** 280 px. Otwiera ją hamburger w navbarze, a badge na hamburgerze sumuje nieprzeczytane
  (na zrzutach „2”). Szuflada ma cień `0 0 15px 1px rgba(0,0,0,.3)` i animację `transform 0.3s`. Pod nią leży
  zasłona `rgb(0,0,0)` o kryciu 0.8, a klik w zasłonę zamyka szufladę [kod: `client/sidebar/SidebarRegion.tsx`; zrzut 03 390].
- **Navbar:** pole „Search rooms” zostaje w navbarze. Po fokusie rozwija się na całą szerokość i zakrywa przyciski
  [kod: `navbar.expandSearch` tylko dla `isMobile`; zrzut 15 390].
- **Nagłówek pokoju** pokazuje tylko gwiazdkę, nazwę, temat, wideo i ⋮. Pozostałe akcje trafiają do menu ⋮
  (`roomToolboxExpanded` tylko od lg).
- **Panele kontekstowe** (wątek, członkowie, info, wyszukiwanie) zajmują cały obszar pod navbarem i mają strzałkę
  powrotu lub ✕ [zrzuty 06–08, 16 przy 390].
- **Menu akcji wiadomości** to bottom sheet na całą szerokość [zrzut 09 390]. Pasek akcji pokazał się po najechaniu
  emulowaną myszą (zrzut 10 390). Zachowania przy dotyku nie sprawdzałem.
- **Emoji picker** zajmuje całą szerokość nad kompozytorem [zrzut 11 390].
- **Modal** zajmuje prawie całą szerokość z marginesem ok. 16 px [zrzut 13 390].
- **Strony Account** (preferencje, profil) na 390 są jednokolumnowe, a menu konta jest w szufladzie [zrzuty 17–18 390].
- Na 768–1023 sidebar zostaje stały. Panel kontekstowy przykrywa wtedy cały obszar treści [zrzuty `*_768`].

## 6. Klient mobilny (React Native): układ według kodu

| Obszar | Zachowanie | Źródło |
|---|---|---|
| Nawigacja telefon | `Drawer` typu `slide` z własną zawartością `Sidebar` (profil/status, Chats, Profile, Settings, Admin, Accessibility); swipe od krawędzi tylko na ekranach głównych; zasłona `rgba(0,0,0,backdropOpacity)`; w środku stos `ChatsStack` (lista pokoi → pokój → akcje, info, członkowie, wątki…) | `mobile/app/stacks/InsideStack.tsx:302-325` |
| Nawigacja tablet | master-detail, gdy `isTablet && width > 700`; master (lista pokoi) **321 px** z linią `hairlineWidth`, detail elastyczny, a ekrany poboczne w `ModalContainer` | `mobile/app/lib/hooks/useMasterDetail.tsx`, `lib/constants/tablet.ts`, `stacks/MasterDetailStack/SplitNavigator.tsx:85-92` |
| Element listy pokoi | wiersz **76** (expanded) / **52** (condensed), skalowany przez `fontScale`; padding poziomy 16, odstęp 8; awatar **36**; tytuł 16/20 (pogrubiony przy alercie); ostatnia wiadomość 14/20; data 12/18; tag 13 semibold, radius 4; swipe: akcje lewe i prawe (ulubione, przeczytane, ukryj, przenieś do kategorii) | `mobile/app/lib/hooks/useResponsiveLayout/useResponsiveLayout.tsx:21-22`, `containers/RoomItem/styles.ts`, `IconOrAvatar.tsx`, `Actions.tsx` |
| Tryby listy | Expanded / Condensed, przełącznik awatarów, sortowanie Activity / Alphabetical, grupowanie | `lib/constants/constantDisplayMode.ts`, `views/DisplayPrefsView.tsx` |
| Nagłówek pokoju | tytuł 16, podtytuł (status / temat / „pisze…”) 12, oba skalowane; wys. ok. 36.9 × `fontScale` | `containers/RoomHeader/RoomHeader.tsx:29-30,232` |
| Wiadomość | kontener padding 4/12, odstęp 8; awatar **36** × `fontScale` (limit 1.3), mały 20; treść z lewym marginesem 10; nazwa **16/22 semibold**; godzina 13/18; markdown 16/22 | `containers/message/styles.ts`, `components/MessageAvatar.tsx:12,27`, `components/User.tsx` |
| Reakcje | ramka 1, radius 4, min. szer. 46.3, odstęp 4; licznik 14/18 semibold; emoji 13 | `containers/message/styles.ts` |
| Obraz w wiadomości | min. wys. 200 (tablet 300), radius 4 | j.w. |
| Akcje wiadomości | długie przytrzymanie otwiera **ActionSheet** (bottom sheet): uchwyt 28, nagłówek z szybkimi reakcjami wys. 54 (okrągłe przyciski 36, margines 8, liczba zależna od szerokości), pozycje **48** × `fontScale` | `containers/MessageActions/Header.tsx:37-54`, `containers/ActionSheet/useActionSheetItemHeight.ts`, `useActionSheetDetents.ts:9` |
| Emoji picker | w bottom sheecie; przycisk emoji 44, kolumny = `floor(szerokość/44)` | `containers/EmojiPicker/styles.ts:5`, `EmojiCategory.tsx:62` |
| Kompozytor | pole min. **48**, maks. **200**; przyciski paska 24 z paddingiem 12; pasek formatowania, nagrywanie audio, autocomplete nad polem, „Send to channel” w wątku | `containers/MessageComposer/constants.ts`, `components/*` |
| Motywy | `light`, `dark`, `black` (OLED, oparty na `dark`) i tryb automatyczny | `mobile/app/lib/constants/colors.ts:4,97,190-218`, `views/ThemeView.tsx` |

Klient desktop (Electron) osadza klienta web. Dodaje pasek workspace'ów: górny pasek wys. 40 z kartami 52–235 × 32
albo pionową kolumnę, a na macOS odstęp 76 na przyciski okna [kod: `desktop/src/ui/components/windowChrome/appearance.ts:23`,
`TabBar/styles.tsx:85,171-174`].

## 7. Mapa komponentów: oryginał → flutchat

Nazwy widgetów Fluttera są propozycją. Kolumna „Motyw” wskazuje, które wartości mają pochodzić z `ThemeExtension`.

| Komponent RC web (klasa fuselage / plik) | Odpowiednik RN | Widget flutchat | Motyw (tokeny) |
|---|---|---|---|
| `.rcx-navbar` (`client/navbar/NavBar.tsx`) | brak (header stosu) | `AppTopBar` (45, przyciski 28, pole szukania z podpowiedziami) | `navSurface.*`, `topBarHeight` |
| `.rcx-sidebar--main` (`client/sidebar/Sidebar.tsx`) | `Sidebar` (drawer) + `RoomsListView` | `RoomListPane` (280, szuflada <768) | `navSurface.*`, `sidebarWidth` |
| `.rcx-sidebar-collapse-group` | `SectionHeader` | `RoomGroupHeader` (30, zwijany) | `typography.groupLabel` |
| `.rcx-sidebar-item` (`sidebar/RoomList/…`) | `RoomItem` | `RoomTile` (density: condensed 28 / medium 36 / extended 44–48) | `roomTile.density`, `badge.*` |
| `.rcx-badge` | `UnreadBadge` | `UnreadBadge` (pigułka 16, warianty: wzmianka, grupa, wątek, zwykły) | `badge.mention/group/thread/default` |
| `.rcx-status-bullet` | `Status` | `StatusDot` (12) | `status.online/away/busy/offline` |
| `.rcx-room-header` (`client/views/room/Header`) | `RoomHeader` | `RoomHeaderBar` (44, akcje zwijane do ⋮ <1024) | `roomHeaderHeight` |
| `.rcx-message` + `.rcx-message--sequential` | `containers/message` (`FullMessage`/`CompactMessage`) | `MessageTile` (pełny / sekwencyjny), `MessageGrouping` (300 s) | `message.padding`, `avatarSize`, `hoverColor` |
| `.rcx-message-header`, `.rcx-tag` | `User`, `Time` | `MessageHeader`, `RoleTag` | `typography.author/time/tag` |
| `.rcx-message-body` (gazzodown) | `markdown` | `MarkdownBody` (inline code, blok kodu z podświetlaniem, cytat, listy, linki, wzmianki, emoji) | `code.*`, `quote.*`, `mention.*`, `link` |
| `.rcx-message-divider` | `DateSeparator` | `DayDivider` (36, dymek 20) | `divider.*` |
| `.rcx-message-divider--unread` | separator „Unread” | `UnreadDivider` (czerwona linia i etykieta po prawej) | `unreadMarker` |
| `.rcx-message-reactions__reaction` | `Reactions` | `ReactionChip` (22, radius 4) i `AddReactionChip` | `reaction.*` |
| `.rcx-message-metrics__*` | `Thread`, `ThreadDetails` | `ThreadSummaryRow` („View thread”, dzwonek, awatary, licznik) | |
| `.rcx-message-toolbar` | `MessageActions` (ActionSheet) | `MessageHoverToolbar` (desktop/web) i `MessageActionSheet` (dotyk) | `surfaceRaised` |
| `.rcx-message-generic-preview` | `Urls` | `LinkPreviewCard` (368) | |
| `footer.rc-message-box` (`ui-composer`) | `MessageComposer` | `Composer` (min. 52 web / 48 mobile; pasek pełny lub skrócony z ⋯) | `composer.*`, `focusRing` |
| popup autocomplete kompozytora | `Autocomplete` | `ComposerSuggestions` (@, #, :, /) | |
| `.rcx-vertical-bar` (`Contextualbar`) | osobne ekrany (`ThreadMessagesView`, `RoomMembersView`, `RoomInfoView`, `SearchMessagesView`) | `ContextPanel` (380 / 38% / pełny ekran) z treściami: `ThreadPanel`, `MembersPanel`, `RoomInfoPanel`, `MessageSearchPanel` | `contextPanelWidth` |
| `ui-emoji-picker` | `EmojiPicker` | `EmojiPicker` (popover 340×480 albo bottom sheet) | |
| `.rcx-modal` (`CreateChannelModal`) | `CreateChannelView` | `CreateRoomDialog` (640 albo pełny ekran na telefonie) | |
| `[role=menu]` (`GenericMenu`) | ActionSheet | `AppMenu` (popover ≥768, bottom sheet <768) | |
| `ui-registration` `LoginForm` | `LoginView` | `LoginScreen` (karta na tle) | |
| `client/views/home` | brak | `HomeScreen` (karty) | |
| `client/views/account/*` | `ProfileView`, `UserPreferencesView`, `ThemeView` | `AccountShell` + `ProfileScreen`, `PreferencesScreen` (akordeony) | |

## 8. Wnioski dla implementacji motywów

1. Wszystkie wymiary z tabel z sekcji 4 (wysokości wierszy, awatary, paddingi, szerokości paneli) warto trzymać w jednym
   `ThemeExtension` (np. `RcMetrics`). Kolory warto trzymać w osobnych rozszerzeniach: dla treści i dla powierzchni nawigacji.
   W oryginale navbar i sidebar są ciemne w obu motywach.
2. Gęstość listy pokoi (28/36/44) to preferencja użytkownika, nie motyw. Powinna być parametrem `RoomTile`
   czytanym z ustawień konta (`sidebarViewMode`).
3. Breakpointy 600/768/1024/1280 sterują: szufladą sidebara (<768), panelem kontekstowym (pełny ekran <600,
   nakładka 600–1023, obok treści ≥1024, 38% ≥1280), liczbą akcji w nagłówku (≥1024) i pełnym paskiem kompozytora (≥1280).
4. Na telefonach (Android, iOS) lepiej trzymać się wzorców z klienta RN: większy krój (16/22), wiersze listy 76/52,
   bottom sheet dla akcji i emoji, master-detail na tabletach >700 px. Desktop i web powinny być bliższe klientowi web.
