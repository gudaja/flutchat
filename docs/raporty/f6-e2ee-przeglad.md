# f6-e2ee-przeglad: niezależny przegląd szyfrowania end-to-end

Gałąź `pc2/f6-e2ee-przeglad`. Przegląd kodu z `f6-e2ee` (pakiet `rc_e2ee`, modele i kontrakt w
`rc_core`, blok E2EE w `rc_rest`) wobec źródeł Rocket.Chat 9.1.2 (`apps/meteor/client/lib/e2ee`,
`server/lib/e2e`, `server/meteor-methods/messages`) i żywego serwera z E2EE. Szukałem błędów, nie
stylu, zakładając złośliwy serwer albo złośliwego członka pokoju.

## Wynik w skrócie

Znalazłem i poprawiłem **10 błędów** (każdy ma test, który bez poprawki nie przechodzi, i osobny
commit). Najpoważniejsze trzy:

1. **Po rotacji nowe wiadomości szły starym kluczem**, czyli tym, który zna wyrzucony członek.
   Wystarczyło, że zdarzenie pokoju przyszło przed zdarzeniem subskrypcji (np. po ponownym
   połączeniu). Potwierdzone na żywym serwerze.
2. **Serwer mógł podać obcy klucz publiczny użytkownika.** Nowe urządzenie przyjmowało go bez
   sprawdzenia i szyfrowało nim własne klucze pokoi, które serwer mógł potem odczytać.
3. **Wylogowanie w trakcie startu albo wpisywania hasła zostawiało klucz prywatny na
   urządzeniu** i przywracało stan `ready` już po wylogowaniu.

Doszedł test odporności na 20 000 losowo uszkodzonych danych, atrapa serwera jest bliższa
prawdziwemu, a testy `live-e2e` mają nowy scenariusz przeglądu.

## Znalezione i poprawione

| # | Błąd | Skutek | Poprawka | Commit |
|---|---|---|---|---|
| 1 | `importGroupKey` nadawał zaimportowanemu kluczowi id sesji albo pokoju, nie sprawdzając prefiksu `E2EKey`. Gdy zdarzenie pokoju z nowym `e2eKeyId` przyszło przed zmianą subskrypcji, sesja brała stary `E2EKey` z pamięci jako nowy klucz. | Nowe wiadomości szły **starym kluczem pod nowym `kid`**: czytał je wyrzucony członek, a pozostali członkowie nie. Odtworzone na żywym serwerze. | Klucz o prefiksie innym niż oczekiwane id jest odrzucany. | `437dbc4` |
| 2 | `stop()` w trakcie `start()`, `enterPassword()` albo `confirmPasswordSaved()`. | Klucz prywatny **wracał do magazynu po wylogowaniu**, stan przechodził w `ready`, a klucze szły na serwer. | Epoka klienta sprawdzana po każdym `await`; przerwana operacja niczego nie zapisuje (a gdy zapis już trwał, usuwa klucze). | `bfd01d3` |
| 3 | `enterPassword` brał `public_key` z serwera bez sprawdzenia, czy pasuje do odszyfrowanego klucza prywatnego (oryginał robi tak samo). | Serwer podaje klucz atakującego, a klient szyfruje nim **własny `E2EKey`** nowych pokoi i rotacji, więc serwer poznaje klucz pokoju. | `UserKeyPair.load` porównuje `n` i `e` obu kluczy (`E2eFormatException`). | `87fd834` |
| 4 | Każdy tekst zaczynający się od `/` szedł jawnie w pokoju szyfrowanym (`prepareText`, `sendText`, `editText`). Tak samo robi oryginał. | Wyciek nieznanej komendy wysłanej jako wiadomość (`Message_AllowUnrecognizedSlashCommand`) i ścieżek plików w rodzaju „/tmp/…”. Gorzej przy edycji: `chat.update` z jawnym tekstem **serwer przyjmuje** i zapisuje. | Szyfrowane jak każda wiadomość. Komendy idą przez `commands.run` (CommandsCubit), więc tu nie trafiają. | `d1f9933` |
| 5 | Pokój szyfrowany w tej sesji przychodzi z `encrypted: false`, a klient od razu wysyła i edytuje jawnie. | Złośliwy albo pomylony serwer przełącza rozmowę na tekst jawny **bez śladu**. | Wysyłka jest blokowana (`E2eBlockReason.encryptionDisabled`) do potwierdzenia przez użytkownika (`allowPlaintext(rid)`). Wyłączenie z tego klienta nie blokuje. Blokada także dla pokoju „szyfrowanego” o nieznanym typie i dla pokoju szyfrowanego bez secure context (web po http). | `f60949a` |
| 6 | Sugestia z id posiadanego klucza była przyjmowana bez odszyfrowania (`importGroupKey` zwracał `true`). | `acceptSuggestedGroupKey` sprawiał, że serwer **zastępował mój `E2EKey`** niesprawdzonym kluczem. Każdy członek może podsunąć sugestię każdemu (sprawdzone w `provideUsersSuggestedGroupKeys`). Moje nowe urządzenie szyfrowałoby potem złym kluczem. | Klucz pod znanym id jest odszyfrowywany i porównywany. | `8a366fa` |
| 7 | Odpowiedź `error-keys-already-set` przy serwerze, który kluczy nie oddaje, ponawiała start rekurencyjnie bez końca. | Nieskończona pętla generowania par RSA. | Najwyżej jedno ponowienie. | `8216f32` |
| 8 | Odszyfrowana i nieodszyfrowana wiadomość zachowywała z jawnej części `urls`, `file`, `files`, `blocks`. | Serwer mógł dołożyć **zmyślony podgląd linku**, plik („faktura.pdf.exe”) albo bloki z przyciskami, które wyglądały na treść od nadawcy. | Te pola biorą się tylko z odszyfrowanego `content` (jak `msg`, `attachments`, `md`). | `87d49c6` |
| 9 | `attachQuotes` pobierał każdą cytowaną wiadomość dla każdego linku (także powtórzonego), rekurencyjnie. | Jedna wiadomość pełna linków dawała u każdego czytającego **1860 zapytań** (test: 60 linków, każdy cytuje 30). | Najwyżej 10 różnych cytatów na wiadomość. | `01b154f` |
| 10 | Odszyfrowanie brało najpierw klucz z `oldRoomKeys` o danym `kid`, także pod id bieżącego klucza. | Wpis pod bieżącym id (członek przez `suggestedOldRoomKeys`, serwer przez `oldRoomKeys`) **psuł odczyt wszystkich nowych wiadomości**. | Id bieżącego klucza zawsze oznacza bieżący klucz; takie wpisy są pomijane. | `a3b677d` |

Poza tym:

- `a9c2bff`: limit iteracji PBKDF2 przyjmowanych z serwera obniżony z 10 mln do **1 mln**
  (klient web zapisuje 100 000). PBKDF2 liczy się w bieżącym izolacie, więc 10 mln oznaczało
  kilka do kilkunastu sekund zawieszenia przy każdej próbie hasła. Oryginał nie ma żadnego
  limitu. Za mała liczba iteracji z serwera niczego nie osłabia: klient zawsze zapisuje
  własne 100 000, a odczyt z małą liczbą wymaga szyfrogramu, którego serwer bez hasła nie
  wytworzy.
- `0a67624`: atrapa `resetRoomKey` działa teraz jak serwer 9.1.2. Obejmuje tylko subskrypcje
  z `E2EKey` albo `E2ESuggestedKey`, usuwa sugestie i `suggestedOldRoomKeys`, zastępuje kolejkę
  (do 50, bez sprawdzania klucza publicznego) i odrzuca pokój bez `e2eKeyId`. Wcześniej
  zostawiała sugestie po rotacji.
- `df3795f`: test odporności `fuzz_test.dart` na 20 000 przypadków. Uszkadza wiadomości (bity
  w IV i szyfrogramie, skróty, zamiana treści między wiadomościami, złe typy, przypięte),
  pokoje, subskrypcje, klucze pokoi (skrócone, z odwróconym bitem, poprawne RSA bez JWK w
  środku, A128CBC), klucze prywatne (iteracje, IV, sól, `$binary`), pliki (klucz, IV, skrót,
  bajty) i teksty z linkami i wzmiankami (sprawdza też ReDoS). Wynik: żadnego wyjątku spoza
  pakietu. Jako odszyfrowana pokazuje się tylko treść naprawdę zaszyfrowana kluczem pokoju,
  dziennik nie zawiera hasła, a klient nadal działa w prawdziwym pokoju. Trwa około 1 s.
- `f6cc341`: nowy test na żywym serwerze (opis w „Wynikach testów”).

### Zmiany w API, które musi znać integracja (rc_data, lib/)

- Nowy powód blokady `E2eBlockReason.encryptionDisabled` i metoda
  `E2eClient.allowPlaintext(rid)`. Przy tej blokadzie UI pokazuje: „Szyfrowanie w tym pokoju
  zostało wyłączone. Wysyłać bez szyfrowania?”. Dopiero po zgodzie użytkownika wywołuje
  `allowPlaintext` i ponawia wysyłkę. Propozycja ARB: `e2eEncryptionDisabledConfirm`,
  pl „Szyfrowanie w tym pokoju zostało wyłączone. Wysłać wiadomość bez szyfrowania?”,
  en „Encryption was turned off in this room. Send without encryption?”.
- `sendText` i `editText` szyfrują też tekst od `/`. Komendy muszą iść przez `commands.run`, a
  do `sendText` trafia tylko to, co ma być wiadomością.
- `enterPassword` może rzucić `E2eFormatException`, gdy serwer podał niepasujący klucz
  publiczny (stan `error`). Komunikat dla użytkownika: „Klucze szyfrowania na serwerze są
  niespójne” (proponowany klucz ARB `e2eKeysInconsistent`).
- `E2eDecrypted` i `E2eUndecryptable` nie mają już `urls`, `file`, `files` ani `blocks` z jawnej
  części wiadomości. Integracja **nie powinna pytać serwera o podgląd linków** z odszyfrowanego
  tekstu (`oembed`): adres trafiłby na serwer jawnie.

## Odrzucone albo pozostawione (z uzasadnieniem)

- **Brak powiązania treści z nadawcą, wiadomością i czasem.** Szyfrogram skopiowany przez serwer
  do innej wiadomości tego samego pokoju odszyfruje się jako treść tamtej wiadomości (pokazuje
  to test odporności). Autora (`u`) ustala serwer. Oryginał działa tak samo, a protokół
  Rocket.Chat nie ma tu podpisów, więc poprawka wymagałaby zmiany formatu niezgodnej z innymi
  klientami. Zostaje jako ryzyko.
- **Podstawienie klucza pokoju przez serwer.** Klucze rozdawane są przez serwer i szyfrowane
  kluczami publicznymi z serwera, bez uwierzytelnienia. Serwer może więc: (a) podać członkom
  swój klucz publiczny jako cudzy, (b) zmienić `e2eKeyId` i podsunąć sugestię swoim kluczem
  pokoju, (c) po restarcie klienta podać dowolny `E2EKey`. Klucz pokoju nie jest przechowywany
  lokalnie, zawsze pochodzi z serwera. Tego nie da się naprawić bez zmiany protokołu (odciski
  kluczy porównywane poza serwerem, podpisy). Zostało tylko to, co możliwe po stronie klienta:
  własny klucz publiczny jest sprawdzany (#3), sugestia pod znanym id musi być tym samym
  kluczem (#6), stary klucz nie przesłania bieżącego (#10), zmiana `e2eKeyId` widoczna jest w
  `roomStates` (`waitingKeys`, potem `ready`). **Odcisku klucza nie dodałem:** bez drugiej
  strony (web i mobile go nie pokazują) użytkownik nie miałby z czym go porównać.
- **Wymuszenie rozdania klucza wyrzuconemu członkowi.** Serwer decyduje, kto czeka na klucz
  (`usersWaitingForE2EKeys`, `getUsersOfRoomWithoutKey`), a klient nie zna listy członków
  niezależnie od serwera. To cecha protokołu.
- **v1 (AES-CBC) bez uwierzytelnienia.** Wiadomość v1 odszyfrowana starym kluczem A128CBC
  pokazuje się jak każda inna (`E2eDecrypted`). Obniżenia wersji nie ma: algorytm wynika z JWK
  klucza (A256GCM nie przyjmie IV 16 B, a A128CBC IV 12 B). Serwer może jednak zmieniać bity
  starych wiadomości v1 (zwykle psuje to JSON). Takie klucze ma tylko bardzo stara historia,
  więc nie dodałem flagi, zostaje jako ryzyko.
- **Ponowienie wysyłki pliku tym samym kluczem i licznikiem.** `rooms.media` ma `retry: true`, a
  `read()` szyfruje od nowa tym samym kluczem AES-CTR. Dla tego samego pliku szyfrogram jest
  identyczny, więc nic nie wycieka. Gdyby plik zmienił się między próbami, serwer dostałby dwie
  wersje pod tym samym strumieniem klucza (XOR treści). Nowy klucz na każdą próbę wymagałby
  zmiany kontraktu `uploadEncryptedMedia` (metadane są w tym samym żądaniu). Pozostawione.
  Integracja powinna czytać plik z niezmiennej kopii.
- **Spam prośbami `e2ekeyRequest`.** Każda prośba członka to zapytanie REST i szyfrowanie RSA
  dla oczekujących. Oryginał nie ma ograniczenia. Pozostawione (DoS, nie wyciek).
- **Reset kluczy na innym urządzeniu usuwa stary klucz prywatny z tego urządzenia** (decyzja 8
  z `f6-e2ee`). Historii zaszyfrowanej tylko starym kluczem to urządzenie już nie odczyta.
  Pozostawione (oryginał używałby nieaktualnych kluczy i psuł rozdawanie).
- **`E2E_Enable=false` w trakcie sesji:** wysyłka idzie jawnie wszędzie, także w pokojach z
  `encrypted: true`, jak w oryginale i zgodnie z serwerem. To ustawienie administratora, nie
  pokoju. Blokuję tylko brak secure context (#5).
- Liczba iteracji `iterations: 1` z serwera: odczyt ze zbyt małą liczbą iteracji jest
  nieszkodliwy (patrz `a9c2bff`).
- Sprawdzone bez zastrzeżeń:
  - IV losowy z CSPRNG (`webcrypto.fillRandomBytes`) przy każdym szyfrowaniu: 12 B dla GCM,
    16 B dla klucza i licznika pliku, nowy klucz pliku przy każdym `send`.
  - Tag GCM sprawdza BoringSSL lub WebCrypto, a długość IV jest sprawdzana przed
    odszyfrowaniem.
  - Szyfrogram RSA musi mieć 256 B, czyli klucz 2048 bitów (krótszego klucza publicznego od
    serwera nie da się użyć).
  - Hasło losowe to 12 słów BIP-39 bez obciążenia (132 bity).
  - Komunikaty wyjątków są stałe; `toString` kluczy, sesji, magazynu i treści nie ujawnia
    sekretów.
  - Ruch HTTP (146 żądań w dwóch testach na żywo) nie zawiera treści jawnej, haseł ani części
    klucza prywatnego.

## Ryzyka, o których powinien wiedzieć użytkownik aplikacji

1. **Serwer widzi metadane.** Kto, kiedy i do kogo pisze; nazwy, tematy i awatary pokoi;
   członków; wątki (`tmid`) i odpowiedzi; reakcje; przypięcia i gwiazdki; potwierdzenia
   odczytu; rozmiar wiadomości i pliku; skrót nazwy pliku (łatwy do odgadnięcia dla typowych
   nazw, np. `IMG_1234.jpg`); **wzmianki @ i #** (jawne w `e2eMentions`, jeśli serwer ma
   włączone `E2E_Enabled_Mentions`).
2. **Złośliwy albo przejęty serwer może podsunąć swój klucz** (patrz wyżej) i czytać nowe
   wiadomości, a także podrabiać je jako wiadomości dowolnego członka. Protokół Rocket.Chat nie
   ma weryfikacji kluczy. E2EE chroni przed wyciekiem bazy, kopii zapasowych i administratorem
   bez dostępu do kodu serwera, nie przed aktywnym atakiem serwera.
3. **Hasło E2E jest jedynym sposobem odzyskania historii na nowym urządzeniu.** Wylogowanie
   usuwa klucze z urządzenia. Jeśli losowe hasło nie zostało zapisane (stan `savePassword`),
   wylogowanie albo reset kluczy oznacza **trwałą utratę historii**, o ile żadne inne
   urządzenie nie ma kluczy. UI powinno ostrzec przed wylogowaniem w stanie `savePassword`.
4. **Reset kluczy** (`resetKeys`) wylogowuje wszystkie sesje. Starsze wiadomości da się
   odczytać tylko wtedy, gdy ktoś z pokoju przekaże stare klucze (`oldRoomKeys`, najwyżej 10
   ostatnich).
5. **Wiadomości w pokoju szyfrowanym, które nie są zaszyfrowane** (sprzed włączenia, od botów,
   wstawione przez serwer), przychodzą jako `E2eNotEncrypted`. UI powinno je odróżniać (brak
   kłódki).
6. **Nazwy i typy plików** w odszyfrowanych załącznikach pochodzą od nadawcy. Przy zapisie na
   dysk trzeba je oczyścić (`/`, `..`, znaki sterujące) i nie ufać typowi przy otwieraniu.
7. **Pliki bez skrótu SHA-256** (starsi klienci; `E2eFileSecret.sha256 == null`) nie są
   sprawdzane, a AES-CTR nie ma uwierzytelnienia: serwer może zmienić bajty. Pliki od tego
   klienta i od klienta web 9.1.2 skrót mają.
8. Pliki z `decryptFileStream` są sprawdzane dopiero **na końcu strumienia**. Do pokazania
   trzeba poczekać na koniec albo użyć `decryptFileBytes` (cały plik w pamięci).
9. Hasło E2E może mieć tylko znaki Latin-1 (bez „ą”, „ł”), żeby działało w kliencie web.

## Wyniki testów

- `tool/check.sh --live` (zwykłe testy na żywo na :3000, `RC_E2E_*` na serwerze E2EE): **wszystkie
  kroki OK** (format, analyze, testy 7 pakietów; `rc_e2ee` 50,8 s z testami na żywo).
- `rc_e2ee` bez testów na żywo: **89 testów OK** na VM (było 74; doszło 15, w tym test
  odporności na 20 000 przypadków). W Chrome (`dart test -p chrome`, dart2js): **88 OK**
  (benchmark jest tylko dla VM).
- Na żywo (`live-e2e`):
  - `live_e2e_test.dart`: dotychczasowy przepływ (86 żądań bez sekretów) oraz **nowy test
    przeglądu** (60 żądań bez sekretów). Nowy test sprawdza: tekst od `/` i jego edycję
    zaszyfrowane i odczytane; rotację po wyrzuceniu członka, gdy pokój przychodzi przed
    subskrypcją (bez blokady, potem nowy klucz, wyrzucony nie czyta);
    wyłączenie szyfrowania przez innego członka (blokada do `allowPlaintext`); wylogowanie w
    trakcie startu; klucz publiczny podmieniony na serwerze (nowe urządzenie odmawia).
    **Kontrola:** po tymczasowym wyłączeniu poprawki #1 test na żywo nie przechodzi (klient
    jest w stanie `ready` ze starym kluczem).
  - `live_e2e_web_test.dart` (oryginalny klient web 9.1.2 w headless Chrome): **OK**, także po
    zmianie #3, w tym wejście hasłem do kluczy utworzonych w przeglądarce.
- Sprawdzenie, że testy wykrywają błędy: każdy nowy test uruchomiłem przed poprawką i nie
  przechodził (komunikaty w historii commitów: „Expected … Actual …”, przekroczony czas przy
  pętli w #7).

Uruchomienie testów na żywo jak w `f6-e2ee.md` (wartości z pliku serwera, nie wypisywać).

## Decyzje podjęte samodzielnie

1. Tekst od `/` w pokoju szyfrowanym jest szyfrowany (różnica wobec oryginału).
2. Pokój, który w tej sesji stracił szyfrowanie, blokuje wysyłkę do potwierdzenia. Ochrona
   działa tylko w bieżącej sesji: po restarcie aplikacji pokój nieszyfrowany jest po prostu
   nieszyfrowany, bo klient nie przechowuje historii stanu pokoi.
3. Niepasujący klucz publiczny to błąd (`E2eFormatException`, stan `error`), a nie ciche
   użycie klucza wyliczonego z prywatnego. Niespójność na serwerze ma być widoczna.
4. Sugestia innego klucza pod znanym id jest odrzucana (`rejectSuggestedGroupKey` wraca mnie do
   kolejki; licznik odrzuceń nadal chroni przed pętlą).
5. Cytaty: najwyżej 10 różnych wiadomości na poziom; ten sam link powtórzony daje jeden cytat.
6. Limit iteracji PBKDF2: 1 mln.

## Czego nie zrobiono

- Nie sprawdzałem współpracy z oryginalnym klientem **mobile** ani budowania na Android, iOS,
  macOS i Windows (jak w `f6-e2ee`).
- Zdarzenia DDP (`e2ekeyRequest`, `rooms-changed`) nadal testowane tylko na atrapie, bo
  `rc_realtime` jest poza zakresem.
- Podpisy i odciski kluczy oraz nowy klucz pliku przy każdej próbie wysyłki: wymagałyby zmiany
  protokołu albo kontraktu (patrz „Odrzucone”).
- `rc_rest` i `rc_core` bez zmian: przegląd bloku E2EE nie wykazał błędów (kształt żądań
  zgodny z serwerem 9.1.2, `chat.update` z `content` dozwolone przez `allowedEditedFields`).
