# f27-czytnik-operatory-motywy: próby z czytnikiem (A11Y-01), operatory szukania (SRCH-05), własne motywy (THM-03)

Gałąź `pc2/f27-czytnik-operatory-motywy`. Stan: wszystkie trzy części zrobione i sprawdzone
testami. Próby na żywo z AT-SPI na Linuksie przeszły przez logowanie, listę pokoi, rozmowę,
wątek i ogłoszenia. W headless Chrome sprawdziłem drzewo dostępności ekranu serwera
i logowania. Logowanie w Chrome przez DevTools się nie udało, więc rozmowy w przeglądarce
nie sprawdziłem (opis w „Czego nie sprawdzono”). Uznaję zadanie za gotowe: brakujący kawałek
po stronie web dotyczy narzędzia do prób, a nie aplikacji. Drzewo semantyki jest wspólne dla
wszystkich platform i test po ekranach sprawdza je w całości.

## Wyniki testów

| Bramka | Wynik |
|---|---|
| `tool/check.sh --live` | testy wszystkich pakietów OK (flutchat 124 s, rc_ui 26 s, rc_data 125 s, rc_rest 179 s, rc_realtime 177 s, rc_e2ee 138 s, rc_core 21 s), analyze OK; format nie przeszedł przez jeden plik testu. Poprawione w `014b75c`, potem `dart format --set-exit-if-changed` czysto |
| `tool/check.sh --golden` | wszystkie testy razem z goldenami OK, analyze OK, ten sam jeden plik do formatu (poprawiony w `014b75c`) |
| Goldeny | zmienione tylko w preferencjach (14 plików: rząd przycisków „Nowy motyw”, „Importuj motyw…” pod kartami motywów). Obejrzane. Szukanie lokalne bez zmian |
| Nowe testy zmian zachowania | każdy sprawdzony bez poprawki (cofnięcie zmiany albo wyłączenie warunku): bez niej nie przechodzi |
| Pomiar szukania (`RC_PERF=1`, 200 000 wiadomości) | częste słowo 2,2 ms; słowo z wykluczonym słowem 1,5 ms; słowo z wykluczonym krótkim słowem 1,2 ms; samo wykluczenie 0,7 ms; fraza 4,3 ms; krótkie słowo bez trafień 24,5 ms. Zapis z indeksem 89,5 µs na wiadomość |

## A11Y-01: próby z czytnikiem

### Narzędzia

- `test/helpers/linux_live_session.sh` z `A11Y=1`: we własnej szynie sesji
  (`linux_session_bus.conf`) uruchamia `at-spi-bus-launcher --launch-immediately --a11y=1`,
  czeka na `org.a11y.Bus` i ustawia `org.a11y.Status IsEnabled`. Szyna pulpitu nie jest
  używana. Adres szyny sesji trafia do `KATALOG/bus.env` (prawa 600, usuwany na końcu),
  launcher kończy się razem z sesją.
- `test/helpers/atspi_tree.py` (systemowy `gi`/Atspi, nic nie instaluje): `tree [--hidden]
  [--json]` (rola, nazwa, stan, treść pól), `focus` (najgłębszy element z fokusem),
  `find`, `press` (akcja elementu), `events --seconds N` (ogłoszenia, fokus, zmiany nazw,
  zmiany dzieci, tekstu, stanu „busy”, w JSON).
- Chrome: skrypt jednorazowy poza repozytorium (CDP: `Accessibility.getFullAXTree`,
  `flutter build web --release`, własny profil w katalogu tymczasowym, serwer plików na
  wolnym porcie).
- Konta i pokój: `test/helpers/rc_fixture.py setup` na serwerze :3000 (konta jednorazowe,
  hasła w pliku stanu poza repozytorium, wpisywane do aplikacji przez `xdotool type --file -`,
  nigdy nie wypisane). Po próbach `rc_fixture.py cleanup` usunął konta i pokój, a pliku
  stanu już nie ma.

### Wyniki na Linuksie (AT-SPI, Xvfb :93, aplikacja debug)

| Ekran / sprawdzenie | Wynik | Uwagi |
|---|---|---|
| Wybór serwera | OK | heading „Połącz z serwerem”, text „Adres serwera” (fokus, treść), button „Dalej” |
| Błędny adres | OK | „To nie jest poprawny adres serwera.” w drzewie |
| Logowanie: drzewo | OK z uwagą | nagłówki „Rocket.Chat”, „Zaloguj się”, pola z nazwami. Pole hasła ma rolę `password text`, ale silnik nie ustawia mu stanu SHOWING (także z fokusem). To zachowanie silnika, poza aplikacją |
| Logowanie: Tab | OK po poprawce | kolejność: nazwa → hasło → Pokaż hasło → Nie pamiętasz hasła? → Zaloguj → Zmień serwer → Załóż konto. **Błąd:** „Zaloguj w przeglądarce” nie dostawał fokusu czytnika i nie miał akcji (`Semantics(excludeSemantics)` wycinał fokus i naciśnięcie). Poprawione w `c7581e0` z testem |
| Błędne hasło: ogłoszenie | OK (nowe) | jedno `object:announcement` „Nieprawidłowa nazwa użytkownika lub hasło.” Bez `RcLiveRegionAnnouncer` silnik Linux nic nie ogłaszał (sprawdzone wcześniej na błędzie adresu: tylko `children-changed`) |
| Lista pokoi | OK | pole „Szukaj pokoju”, przyciski paska („Strona główna”, „Katalog”, „Wyświetlanie”, „Utwórz nowe”), pokój „f18-…, Nowe wiadomości”, „Konto: …” |
| Rozmowa: kolejność wiadomości | OK | „autor, 21:46. Dzień dobry, plan na dziś w załączniku. Reakcje: thumbsup: 1 osoba.”, a pod nią przyciski reakcji i „Dodaj reakcję”. Obraz: „autor, 21:46. Obraz: plan.png.”, potem nazwa, rozmiar, Pobierz, Zwiń. Wątek: „… 1 odpowiedź w wątku.”, Zobacz wątek, Obserwuj wątek. Separator „Nieprzeczytane wiadomości”, nagłówek dnia „Dzisiaj” |
| Rozmowa: nazwa pokoju | OK po poprawce | **Błąd:** nagłówek z nazwą pokoju był czytany na końcu, po polu wiadomości. `Semantics(header)` bez `container` zlewał się z węzłem całej strony. Poprawione w `de79a4c`, po przebudowie heading jest przed osią |
| Nowa wiadomość | OK | jedno ogłoszenie „autor, 21:51. Pojedyncza nowa wiadomość.” |
| Seria 6 wiadomości co 0,3 s | OK | dwa ogłoszenia: „4 nowe wiadomości”, po 1,2 s „2 nowe wiadomości” (raz i nie za często) |
| Rozmowa: Tab | OK | pole wiadomości → przyciski formatowania (Emoji … Dołącz pliki) → pasek boczny |
| Wątek (panel) | OK | heading z treścią początku, „Dzisiaj”, „autor, czas. treść” dla początku i odpowiedzi, pole wiadomości |

### Wyniki w Chrome (Flutter web, CDP)

| Ekran | Wynik | Uwagi |
|---|---|---|
| Wybór serwera | OK | `heading "Połącz z serwerem" level=2`, `textbox "Adres serwera np. chat.firma.pl"`, `button "Dalej"` |
| Logowanie | OK z uwagą | nagłówki level 2, `textbox` z nazwami, przyciski z nazwami, kolejność Tab jak na Linuksie. Uwaga: w drzewie zostają ukryte formularze autouzupełniania silnika (`form > textbox, button "Prześlij"`), także formularz z ekranu serwera. Tworzy je silnik web dla `AutofillGroup` |
| Obszary `aria-live` | OK | silnik web sam tworzy `polite` i `assertive`, więc `RcLiveRegionAnnouncer` na web nic nie robi |
| Lista pokoi, rozmowa | nie sprawdzone | logowania nie udało się wykonać przez CDP (opis niżej) |

### Zmiany w aplikacji

- **`RcLiveRegionAnnouncer` (rc_ui, `1d3c11e`, `8c26045`)**: silnik Linux 3.50 obsługuje
  `SemanticsService.sendAnnouncement`, ale nie ogłasza `Semantics(liveRegion: true)`. Widżet
  słucha aktualizacji drzewa semantyki i ogłasza nowy albo zmieniony tekst obszaru na żywo,
  najwyżej raz na sekundę. Zmiany z tego czasu łączą się w jedno ogłoszenie z ostatnią
  treścią. Obszary widoczne w chwili włączenia czytnika nie są ogłaszane. Obszar rozlany na
  cały ekran (z polem, nagłówkiem albo listą, bo zabrakło `container: true`) jest pomijany.
  Domyślnie działa tylko na Linuksie poza przeglądarką. W aplikacji jest wstawiony raz,
  w `builder` w `lib/src/app/app.dart`.
- **`RcLoadingIndicator` (rc_ui, `c17fed8`)**: wspólny wskaźnik ładowania z etykietą dla
  czytnika („Wczytywanie…” albo tekst miejsca). Przy `MediaQuery.disableAnimationsOf` łuk
  stoi (3/4 okręgu, bez zegara i klatek), a czytnik nie słyszy „75%”. Kolory i grubość
  z motywu. Zastępuje `CircularProgressIndicator` we wszystkich ekranach poza
  `device_history_page.dart` (archiwum zmienia równolegle inny zespół). Paski postępu ze
  znaną wartością (wysyłanie, historia) zostały: nie obracają się.
- Test po ekranach (`fd0ef19`, `de79a4c`): nowe ekrany: wątek, tworzenie kanału, tworzenie
  dyskusji, galeria (podgląd obrazu z panelu plików), zaproszenie (sprawdzone, na serwerze
  konta), „Moje zespoły”, edytor motywu. „Historia na urządzeniu” była już w teście
  („historia urządzeń”, `/konto/historia`). Każdy nowy ekran sprawdza, czy naprawdę się
  otworzył. Nowa reguła: obszar na żywo nie może obejmować pola, nagłówka ani przycisku.
  Nowe ekrany wykryły dwa błędy, oba poprawione: „Ustawienia zaawansowane” w oknie kanału
  były czytane podwójnie, a nazwa obrazu w galerii zlewała się z tytułem nagłówka.
  Nowa reguła wykryła obszar na żywo rozlany na całą rozmowę (wskaźnik pisania, pasek
  połączenia, nagłówek pokoju), też poprawiony.
- Pomocnicze haki testów: `FakeAccounts.threads/teams/roomOperations`, `pumpRtlApp(configure:)`.

## SRCH-05: składnia operatorów (szukanie lokalne)

Rozbiór zapytania jest w czystym Darcie: `lib/src/local_search/search_operators.dart`,
test przypadków brzegowych w `test/local_search/search_operators_test.dart`. Obie wersje
językowe działają zawsze. Klucze są bez ogonków i wielkości liter (`przypięte:` = `przypiete:`).

| Polski | Angielski | Znaczenie |
|---|---|---|
| `od:ewa` | `from:ewa` | autor (login, potem jedyne pasujące imię, potem jedyny kandydat) |
| `w:wyjazdy` | `in:wyjazdy` | pokój (dokładna nazwa albo jedyny pokój, który ją zawiera) |
| `ma:plik` (`pliki`) | `has:file` (`files`) | wiadomości z plikiem |
| `ma:link` (`linki`, `odnosnik`) | `has:link` (`links`) | wiadomości z odnośnikiem |
| `przed:2026-12-09` | `before:…` | do tego dnia (wyłącznie, jak w Rocket.Chat) |
| `po:1.12.2026` | `after:…` | od następnego dnia (wyłącznie, jak w Rocket.Chat) |
| `przypięte:` (`tak`), `jest:przypięte` | `is:pinned`, `pinned:yes` | tylko przypięte |
| `-słowo`, `-"cała fraza"` | to samo | wykluczenie |
| `od:"Ewa Lis"`, `w:«nazwa z "cudzysłowem"»` | to samo | nazwy ze spacją |

Daty: `RRRR-MM-DD`, `D.M.RRRR`, `D-M-RRRR`, `D/M/RRRR` (ten sam separator), `dziś`/`dzisiaj`/
`today`, `wczoraj`/`yesterday`; rok od 1970, dzień sprawdzany.

Zasady:

- Nieznany operator albo nieznana wartość (`foo:bar`, `ma:kota`) to zwykły tekst.
- Niepełny operator (`od:`, `ma:pl`, `przed:2026-1`) nie daje błędu ani zapytania.
  Pole podpowiada osoby i pokoje pod kursorem.
- Operator i filtr pokazują ten sam stan. Pole wyboru „Z plikami”, osoba, pokój i data
  pokazują wartości z operatorów, a wybór w filtrze usuwa z pola odpowiadający operator.
  Wybór podpowiedzi wpisuje operator w pole.
- Brak osoby albo pokoju o tej nazwie: komunikat w wynikach zamiast pustej listy.
- Wykluczenia: w indeksie trygramów słowa od 3 znaków idą do `MATCH … NOT "słowo"`, krótsze
  do `NOT LIKE`. Samo wykluczenie bez dodatnich słów działa przez `NOT LIKE` (pomiar wyżej:
  bez spowolnienia).
- Ściąga operatorów jest widoczna w pustym stanie szukania. Przykłady składni zawsze od
  lewej, jak kod (wyjątek kierunku `rc-kierunek-ok`, 9 z 12).

Serwer Rocket.Chat (szukanie na serwerze nie zmienione) rozumie własne operatory
w `chat.search` (`parseMessageSearchQuery`): `from:`, `mention:`, `has:star`, `has:url`/
`has:link`, `has:location`, `is:pinned`, `before:`, `after:`, `on:`, `order:asc|desc`.
Wpisane w szukanie na serwerze trafiają tam bez zmian. Panel szukania w pokoju
(`room_search_cubit`) operatorów lokalnych nie rozbiera (decyzja: to szukanie serwera).

## THM-03: format pliku motywu

```json
{
  "format": "flutchat-theme",
  "version": 1,
  "name": "Nocny",
  "base": "dark",
  "colors": {
    "surface-room": "#101820",
    "font-default": "#e6e6e6",
    "button-primary-default": "#1d74f5",
    "nav-surface-light": "#0b0f14",
    "code-keyword": "#c678dd"
  }
}
```

- `base`: `light`, `dark`, `high-contrast`, `black` (brak → `light`). Tokeny, których nie
  ma w pliku, biorą wartość z motywu bazowego.
- Tokeny (153, w grupach: tła, obramowania, tekst, stany, odznaki, obecność, cienie,
  przyciski, nawigacja, kod): nazwy palety (`surface-room`), przyciski
  `button-<wariant>-<stan>`, nawigacja `nav-<token palety>`, kod `code-…`. Lista jest
  w `packages/rc_ui/lib/src/theme/rc_theme_tokens.dart`.
- Kolory: `#rrggbb` albo `#rrggbbaa`.
- Plik z zewnątrz jest niezaufany. Limit 64 KiB (sprawdzany przed odczytem), BOM jest
  dozwolony, nazwa ma od 1 do 60 znaków (znaki sterujące usuwane). Plik jest odrzucany
  w całości ze zrozumiałym powodem, gdy: nie jest JSON, ma inny `format`, nowszą `version`,
  zły `base`, nieznany token albo zły kolor (powód podaje token).
- Eksport zapisuje tylko zmienione tokeny, w kolejności listy, bez identyfikatora.

Edytor: kopia wbudowanego albo własnego motywu („{nazwa} (kopia)”), grupy tokenów (rozwinięte
tylko tła), wybór koloru bez biblioteki (HSV, krycie, pole hex), podgląd na żywo (pasek
nawigacji, dwie wiadomości, kod, odnośnik, znacznik, przycisk), ostrzeżenia kontrastu
(`contrast.dart`: pary poniżej progu, które w bazie przechodziły albo się pogorszyły),
Cofnij/Ponów (Ctrl+Z, Ctrl+Shift+Z, Ctrl+Y, do 100 kroków), przywracanie wartości tokenu,
nazwa, usunięcie z potwierdzeniem, import i eksport. Zapis automatyczny z opóźnieniem.

Motywy są w `SharedPreferences` (klucze `motywy_wlasne`, `motyw_wlasny`): na urządzeniu,
wspólne dla kont, odczytane przed pierwszą klatką (test „motyw własny już w pierwszej
klatce, bez mignięcia”).

## Decyzje

1. Operator ma pierwszeństwo przed filtrem tego samego pola. Wybór w filtrze usuwa operator
   z pola. Przy kilku `od:`/`w:` wygrywa ostatni. Daty: najwcześniejsze `przed:`
   i najpóźniejsze `po:`.
2. Niejednoznaczna nazwa osoby albo pokoju daje brak wyników z komunikatem, a nie zgadywanie.
3. `po:` liczy od następnego dnia, `przed:` do tego dnia wyłącznie, tak jak w Rocket.Chat.
4. Nieznany token w pliku motywu odrzuca cały plik. Pominięcie po cichu dawałoby inny motyw
   niż autora.
5. Motyw serwera (THM-04) ma pierwszeństwo przed własnym. Synchronizacja motywu z serwerem
   (THM-01) nie kasuje wyboru motywu własnego. Wybór wbudowanej karty go wyłącza.
6. Opisy par kontrastu są po polsku, w innych językach widać identyfikator pary.
7. „Ponów” ma ikonę `reload`, bo w czcionce ikon nie ma znaku „redo”.
8. `lib/src/app/app.dart` jest poza listą zakresu. Zmiany są minimalne: motyw własny
   w `themesFor` i `RcLiveRegionAnnouncer` w `builder`.
9. A11Y: drobne poprawki poza listą zakresu, potrzebne, żeby test po ekranach i próby
   przechodziły: `room_create/create_dialogs.dart`, `room/content/image_attachment.dart`,
   `room/room_page.dart`, `login/external_login_view.dart` oraz podmiana wskaźnika ładowania
   w ekranach (jedna linia na miejsce).
10. `RcLoadingIndicator` wymaga etykiety. Nieruchomy łuk ma ten sam rozmiar co obracający
    się, więc układ się nie zmienia.
11. Inne `Semantics(liveRegion: true)` bez `container` (ok. 40 miejsc w różnych ekranach)
    nie były zmieniane. Główne ekrany pilnuje nowa reguła testu, a ogłaszacz pomija obszary
    rozlane. Pełne przejście to osobne zadanie (niżej).

## Co można odhaczyć w `docs/BACKLOG.md`

- **A11Y-01**: próby na żywo z AT-SPI (Linux) zrobione, wskaźniki ładowania przy
  ograniczeniu ruchu zrobione, test po ekranach uzupełniony. Zostaje tylko rozmowa w Chrome
  (niżej). Proponuję odhaczyć i zostawić uwagę o web.
- **SRCH-05**: do odhaczenia.
- **THM-03**: do odhaczenia.

## Czego nie sprawdzono

- Prawdziwego czytnika ekranu (Orca) nie było. Ogłoszenia i fokus odczytane ze zdarzeń
  AT-SPI, czyli z tego samego, z czego korzysta Orca.
- Chrome: lista pokoi i rozmowa. Wpisywanie przez `Input.insertText` po `focus()` na
  ukrytym polu nie trafia do pól Fluttera, więc logowanie się nie udało. Trzeba by pisać
  klawiszami (`Input.dispatchKeyEvent` znak po znaku) albo zalogować się przez zapisaną sesję.
- Na żywo nie przeszedłem samą klawiaturą okien tworzenia kanału i dyskusji, galerii ani
  zaproszenia (są w teście po ekranach). Na żywo sprawdzone: logowanie, rozmowa, wątek.
- Stan SHOWING pola hasła na Linuksie i ukryte formularze autouzupełniania na web to
  zachowanie silnika, nie poprawiałem go.
- Reakcje są czytane nazwą skrótu („thumbsup”), a nie nazwą emoji po polsku. Bez zmian
  (osobny temat nazw emoji).
- Ok. 40 obszarów na żywo bez `container: true` poza głównymi ekranami (patrz decyzja 11),
  w tym `device_history_page.dart` (poza zakresem).
- Windows i macOS (silniki same ogłaszają obszary na żywo) nie były uruchamiane.

## Commity

| Commit | Zakres |
|---|---|
| `1bf6ada` | rozbiór operatorów szukania w czystym Darcie |
| `edd879a` | wykluczenia słów i fraz w `rc_data` (indeks i `NOT LIKE`), pomiar |
| `64d676f` | operatory w kubicie szukania lokalnego |
| `133a451` | ekran szukania: ściąga, podpowiedzi osób i pokoi, filtry zgodne z polem |
| `8fe1e8f` | motywy własne w rc_ui: tokeny w grupach, plik JSON, budowa z bazy |
| `280531b` | zapis motywów na urządzeniu, pierwsza klatka |
| `51048da` | edytor motywów w ustawieniach wyglądu |
| `b49b4b7` | edytor zgodny z bramkami (style kodu, ikona RTL, plik generowany) |
| `1d3c11e` | `RcLiveRegionAnnouncer` |
| `c17fed8` | `RcLoadingIndicator` w ekranach |
| `16acdf5` | `A11Y=1` w sesji na żywo, `atspi_tree.py` |
| `fd0ef19` | test po ekranach: nowe ekrany i dwie poprawki podwójnego czytania |
| `c7581e0` | przyciski logowania zewnętrznego fokusowalne dla czytnika |
| `53114f3` | `atspi_tree.py`: fokus najgłębszy |
| `de79a4c` | nagłówek pokoju i obszary na żywo w rozmowie jako osobne węzły |
| `8c26045` | ogłaszacz pomija obszar rozlany |
| `014b75c` | format testu |
