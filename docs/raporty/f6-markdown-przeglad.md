# Raport f6-markdown-przeglad

Niezależny przegląd zadania f6-markdown-komendy: parser markdown, komendy slash, wiadomości
efemeryczne i UiKit. Kod porównywałem ze źródłami Rocket.Chat 9.1.2 (tag 9.1.2:
`packages/message-parser`, `packages/ui-kit`, `client/lib/chats/flows`,
`client/startup/slashCommands`, `client/lib/ActionManager.ts`, `useMessageBlockContextValue`,
`ee/server/api/apps/uikit.ts`, `server/api/v1/commands.ts`, `BeforeSaveMarkdownParser`) i z
serwerem testowym. Na serwerze używałem tylko własnych grup, usuwanych także po błędzie; na końcu
sprawdziłem, że żadna nie została. Ustawień serwera nie zmieniałem.

## Wynik w skrócie

| Obszar | Znalezione błędy | Poprawione |
|---|---|---|
| Parser, zgodność | 1 (czas bez strefy) | tak |
| Parser, odporność i czas | 0 | — |
| Linki | 0 w zakresie zadania (uwagi dla `rc_ui`/`room` niżej) | — |
| Komendy | 5 | tak |
| Wiadomości efemeryczne | 0 (uwagi dla ekranów niżej) | — |
| UiKit | 0 (drobne różnice pól opisane niżej) | — |

Commity z poprawkami (każda ma test, który bez niej nie przechodzi):

1. `Parser: godzina bez strefy w <t:…> daje 0 jak na serwerze`
2. `Komendy: przy błędzie sieci komunikat o niepewnym wyniku`
3. `Komendy: ta sama komenda wysłana ponownie w trakcie idzie raz`
4. `Komendy: przed wczytaniem listy nieznaną komendę rozstrzyga serwer`
5. `Komendy: odrzucona komenda nie kasuje wpisanego tekstu`
6. `Komendy: niepewny wynik także przy wyborze pozycji podglądu`

## 1. Parser: zgodność z serwerem

Nowe narzędzia w `packages/rc_core/tool/`:
- `md_fuzz.py [ziarno] [liczba] [zwykly|gesty]`: losowy generator ze stałym ziarnem. Składa
  znaczniki (domknięte i niedomknięte), wzmianki, adresy (różne schematy, IDN, punycode, cyrylica,
  `user:pass@`), e-maile, telefony, emoji (ZWJ, flagi, modyfikatory, keycap), emotikony,
  shortcody, polskie znaki, RTL i znaki sterujące kierunku, listy, zadania, cytaty, nagłówki,
  tabele, bloki kodu, znaczniki czasu, KaTeX, kolory, ucieczki, CRLF, tabulatory i NBSP. Tryb
  `gesty` daje krótkie teksty prawie z samych znaków specjalnych gramatyki.
- `md_compare.dart <pary.json>`: porównuje drzewa AST parsera z `md` nagranym przez
  `md_corpus.py record`.

Nagrane na serwerze 9.1.2, w nowych grupach, z tekstami, których autor parsera nie widział:

| Zestaw | Teksty | Różnice przed poprawką | Po poprawce |
|---|---|---|---|
| ziarno 20261223, zwykły | 1200 | 18 | 0 |
| ziarno 7, zwykły | 1500 | 0 | 0 |
| ziarno 11, gęsty | 2000 | 0 | 0 |
| teksty patologiczne ponad budżetem | 14 | 7 ponad budżetem (zamierzone) | — |

**Błąd: `<t:10:00>` i `<t:10:00:00>` bez strefy.** Wszystkie 18 różnic miały tę samą przyczynę.
Serwer zapisuje wtedy znacznik `"0"`: peggy podaje brak strefy jako `null`, a domyślne
`timezone = ''` w `timestampFromHours` działa tylko dla `undefined`. Powstaje
`new Date('…T10:00:00null')`, czyli Invalid Date, a `NaN | 0` daje 0. Parser liczył godzinę od
bieżącej daty. Teraz zwraca `"0"` jak serwer, więc wiadomość niewysłana albo E2E nie zmienia
czasu po zapisie. Godzina ze strefą (`<t:10:00+02:00>`) i daty ISO działają jak dotąd. Raport
autora opisywał to jako zamierzoną różnicę 3 („w strefie urządzenia”), ale serwer zachowuje się
inaczej. Do danych testowych trafiły tylko 3 pary, które wykryły błąd
(`test/fixtures/md_fuzz_regressions.json`, czytane przez `markdown_corpus_test.dart`). Test
jednostkowy, który zakładał stare zachowanie, poprawiłem zgodnie z serwerem.

Cały korpus (814 par autora, 3 regresyjne i 4700 losowych, razem 5517) zgadza się także po
kompilacji do JavaScriptu (`dart test -p chrome`, tymczasowy test z danymi w kodzie). Różni się
tylko znany przypadek ponad budżetem.

Opcje inne niż domyślne (kolory wyłączone, KaTeX `$`, własne domeny) sprawdziłem tylko w kodzie
(`getMarkdownConfig` serwera ↔ `MarkdownOptions.fromSettings`, zgodne). Na serwerze ich nie
porównywałem, bo wymagałoby to zmiany ustawień globalnych. Wszystkie pięć ustawień jest
publicznych (`settings.public`), więc klient je dostaje.

## 2. Parser: odporność i czas

**Wyjątki i stos.** Na czas pomiarów wyłączyłem awaryjny `catch` w `parseMarkdownDetailed`
(zmiana lokalna, niezatwierdzona), żeby każdy błąd był widoczny. Wejścia:
- 3000 losowych ciągów jednostek UTF-16 (z nieparzystymi surogatami);
- 300 losowych ciągów do 10 000 znaków z alfabetu gramatyki;
- 33 wzorce zagnieżdżeń (`*_`, `[`, `[a](`, `> `, `- [ ] `, `*[_`, `[**`, `<t:`, `\(`, `||` i inne)
  aż do limitu 10 000 znaków.

Wynik: ani wyjątku, ani przepełnienia stosu w VM i w Chrome (dart2js). Głębokość ograniczają
blokady ponownego wejścia w gramatyce i limit długości; listy zagnieżdżone wcięciem mają przy
10 000 znakach najwyżej ok. 140 poziomów. `parseMd` ucina drzewo na głębokości 32.

**Czas** (VM / Chrome; w Chrome zegar ma rozdzielczość 100 µs, więc mediana wychodzi 0):

| Zestaw | Mediana | 99. percentyl | 1000 wiadomości |
|---|---|---|---|
| typowy czat (krótkie, z wyróżnieniami, linkami i listami) | 6 µs / <100 µs | 18 µs / ≤100 µs | 8 ms / 8 ms |
| korpus autora (<1000 znaków) | 5 µs / — | 61 µs / ≤101 µs | 10 ms / 7 ms |
| losowy korpus (gęsty w znaczniki) | 42 µs / — | 580 µs / 500 µs | 86 ms / 70 ms |

Najgorszy przypadek przy 10 000 znaków: do 110 ms w VM i do 340 ms w Chrome (`- [ ] ` × 1500).
Przewijanie zwykłego czatu nie wymaga pamięci podręcznej.

**Budżet kroków na realnych tekstach.** Budżet kończy się na tekstach kwadratowych dla
gramatyki. Wśród realistycznych zdarzyło się to tylko w dwóch przypadkach: ok. 600 lub więcej
emoji bez spacji (od 1200 znaków) oraz jednoliniowy JSON od ok. 6000 znaków. Ten drugi
przekracza `Message_MaxAllowedSize` 5000. Serwer daje wtedy węzły `EMOJI`, a klient zwykły tekst
z tymi samymi znakami. Różnica jest niewidoczna, więc zostawiłem ją jako zamierzoną. Logi, ślady
stosu, CSV, base64, kod i tabele mieszczą się w 2–80 krokach na znak.

**Czy wynik można zapamiętać?** Tak, ale klucz musi zawierać:
- tekst (po `closeUnclosedCodeBlock`), `MarkdownOptions` (ma `==`/`hashCode`), a dla
  `messageBlocks` także `md` z serwera, `mentions`, `channels` i `isSystem`;
- datę UTC, bo `<t:gg:mm+strefa>` liczy się od bieżącej daty;
- strefę urządzenia, bo data ISO bez strefy liczy się w strefie lokalnej.

Wynik `markdownToMd` to zwykłe, modyfikowalne mapy, więc zapamiętaną wartość trzeba traktować
jako tylko do odczytu albo trzymać gotowe `MdBlock`. Przy zmierzonych czasach zalecam zapamiętywać
`List<MdBlock>` per wiadomość (`id` i `updatedAt`), a nie samo `markdownToMd`.

## 3. Linki

Prześledziłem tekst → `markdownBlocks` → `MdLink.clickable` → `onLinkTap` → `launchUrl`:
- `javascript:` (dowolna wielkość liter), `data:`, `vbscript:`, `file:`, `intent:`, `sms:`,
  `rocketchat:` są nieklikalne (lista dozwolonych: http, https, mailto, tel, ftp);
- `java\tscript:`, wiodąca spacja, `\u0001` przed schematem, miękki dywiz w `ht­tps` i
  `<javascript:…|x>` nie dają linku wcale;
- adresy UiKit i starych załączników przechodzą tylko jako http(s) z hostem (`uiKitSafeUrl`),
  a `appId` jest sprawdzane przed wstawieniem do adresu.

Uwagi poza zakresem plików (do `rc_ui`/`room`, web zachowuje się tak samo):
- tekst linku może udawać inny adres (`[https://bank.example.com](https://evil.example.com)`),
  podobnie `https://bank.example.com@evil.example.com/`, domeny z cyrylicą (`раураl.com`;
  `Uri` w Darcie nie zamienia ich na punycode) i znak RLO w adresie. Warto pokazywać host celu,
  gdy etykieta wygląda jak inny adres, albo pytać przed otwarciem;
- `RoomPage._openLink` sam nie sprawdza schematu i polega na `MdLink.clickable` w `rc_ui`.
  Dodatkowe `isClickableUrl` przed `launchUrl` byłoby tanią drugą zaporą.

## 4. Komendy slash

Porównanie z `processSlashCommand`/`sendMessage` web 9.1.2 i `commands.run` serwera. Znalezione
i poprawione błędy:

1. **Podwójne wykonanie przy drugim Enterze.** Ekran czyści pole dopiero po zakończeniu
   `submit` (web czyści przed wysłaniem). Ponowne wysłanie w trakcie wolnej komendy, np.
   aplikacji, wykonywało ją drugi raz. `CommandsCubit` pamięta teraz komendy w toku (nazwa
   i parametry) i powtórki nie wysyła.
2. **Niepewny wynik po błędzie sieci.** Po `RcNetworkException` serwer mógł komendę wykonać,
   a klient pisał „Coś poszło nie tak”, co zachęcało do ponowienia. Teraz komunikat brzmi „Nie
   wiadomo, czy komenda `/x` została wykonana… Sprawdź wynik, zanim spróbujesz ponownie”. Nowy
   klucz klienta `flutchat_Command_result_unknown` ma teksty pl/en. To samo dotyczy wyboru
   pozycji podglądu (`commands.preview` POST). Warstwa HTTP ponawia tylko po 429, który serwer
   odrzuca przed wykonaniem, więc sama niczego nie wykonuje dwa razy.
3. **Lista komend jeszcze niewczytana.** Komendy aplikacji klient zna dopiero z
   `commands.list`. Wczytanie trwa albo, przy `appsLoaded: false` lub błędzie, ponawia się
   z odstępem do 30 s. Do tego czasu `/poll …` dostawało fałszywe „Brak komendy”, a przy
   `Message_AllowUnrecognizedSlashCommand` szło do pokoju jako zwykła wiadomość. Teraz nieznaną
   nazwę rozstrzyga `commands.run`: dopiero odpowiedź „does not exist” daje komunikat albo
   wysyłkę tekstu. Uprawnienia sprawdza w tym przypadku serwer.
4. **Utrata wpisanego tekstu.** Literówka w nazwie, ścieżka (`/usr/bin …`), `//komentarz`, brak
   uprawnienia albo odmowa serwera kasowały pole na zawsze (web też). `CommandHandled` ma teraz
   `restoreText`: ekran wstawia go z powrotem, jeśli pole jest wciąż puste. Po błędzie sieci tekst
   nie wraca, bo kolejny Enter mógłby powtórzyć komendę.

Sprawdzone i bez błędów:
- tekst, który nie jest komendą: `hej /topic`, `/ x`, komenda w środku i druga linia (parametry
  to tylko pierwsza linia, jak `(.*)` w web);
- nazwy rozróżniają wielkość liter jak w kliencie web (serwer zmienia na małe, ale klient web
  wcześniej i tak odrzuca);
- zamknięcie cubitu w trakcie: brak `emit` po `close`;
- uprawnienia sprawdzane przy każdym `submit` funkcją, nie z pamięci;
- wątek: `tmid` w `commands.run`, a komunikaty klienta mają `threadId`;
- pokój E2E: przy `enabled: false` nie ma podpowiedzi, podglądu (`GET commands.preview` z
  parametrami w adresie) ani `commands.run`, a tekst idzie zwykłą, szyfrowaną ścieżką jak w web.
  Komendy klienta (`/shrug`) też idą zwykłą ścieżką, więc w pokoju E2E są szyfrowane (web wysyła
  je jawnie przez `chat.sendMessage`);
- pokój tylko do odczytu: web ukrywa pole, a serwer odrzuca wysyłkę; cubit nie ma tu nic do
  zrobienia.

Do podpięcia przez ekrany:
- `enabled` ma domyślnie wartość `true`. Ekran musi podać stan szyfrowania pokoju, zanim
  użytkownik może pisać;
- `UiKitSendMessage` ze starych przycisków załączników trzeba wysyłać z pominięciem
  `CommandsCubit.submit`. Web (`usePerformActionMutation`) nie przetwarza wtedy komend, więc
  przycisk bota z `msg: "/kick @x"` nie może wykonać komendy. Web blokuje też przycisk do końca
  wysyłki.

## 5. Wiadomości efemeryczne

- Nie trafiają do bazy, liczników ani powiadomień: `EphemeralMessageReceived` to osobny typ
  zdarzenia. `rc_data` i reszta aplikacji go nie obsługują (gałęzie domyślne), a lokalne
  powiadomienia pochodzą z innego strumienia.
- Inny pokój: filtr po `rid`. Duplikaty: po `_id`. Wylogowanie: żyją tylko w stanie cubitu
  pokoju.
- Uszkodzona ramka (brak argumentów, zły typ) nie przerywa strumienia: `parseChanged` jest
  w `try`.
- Uwaga dla ekranów: serwer wysyła efemeryczne bez `tmid` (np. `/invite` w wątku). Gdy żyją
  naraz cubit pokoju i cubit wątku, oba pokażą tę samą odpowiedź serwera. Web pokazuje ją tylko
  w osi pokoju. Nie zmieniałem tego, bo filtr po `tmid` ukryłby odpowiedź przed kimś, kto pisze
  w wątku na telefonie.

## 6. UiKit

Porównanie pole po polu z `ActionManager.emitInteraction`, `useMessageBlockContextValue`
i `ee/server/api/apps/uikit.ts`:
- ciało `blockAction` jest zgodne. Różnice: klient dokłada `tmid` (serwer go nie czyta), wysyła
  `payload.blockId: ''` zamiast pominięcia i `payload.value: null` zamiast pominięcia. Serwer nie
  waliduje ciała i przekazuje `payload` aplikacji bez zmian. Aplikacja zobaczy więc `''`/`null`
  zamiast `undefined`. Uznałem to za nieszkodliwe i nie zmieniałem;
- akcje wbudowane (`videoconf-core` join/callBack, `media-call-core` open-history, `mention-core`
  share-message) obsługuje klient, a pozostałe akcje tych samych `appId` idą do serwera, jak
  w web;
- `triggerId`: 5 s życia, odpowiedź przyjmowana raz (HTTP albo strumień), spóźniona odpowiedź
  odrzucona, a po zamknięciu cubitu brak `emit`. `Future.timeout` konsumuje późny błąd
  pierwotnego żądania;
- `isValidUiKitAppId` ma ten sam wzorzec co `isValidAppId` z ui-kit. Adres powstaje z
  zakodowanych segmentów.

Na serwerze testowym (bez aplikacji) `POST /api/apps/ui.interaction/<appId>` daje: nieistniejąca
aplikacja → 500 `Cannot read properties of undefined (reading 'call')`, `mention-core` z obcym
`actionId` → 500 `Invalid payload`, `videoconf-core` → 200 `{}`. Klient mapuje 500 na
`RcApiException`, co daje `UiKitActionError.failed`.

Odporność: 20 000 losowych mutacji JSON bloków, interakcji, starych akcji i tekstów oraz stopka
`preview` zagnieżdżona 100 000 razy. W VM i w Chrome nie było żadnego wyjątku; każdy poziom ma
`catch`. Wielkie dane parsują się liniowo.

Luka w pokryciu, nie błąd: ui-kit 9.1.2 ma dużo więcej typów bloków (`header`, `markdown`,
`alert`, `callout`, `card`, `carousel`, `container`, `data_table`, `data_visualization`,
`table`, `file`, `video`…) i elementów (`time_picker`/`timepicker`, `datetimepicker`, `*_select`
z użytkownikami i kanałami, `file_input`, `linear_scale`…). Model zostawia je jako
`UiKitUnknown*`, a ekran je pomija. Aliasy `checkboxes` i `radio_buttons` są obsłużone.

Uwaga dla ekranów: `UiKitCubit` czyta bloki raz, w konstruktorze. Po aktualizacji wiadomości
(aplikacja zmienia bloki) trzeba utworzyć nowy cubit.

## Odrzucone (nie błąd)

- Wyczerpanie budżetu kroków na tekstach patologicznych i na ponad 600 emoji bez spacji: tak
  zaprojektowano, a różnica jest niewidoczna.
- `closeUnclosedCodeBlock` przy wiadomościach E2E: web przy wyświetlaniu nie domyka (domyka
  nadawca przed szyfrowaniem). Klient domyka zawsze, co dla tekstów z innych klientów daje
  czytelniejszy blok kodu.
- `busy` UiKit na wiadomość, a nie globalnie jak w web: blokada przy wielu wiadomościach jest
  luźniejsza, ale niczego nie psuje.
- Komenda o nazwie pisanej wielkimi literami: odrzucana jak w web.

## Wyniki testów

- `tool/check.sh --live` (RC_URL=http://127.0.0.1:3000, RC_TEST_PASSWORD): **OK, wszystkie
  kroki** (format, analyze, flutchat, rc_core, rc_data, rc_realtime, rc_rest, rc_ui). Testy live
  komend (`commands_live_test.dart`, 4) i wiadomości efemerycznej (`live_test.dart`) sprawdziłem
  też osobno: przechodzą, nie są pomijane. Testy profilu i 2FA wymagają konta administratora i
  bez tych zmiennych są pomijane; ich nie dotykałem.
- Nowe i zmienione testy: `markdown_parser_test.dart` (godzina ze strefą, godzina bez strefy
  daje 0), `markdown_corpus_test.dart` (+3 pary regresyjne), `commands_cubit_test.dart` (+6:
  ponowne wysłanie w trakcie, błąd sieci, błąd sieci przy podglądzie, lista niewczytana ×2,
  `restoreText` w czterech istniejących testach).
- Ręcznie, poza bramką: porównanie 5517 par w Chrome, testy odporności i czasu w VM i Chrome
  (opisane wyżej; tymczasowe pliki nie trafiły do repo).

## Czego nie zrobiono

- UiKit na żywo z prawdziwą aplikacją: instalacja zmieniłaby serwer, czego zadanie zabrania.
- Porównanie opcji parsera innych niż domyślne na serwerze (wymaga zmiany ustawień).
- Porównanie z renderowaniem `fuselage-ui-kit`: to osobne repozytorium, poza tagiem 9.1.2.
- Uwagi dla `rc_ui`, `room` i ekranów (podszywanie się linków, druga zapora w `_openLink`,
  efemeryczne w wątku, `UiKitSendMessage` z pominięciem komend, `enabled` przed pisaniem) są
  poza zakresem plików tego zadania.
