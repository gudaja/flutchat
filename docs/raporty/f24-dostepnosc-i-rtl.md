# f24-dostepnosc-i-rtl: dostępność (A11Y-01, A11Y-05), układ od prawej do lewej (I18N-03), NAP-41

Gałąź `pc2/f24-dostepnosc-i-rtl`. Stan: kod, testy i goldeny gotowe. Nie zrobiłem prób na żywo
z czytnikiem (AT-SPI na Linuksie, drzewo dostępności Chrome), więc A11Y-01 nie jest
sprawdzone do końca. Dlatego ostatni commit ma tytuł NIE GOTOWE (szczegóły w części
„Czego nie sprawdzono”).

## Wyniki testów

| Bramka | Wynik |
|---|---|
| `tool/check.sh --live --golden` (po ostatniej zmianie kodu) | OK: format, analyze, testy aplikacji i wszystkich pakietów (flutchat 52 s, rc_ui 24 s, rc_rest 83 s, rc_realtime 82 s, rc_data 43 s, rc_e2ee 17 s, rc_core 10 s) |
| Goldeny od lewej do prawej | bez zmian, poza opisanymi miejscami: komórki fokusu w motywie wysokiego kontrastu (A11Y-05) oraz przycisk „Odtwórz dźwięk” w powiadomieniach pokoju na dotyku (o 4 px wyżej) |
| Nowe testy zmian zachowania | każdy sprawdzony bez poprawki (podmiana plików na wersję sprzed zmiany): bez niej nie przechodzi |

Nowe pliki testów: `test/dostepnosc/ekrany_test.dart` (przejście po ekranach),
`test/architektura/kierunek_test.dart` i `packages/rc_ui/test/architektura/kierunek_test.dart`
(bramka kierunku), `packages/rc_ui/test/kierunek_test.dart`, `test/kierunek/*` (aplikacja
od prawej do lewej, goldeny), `packages/rc_ui/test/theme/rc_directional_icons_test.dart`,
`test/room_info/panel_parts_test.dart`, a także nowe przypadki w istniejących testach
(kontrast, wejście, kompozytor, komendy, nagłówek grupy, preferencje, pasek E2EE, wiele kont,
ograniczenie ruchu).

## A11Y-01: drzewo semantyki

### Test po ekranach

`test/dostepnosc/ekrany_test.dart` uruchamia całą aplikację na atrapach z dwoma kontami
(pasek serwerów) przy myszy (Linux, okno 1200×800) i na dotyku (Android, 400×800). Na każdym
ekranie sprawdza całe drzewo semantyki:

- element do kliknięcia bez nazwy (bez etykiety i podpowiedzi), poza polami tekstowymi, które
  mają nazwę w etykiecie pola;
- nazwę, w której powtarza się ten sam wiersz (podwójne czytanie po połączeniu węzłów);
- cel mniejszy niż 24×24 przy myszy, jeśli koło o średnicy 24 wokół jego środka zachodzi na
  inny cel (WCAG 2.2, kryterium 2.5.8 z wyjątkiem odstępu), i mniejszy niż 48×48 na dotyku.
  Pola tekstowe i przyciski w polach (np. „Pokaż hasło”) mają na dotyku wysokość pola jak
  w oryginale (40 px, w pasku nawigacji 28 px), więc tam obowiązuje próg 24. To odstępstwo
  opisuję niżej.

| Ekran | Mysz | Dotyk |
|---|---|---|
| Wybór serwera | OK | OK |
| Logowanie | OK | OK |
| Rejestracja | OK | OK |
| Reset hasła | OK | OK |
| Lista pokoi (dwa konta, pasek serwerów) | OK po poprawce 1 | OK po poprawkach 1 i 3 |
| Rozmowa w kanale | OK | OK |
| Rozmowa bezpośrednia | OK | OK |
| Panel: informacje o pokoju | OK | OK |
| Panel: członkowie | OK | OK po poprawce 3 |
| Panel: wątki | OK | OK |
| Panel: dyskusje | OK | OK |
| Panel: pliki | OK | OK |
| Panel: szukanie w pokoju | OK | OK |
| Panel: przypięte | OK | OK |
| Panel: z gwiazdką | OK | OK |
| Panel: wzmianki | OK | OK |
| Panel: powiadomienia pokoju | OK po poprawkach 4 i 5 | OK po poprawkach 4, 5 i 6 |
| Konto: profil | OK | OK |
| Konto: preferencje | OK po poprawce 2 | OK po poprawce 2 |
| Konto: bezpieczeństwo | OK po poprawce 2 | OK po poprawce 2 |
| Konto: historia urządzeń | OK | OK |
| Katalog | OK | OK po poprawce 3 |
| Szukanie wiadomości | OK | OK |
| Menu konta | OK | OK |
| Okno wylogowania (dwa konta) | OK | OK |
| Menu „Utwórz nowe” | OK | OK |
| Okno nowej rozmowy | OK | OK |

Razem 54 przypadki, wszystkie przechodzą. Poza testem zostały: wątek otwarty z wiadomości
(na atrapach bez wiadomości panel czeka bez końca), okna tworzenia kanału i dyskusji (atrapy
nie mają uprawnień `create-c`, więc pozycji nie ma w menu), galeria obrazów i okna E2EE.
Okna E2EE i pasek E2EE mają osobne testy semantyki w `test/e2ee`.

Kolejność czytania: węzły idą w kolejności układu (lista, rozmowa, panel). Od prawej do lewej
kolejność odwraca się razem z układem, co sprawdzają testy w `test/kierunek`. Ogłoszenia:
pasek E2EE jest regionem na żywo (jedno ogłoszenie przy pojawieniu się). Nowe wiadomości,
błędy i postęp ogłaszają mechanizmy z wcześniejszych zadań. Nie zmieniałem ich i nie
sprawdziłem ich na żywo z czytnikiem.

### Znalezione i poprawione błędy (każdy z testem i w osobnym commicie)

1. **Przycisk zwijania grupy na liście pokoi bez nazwy** (`RcRoomGroupHeader`). Przycisk ze
   stanem rozwinięcia miał w środku osobny węzeł nagłówka, więc sam nie miał nazwy, a AT-SPI
   czyta wtedy pusty przycisk. Teraz nagłówek zawiera przycisk, który bierze nazwę z tekstu.
   To wzorzec akordeonu z WAI-ARIA: nawigacja po nagłówkach działa, przycisk ma nazwę i stan.
2. **Przyciski sekcji preferencji i bezpieczeństwa bez nazwy** (`PreferenceSection`). Ten sam
   błąd i ta sama poprawka.
3. **Podwójne czytanie pól szukania** („Szukaj Szukaj”, „Szukaj członków Szukaj członków”,
   „Szukaj pokoju Szukaj pokoju (Ctrl+K)”). Podpowiedź zaczynająca się od nazwy pola nadal
   jest widoczna, ale nie trafia do semantyki (`RcTextField`). Wygląd się nie zmienił.
4. **Podwójne czytanie przełączników w panelach** („Wycisz @all i @here” dwa razy).
   `ToggleRow` łączył tekst etykiety z etykietą przełącznika.
5. **Podwójne czytanie pola wyboru** („Dźwięk: Domyślnie Domyślnie”). Etykieta pola zawiera
   już wartość, a tekst w polu dokładał ją drugi raz.
6. **Przycisk „Odtwórz dźwięk” 48×40 na dotyku.** Ramka na wysokość pola ścinała go. Teraz ma
   48 px wysokości, a ikona jest na dotyku o 4 px wyżej (goldeny dotyku zaktualizowane).

## A11Y-05: kontrast, ruch, cele dotykowe

### Kontrast liczony z tokenów

`packages/rc_ui/lib/src/theme/contrast.dart` i `packages/rc_ui/test/kontrast_test.dart`.
Przybyły rodzaje „duży tekst” (3:1) i „pierścień fokusu” (3:1) oraz pary elementów
sterujących (przełącznik, pole wyboru). Wysoki kontrast musi przejść wszystkie pary bez
wyjątków. W pozostałych motywach poniżej progu mogą być tylko wypisane wyjątki z powodem,
a test wykrywa też wyjątki, które przestały być potrzebne.

| Motyw | Tekst 4,5:1 | Duży tekst 3:1 | Sterowanie 3:1 | Fokus 3:1 |
|---|---|---|---|---|
| light | 53/55 | 4/4 | 15/17 | 4/8 |
| dark | 51/55 | 4/4 | 12/17 | 7/8 |
| high-contrast | 55/55 | 4/4 | 17/17 | 8/8 |
| black | 54/55 | 4/4 | 13/17 | 8/8 |

Poprawione w wysokim kontraście (jedyny motyw, w którym zmieniam paletę oryginału):

- pierścień fokusu `shadowHighlight` miał 1,23 i 1,11, a teraz ma kolor ramki
  `strokeHighlight` (4,6);
- ramka fokusu nawigacji na zaznaczonym pokoju miała 2,44, a teraz jest w kolorze `#d1ebfe`
  (6,9).

Odstępstwa oryginału zostawione w pozostałych motywach (pełne powody w
`kAcceptedOriginalExceptions`):

| Para | light | dark | black | Uwagi |
|---|---|---|---|---|
| ramka pola (input-border) | 1,58 | 1,56 | 1,82 | pole ma etykietę; hover i fokus mają mocniejszą ramkę |
| kropka „zajęty” w nawigacji | 2,97 | 2,97 | ok | stan niesie też kształt ikony |
| baner sukcesu w nawigacji | 3,81 | 3,81 | 3,81 | kolory palety light jak w oryginale |
| kod: built_in (github.css) | 3,49 | – | – | |
| kod: komentarz, liczby, usunięcia (Tomorrow Night) | – | 3,69 / 4,46 / 4,46 | – | |
| pierścień fokusu (#d1ebfe) na tle pokoju, jasnym, hover | 1,23 / 1,23 / 1,11 | ok | ok | przyciski, pola i wiersze mają obok ramkę 4,6 |
| ramka fokusu nawigacji na zaznaczonym pokoju | 2,44 | 2,44 | ok | pod nią pierścień 6,9 |
| włączony przełącznik: tor i gałka | ok | 2,36 | 2,76 | stan niesie też położenie gałki |
| zaznaczone pole wyboru | ok | 2,36 | 2,76 | stan niesie też znak zaznaczenia |

### Ograniczenie ruchu (`disableAnimations`)

Wcześniej ustawienie respektowały: okna, menu, arkusz akcji, przełącznik, podpowiedź,
szuflada, znacznik paska serwerów, zmiana motywu, strony w powłoce (bez przejścia), galeria
i pełny ekran. **Poprawione:** trasy wejścia (serwer, logowanie, rejestracja, reset hasła,
zaproszenie) przesuwały się przejściem stron Material. Przy ograniczeniu ruchu motyw ma teraz
przejścia o zerowej długości (`lib/src/app/reduced_motion.dart`, test w `test/app/app_test.dart`).
Przewijanie do wiadomości (`ensureVisible`) nie ma animacji. Nie znalazłem powtarzanych
animacji ani migotania poza wskaźnikami ładowania (opisane niżej).

### Cele dotykowe

Sprawdza je test po ekranach (wyżej). Przy myszy wszystkie cele spełniają 2.5.8 (24×24 albo
wymagany odstęp). Na dotyku wszystkie przyciski, wiersze i przełączniki mają co najmniej 48×48.

## I18N-03: od prawej do lewej

Tłumaczeń RTL nie ma, więc kierunek ustawiają testy i ukryty przełącznik trybu debug:
Ctrl+Alt+Shift+R albo `--dart-define=FLUTCHAT_DEBUG_RTL=true`, tylko w trybie debug
(`lib/src/app/debug_direction.dart`).

- **Bramka kierunku** (`test/architektura/kierunek.dart`) przegląda `lib/src` i `rc_ui` i nie
  przepuszcza fizycznych odstępów, wyrównań, `Positioned`, promieni, ramek, wymuszonego
  `TextDirection` ani ikon kierunkowych spoza `RcDirectionalIcons`. Wyjątek wymaga komentarza
  `// rc-kierunek-ok: powód`; jest ich 8 przy limicie 12: kolumny tabeli Markdown (2, jak
  `align` w HTML), pasek narzędzi kafla wiadomości, ikona zasobnika, plakietka przycisku z ikoną,
  blok kodu i kod w linii (zawsze od lewej), kotwica warstwy podpowiedzi kompozytora.
- **Ikony kierunkowe** (`RcDirectionalIcons`, `matchTextDirection`) odbijają się w RTL: strzałki
  wstecz i dalej, strzałka zwiniętej grupy, ikony wątku i odpowiedzi. Nie odbijają się ikony
  niekierunkowe (lupa, kłódka, odtwarzanie) ani odtwarzacz (strzałki przewijają czas).
- **Kierunek akapitu wiadomości** pochodzi z pierwszego silnego znaku (jak `dir="auto"`).
  Kod w linii i blok kodu są zawsze od lewej, a adres bez etykiety jest wstawką LTR.
- **Nazwy osób i pokoi** z silnymi znakami przeciwnego kierunku są izolowane (FSI…PDI, jak
  `<bdi>`): w kafelku wiadomości, kafelku pokoju i nagłówku. Kombinacje klawiszy w oknie
  skrótów, pole adresu i pole e-mail są zawsze od lewej.
- **Strzałki w bok** w siatce emoji i podglądzie komend zamieniają się w RTL.
- **Awatar** (kropka statusu przy końcu) i **pasek serwerów** (znacznik aktywnego konta,
  plakietka) są kierunkowe.

### Zrzuty od prawej do lewej (goldeny), opisane słowami

- `test/kierunek/goldens/aplikacja_szeroka_{light,dark}.png`: pasek serwerów (dwa konta
  z plakietkami) przy prawej krawędzi, obok niego lista pokoi. Awatary są po prawej, nazwy
  wyrównane do prawej, plakietka nieprzeczytanych po lewej stronie wiersza, a nagłówki grup
  wyrównane do prawej ze strzałką przed tytułem. Górny pasek: awatar konta po lewej, pole
  szukania z lupą po lewej i podpowiedzią po prawej. Rozmowa „general” jest w środku:
  nagłówek z nazwą po prawej i akcjami po lewej. W kompozytorze przycisk wysyłania (odbita
  strzałka) jest po lewej, a emoji po prawej. Panel informacji o pokoju leży przy lewej
  krawędzi i ma zamknięcie w lewym górnym rogu.
- `aplikacja_waska_{light,dark}.png`: telefon z szufladą listy pokoi otwartą od prawej (pod
  spodem przyciemniona rozmowa). U góry nazwa serwera z awatarem po prawej i rozwijana lista
  kont po lewej, a przycisk menu z plakietką w prawym górnym rogu.
- Goldeny ekranów `rtl_*` w jasnym i ciemnym motywie, przy myszy i na dotyku. Wejście: pola
  wyrównane do prawej, adres serwera nadal czytany od lewej („https://…”). Rozmowa i menu
  wiadomości: menu otwiera się w lustrzanym położeniu. Panel, preferencje, konto (profil,
  kody, usunięcie konta), okno skrótów: kombinacje od lewej („Ctrl + K”).
- Artefakt braku tłumaczeń: polskie zdania w RTL mają kropki i dwukropki po lewej, a zdania
  systemowe („Anna dołączyła…”) dzielą się na nazwę i resztę. W prawdziwym języku RTL tekst
  byłby w tym samym kierunku co układ, więc to nie są błędy interfejsu.

Przeglądy goldenów nie pokazały innych błędów: szuflada, panele, menu i pasek serwerów są po
właściwej stronie.

## NAP-41

- **Pasek hasła szyfrowania** przy tekście 200% w oknie 320 px zajmował 440 z 640 px. Przy
  dużym tekście (od 150%) albo oknie węższym niż 360 px pasek ma przycisk „Zwiń” lub
  „Rozwiń”. Przycisk jest osobnym celem poza przyciskiem całego paska. Pasek przewija się
  w najwyżej trzeciej części okna, a zwinięty pokazuje sam tytuł w dwóch wierszach. W zwykłym
  rozmiarze wygląd się nie zmienił (goldeny bez zmian). Test jest w `test/e2ee/e2ee_banner_test.dart`.
- **Okno wylogowania z menu konta** przy kilku kontach jest teraz tym samym oknem co na pasku
  serwerów: podaje nazwę serwera i login (np. „Firma (anna)”) i wylogowuje tylko to konto. Test
  jest w `test/app/multi_account_test.dart`. W pliku menu konta to jedna miejscowa zmiana.

## Decyzje

- Przy gałęzi bez tłumaczeń RTL nie dodawałem żadnych tłumaczeń. Nowe teksty interfejsu
  (zwijanie paska) używają istniejących kluczy „Zwiń” i „Rozwiń”.
- Font ikon nie ma odbić w tabeli GSUB, więc ikony kierunkowe to osobna klasa z
  `matchTextDirection`. Generatora ikon nie zmieniałem.
- Przycisk z nagłówkiem zastąpiłem wzorcem akordeonu WAI-ARIA, czyli nagłówkiem
  z przyciskiem w środku, zamiast przyciskiem z nagłówkiem w środku. Pierwotny układ był
  zgodny z oryginałem w przeglądarce, ale na Linuksie dawał przycisk bez nazwy.
- Próg celów przy myszy liczę zgodnie z 2.5.8, razem z wyjątkiem odstępu. Inaczej wiersze
  przełączników o wysokości 20 px z dużymi odstępami musiałyby zmienić wygląd.
- Na dotyku pola tekstowe zostają w wysokości oryginału (40 px, w nawigacji 28 px). Obszar
  trafienia pola obejmuje całą ramkę, ale nie da się go powiększyć ponad ramkę bez zmiany
  układu. Spełniają AA (24 px), ale nie 48 px.
- W commitach używam stopki ze zlecenia (`Co-Authored-By: Claude <noreply@anthropic.com>`).

## Co można odhaczyć

- **I18N-03**: tak.
- **A11Y-05**: tak. Zostają opisane odstępstwa oryginału w motywach poza wysokim kontrastem,
  pola tekstowe na dotyku poniżej 48 px i wskaźniki ładowania.
- **NAP-41**: tak.
- **A11Y-01**: test po ekranach i poprawki tak; próby na żywo nie.

## Czego nie sprawdzono i nie zrobiono

- **Próby na żywo z czytnikiem**: nie zrobiłem ich ani przez AT-SPI na Linuksie, ani w drzewie
  dostępności Chrome. Skrypt sesji prób (`test/helpers/linux_live_session.sh`) wyłącza most
  dostępności (`NO_AT_BRIDGE=1`) i nie uruchamia szyny AT-SPI. Próba wymaga dopisania
  `at-spi-bus-launcher` do własnej szyny sesji i włączenia `org.a11y.Status`, a do tego budowy
  aplikacji i kont na serwerze testowym. Nie zmieściło się to w sesji. Nie tworzyłem więc kont
  ani pokoi na serwerach, więc nie ma nic do sprzątania.
- W teście po ekranach nie ma wątku otwartego z wiadomości, okna tworzenia kanału i dyskusji
  ani galerii (powody wyżej).
- Wskaźniki ładowania (`CircularProgressIndicator`) kręcą się także przy `disableAnimations`.
  Są w wielu plikach, w tym w plikach innych zadań. Podpowiedź pola tekstowego znika
  z przejściem Fluttera (krótkie, bez ruchu).
- `ToggleRow` w panelach przełącza tylko kliknięciem w sam przełącznik, a nie w cały wiersz
  jak `PreferenceToggle`. Węzeł semantyki obejmuje cały wiersz, więc czytnik działa. Zmiana
  zachowania wykracza poza zakres zadania.
- Ogłaszania nowych wiadomości, błędów i postępu „raz i nie za często” nie sprawdziłem na żywo.
