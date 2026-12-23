# f8-przeglad: niezależny przegląd szyfrowania w synchronizacji, bazie i koncie

Przegląd kodu z `f8-e2ee-synchronizacja` (scalenie `744ef79`, zmiany `^1...^2`) na kodzie,
źródłach Rocket.Chat 9.1.2 (pakiet serwera i klienta web z obrazu `rocket.chat:9.1.2`, tylko
odczyt) i żywym serwerze z E2EE. Znalazłem 9 prawdziwych błędów: 3 wycieki jawnej treści
albo mylące blokady, 2 utraty hasła E2E, 2 błędy bazy, 1 błąd synchronizacji (ziarno 2908)
i 1 problem wydajności. Każdy ma test, który bez poprawki nie przechodzi, i osobny commit.

## Wyniki

| Sprawdzenie | Wynik |
|---|---|
| `tool/check.sh` (format, analyze, testy 7 pakietów) | OK |
| `live-e2e` rc_data (5 scenariuszy) | OK |
| `live-e2e` rc_e2ee (w tym interop z klientem web w Chrome) | OK |
| `live-e2e` flutchat `test/e2ee/live_e2e_test.dart` (2 scenariusze, nowy: odrzucony token) | OK |
| `tool/check.sh --live` (z `RC_E2E_*` i `RC_E2E_NODE` na node 24) | OK, wszystkie kroki. Wcześniejsze dwa przebiegi padły tylko na `error-login-blocked-for-user` serwera testowego (blokada wspólnych kont z prób spoza zadania). Po zdjęciu blokady przeszły też testy `live` osobno: rc_data 14, rc_realtime 3, rc_rest 55, flutchat 10 (`live`) i 2 (`live-e2e`) |
| testy losowe `rc_data`, `RC_SEEDS=2908-2908` | OK (było: błąd) |
| testy losowe `rc_data`, rozłączne zakresy równolegle: 1–1250, 1251–2500, 2501–3000, 3001–3500, 3501–4000, 4001–5250, 5251–6500 | 6500 OK, po ok. 24 s na 500 ziaren |

Uwaga do uruchamiania: pliki `.env` obu serwerów mają te same nazwy zmiennych
(`RC_ADMIN_*`, `RC_TEST_PASSWORD`). Plik serwera E2EE trzeba wczytać pierwszy i przepisać jego
wartości do `RC_E2E_*`, a dopiero potem wczytać plik serwera testowego. W odwrotnej kolejności
testy `live` dostają 401 przy logowaniu, a to wygląda jak błąd kodu.

## Znalezione i poprawione

### 1. Ziarno 2908: odpowiedź w zamkniętym wątku zostaje w bazie na zawsze (`05e7721`)
Prawdziwy błąd synchronizacji, nie błąd testu, i nie ma związku z E2EE. Przebieg: wątek
otwarty, moja odpowiedź, wątek zamknięty. Rodzica usunięto zbiorczo (`removeMany`, bez śladu
`rm`), a odpowiedź usunięto w przerwie połączenia, więc zdarzenie przepadło. Oś pokoju była
pusta, więc pokój nie ma znaczników zmian i każde uzupełnienie pobiera najnowszą stronę
(`_loadLatest`). `forgetWindowlessReplies` zostawiało odpowiedzi wątków z oknem (`threadLow`),
także zamkniętych, a takiego wątku nikt już nie otworzy, bo rodzica nie ma. Poprawka: po
pobraniu najnowszej strony okna wątków, które nie są otwarte, są zapominane razem
z odpowiedziami. Ponowne otwarcie pobiera wątek od nowa (jedna strona). Test:
`threads_test.dart` „pokój pobrany od nowa zapomina okna zamkniętych wątków…”.

### 2. Odrzucony token kasował niezapisane hasło E2E (`ba49baa`)
Każde 401 (z dowolnego punktu REST albo DDP `unauthorized`, także od pośrednika, przy
restarcie serwera albo przerwie technicznej) wywoływało `client.stop()`, które usuwa klucze
razem z losowym hasłem. W stanie `savePassword` serwer ma klucz prywatny zaszyfrowany tylko
tym hasłem. Po ponownym logowaniu klient prosił o hasło, którego użytkownik nie zna, więc
jedynym wyjściem był reset kluczy i utrata szyfrowanej historii. Groźne było też 401 w trakcie
startu (np. `e2e.fetchMyKeys` po restarcie z wygasłym tokenem): stan to wtedy `notStarted`,
a w magazynie leży hasło z poprzedniej sesji. Klient web przy wylogowaniu usuwa
`public_key`/`private_key`, ale zostawia `e2e.randomPassword` (sprawdzone w `stopClient`
w paczce klienta 9.1.2). Poprawka: po odrzuceniu tokenu klient zatrzymuje się bez usuwania
kluczy, a potem klucze są usuwane tylko wtedy, gdy nie trzymają niezapisanego hasła.
Testy: `open_account_e2ee_test.dart` i scenariusz na żywo, w którym sesja kończy się na
serwerze (`logout`), po 401 hasło zostaje, a po ponownym logowaniu klient pokazuje to samo
hasło do zapisania. Bez poprawki ten scenariusz pada.

### 3. Zamknięcie klienta w trakcie startu kasowało losowe hasło (`134c5e1`, rc_e2ee)
`_start` po przerwaniu (`_Stopped`) zawsze usuwał dokończony zapis kluczy, także po `dispose`
(zamknięcie konta, zmiana konta) i po `stop(forgetLocalKeys: false)`. Jeśli serwer zdążył
zapisać klucz prywatny zaszyfrowany losowym hasłem, ginęła jedyna kopia hasła. To samo
dotyczyło `enterPassword`, `confirmPasswordSaved` i `changePassword`. Poprawka: zapis jest
usuwany tylko wtedy, gdy od początku operacji wystąpiło zatrzymanie, które usuwa klucze
(`stop()` z usuwaniem, `resetKeys`). Wylogowanie w trakcie startu dalej nie zostawia kluczy
(istniejące testy). Testy: `keys_test.dart`, oba warianty.

### 4. Plik do pokoju szyfrowanego szedł jawnie przed startem E2EE i po zatrzymaniu (`4240d6b`)
`E2eUploadEncryption.prepare` pytał `E2eClient.prepareText` bezpośrednio, z pominięciem
zabezpieczeń, które chronią tekst (zamiar szyfrowania w kolejce i blokada w
`E2eClientCipher`). Przed poznaniem ustawień serwera klient ma `E2eSettings` z wyłączonym E2EE,
a po `stop()` stan `disabled`. W obu przypadkach odpowiedź brzmiała „wyślij jawnie”, więc
plik (bajty, nazwa, typ, tekst i opis) szedł do pokoju szyfrowanego przez `rooms.media`.
Reguła serwera `E2E_Allow_Unencrypted_Messages` dotyczy tylko `chat.sendMessage` i nie
chroni bajtów przesłanych przez `rooms.media`. Poprawka: pokój zapisany jako szyfrowany
dostaje w tych stanach `RcE2eBlockedException(notReady)` (wysyłka jako `failed`, a „Ponów” po
starcie wysyła plik zaszyfrowany). Serwer z wyłączonym E2EE bez zmian, jak w kliencie web.
Test: `test/e2ee/e2e_upload_encryption_test.dart` (prawdziwy `E2eClient`).

### 5. Tekst po zatrzymaniu klienta: mylna blokada albo jawna wysyłka (`c190bfa`)
`E2eClientCipher.prepareText` blokował pokój szyfrowany tylko w stanie `notStarted`. Po
`stop()` (odrzucony token) wiadomość z zamiarem szyfrowania dostawała `failed +
encryptionDisabled`, czyli ekran zaproponowałby „Wyślij bez szyfrowania”. Wiadomość bez
zamiaru (napisana, zanim pokój zaczął szyfrować) poszłaby jawnie. Poprawka: także po
zatrzymaniu przy serwerze z E2EE jest `notReady`. Test: `rc_data/test/e2e_client_cipher_test.dart`.

### 6. E2EE startowało z pustymi ustawieniami (`7bee2ba`)
Przy pierwszym logowaniu i po błędzie pobrania ustawień `startE2e` wołało `client.start` z
pustymi ustawieniami, co daje stan `disabled`. Wiadomość napisana wtedy w pokoju szyfrowanym
dostawała trwałą blokadę `encryptionDisabled` z propozycją wysyłki jawnej, a przy
`E2E_Allow_Unencrypted_Messages` serwer by ją przyjął. `E2E_Enable` jest zawsze w
ustawieniach publicznych (sprawdzone na obu serwerach, `settings.public`), więc bez tego klucza
klient zostaje w `notStarted` i wiadomość czeka (`notReady`). Test w
`open_account_e2ee_test.dart`. Poprawiłem też atrapę w teście „serwer bez E2EE”: prawdziwy
serwer podaje `E2E_Enable: false`, a nie brak klucza.

### 7. Dyskusja z jawną pierwszą wiadomością w pokoju szyfrowanym (`243f7c0`)
`rooms.createDiscussion` wysyła `reply` jawnie. Klient web w pokoju szyfrowanym wyłącza to
pole. Serwer 9.1.2 odrzuca je kodem `error-invalid-arguments`, ale dopiero po otrzymaniu
treści (sprawdzone w `createDiscussion` serwera), a starszy albo zmieniony serwer może ją
zapisać. Poprawka: w pokoju zapisanym jako szyfrowany `createDiscussion` z `reply` rzuca ten
sam błąd przed żądaniem. Test w `e2ee_sync_test.dart`.

### 8. Powrót do starszej wersji blokował otwarcie bazy (`3719079`, `354b7f2`)
Drift przy otwarciu bazy 3 przez wersję 2 tylko obniża `user_version` (`onUpgrade(3, 2)` nic
nie robi), a kolumny i indeks zostają. Po ponownej aktualizacji krok 3 kończył się błędem
`duplicate column name: e2e` i bazy konta nie dało się otworzyć. Ten sam skutek miała
migracja przerwana w połowie: drift nie zamyka jej w transakcji i zapisuje wersję na końcu.
Na web to realne: stara karta albo stara wersja z pamięci podręcznej, zamknięcie karty
w trakcie. Poprawka: krok 3 dodaje tylko brakujące kolumny i indeks. Stare szyfrogramy
(zapisane przez starszą wersję z nieaktualną kolumną `e2e`) i tak oznacza jako `notReady`.
Testy w `migration_test.dart`: powrót i ponowna aktualizacja z danymi, migracja przerwana
w połowie.

### 9. Ponowne odszyfrowanie blokowało interfejs (`6bb684d`)
`E2eSync._retry` czytał wszystkie nieodszyfrowane wiersze naraz, odszyfrowywał je w jednym
kroku pętli zdarzeń i zapisywał każdy osobnym `UPDATE`. Pomiar: 20 000 wierszy bez klucza, na
komputerze, z atrapą szyfrowania (bez kosztu kryptografii):

| | przed | po |
|---|---|---|
| ponowienie bez klucza: czas / najdłuższa blokada pętli / polecenia bazy | 401 ms / 401 ms / 3 | 430 ms / 21 ms / 83 |
| drugie ponowienie | 321 ms / 321 ms / 3 | 374 ms / 7 ms / 83 |
| klucz przyszedł (20 000 zapisów) | 660 ms / 660 ms / 20 003 | 660 ms / 17 ms / 163 |

Teraz porcje po 250 wierszy (`after`/`limit` po `_id`) z oddaniem pętli między nimi i jedna
paczka zapisu (`batch`) na porcję, nadal z warunkiem na `json` i `delivery`. Na telefonie
i w przeglądarce (każde polecenie to wymiana z procesem bazy) różnica jest kilka razy
większa. Test w `plain_perf_test.dart` pilnuje liczby poleceń: 20 zamiast 2004 przy 2000
wierszach.

## Sprawdzone i odrzucone (bez błędu albo poza zakresem)

**Jawna treść na serwer:**
- Wiadomość, wątek, „wyślij też na kanał”, edycja, cytat (link w treści), ponowienie,
  kolejka po restarcie: decyzja zapada w chwili wysłania, a zamiar szyfrowania z kolejki
  blokuje wysyłkę jawną. Do tego testy autora i `live-e2e` z zapisem całego ruchu.
- Stara baza sprzed migracji: wiadomości w kolejce bez zamiaru szyfrowania idą zaszyfrowane,
  gdy pokój jest szyfrowany (klient rozstrzyga na podstawie pokoju), a przed startem czekają.
- Szkic: tylko w pamięci (`ComposerDrafts`), nie wychodzi na serwer.
- Wskaźnik pisania: bez treści.
- Przekazanie wiadomości: aplikacja go nie ma (brak `chat.forward`).
- Odpowiedź z powiadomienia: w aplikacji nie ma bezpośredniego `sendMessage` poza kolejką
  `rc_data` (sprawdzone wyszukiwaniem wywołań).
- **Komendy `/` (poza zakresem, do poprawy przez autora komend):** `CommandsCubit.submit`
  wysyła tekst komendy jawnie do `commands.run` także w pokoju szyfrowanym. Klient web na to nie
  pozwala: `isSlashCommandAllowed = !E2E_Enable || !room.encrypted ||
  E2E_Allow_Unencrypted_Messages` (`ComposerContainer` 9.1.2), a gdy komenda jest
  niedozwolona, tekst idzie jako zwykła, zaszyfrowana wiadomość. Plik
  `lib/src/commands/commands_cubit.dart` jest poza moim zakresem, więc go nie zmieniałem.
- Serwer kłamie `encrypted: false`: `E2eClient` zapamiętuje porzucone szyfrowanie i blokuje
  wysyłkę do czasu zgody (`encryptionDisabled`). Usunięty `e2eKeyId` nie resetuje klucza
  sesji. Odpowiedź z innym `rid` przenosi wiadomość w bazie, ale niczego nie wysyła jawnie.

**Utrata danych:**
- Reset kluczy na innym urządzeniu: serwer wylogowuje wszystkie sesje, a po ponownym
  logowaniu `start` wykrywa inny klucz publiczny i usuwa nieaktualne klucze lokalne (także te
  zostawione przez poprawkę 2).
- Wylogowanie (`wipe`) w stanie `savePassword` usuwa losowe hasło. To świadome wylogowanie,
  zostawiłem je bez zmian (zmiany dla ekranów niżej).
- Brak Secret Service, błąd zapisu, dwa uruchomienia naraz: opisane w ryzykach. Bez zmian
  w kodzie, bo potrzebna jest decyzja w ekranach.

**Ponowne odszyfrowanie:** wyścig z edycją, usunięciem, reakcją i nowszą wersją z serwera
rozstrzyga warunkowy zapis (`json` + `delivery`). Nowsza wersja wygrywa, oś nie skacze (testy
autora). Pętli przy ciągle zmieniającej się subskrypcji nie ma: odszyfrowanie nie emituje
zdarzeń, sugerowany klucz jest obsługiwany raz na wartość, a stare klucze dają zdarzenie
tylko wtedy, gdy zmieni się ich liczba.

**Zwykłe pokoje:** `plain_perf_test` dalej daje 109 i 8000 poleceń. Serwer bez `E2E_Enable`
nie dostaje żadnych zapytań `e2e.*` (test). Po poprawce 6 dotyczy to także czasu przed
pobraniem ustawień.

**Pliki:** treść wraca dopiero po sprawdzeniu SHA-256 (`decryptFileBytes`, a w
`decryptFileStream` błąd na końcu strumienia). Plik `.part` jest usuwany po błędzie. Pamięć
podręczna trzyma szyfrogram. Nazwa z metadanych przechodzi przez `safeFileName` (`..`, `/`,
`\`, nazwy zarezerwowane w Windows; sprawdzone w kodzie), o ile ekran jej użyje. Ponowienie po
stanie niepewnym używa tego samego szyfrogramu i szuka wiadomości po `fileId` przed drugim
potwierdzeniem.

**Powiadomienia i podgląd:** treść odszyfrowana tylko bez `hideContent`. `toString` stanu
E2EE, kluczy i plików nie ujawnia sekretów. `lib/src/notifications` jest poza zakresem
i przejrzałem go tylko do odczytu.

**Atrapy:** `FakeCipher` nie modelował stanów `notStarted`/`disabled` klienta, dlatego błędy
4–6 przeszły testy autora. Dopisałem testy na prawdziwym `E2eClient` z atrapą API
(`e2e_client_cipher_test.dart`, `e2e_upload_encryption_test.dart`). `FakeServer` przyjmuje
dyskusję z `reply` w pokoju szyfrowanym, choć prawdziwy serwer ją odrzuca: test sprawdza, że
żądanie w ogóle nie wychodzi.

**Migracja na web (OPFS, IndexedDB):** nie uruchomiłem, bo `WasmDatabase` potrzebuje
serwowanego `sqlite3.wasm` i workera. Kod migracji to czyste SQL na tym samym silniku SQLite
(`pragma_table_info` działa od SQLite 3.16), a poprawka 8 obejmuje przerwanie migracji przy
zamknięciu karty.

## Zmiany dla autora ekranów

- Blokady wysyłki: przed startem E2EE i po odrzuceniu tokenu pokój szyfrowany daje teraz
  `waiting` + `sendBlock: notReady` zamiast `failed` + `encryptionDisabled`. „Wyślij bez
  szyfrowania” pokazuj tylko przy `encryptionDisabled`.
- Plik do pokoju szyfrowanego przed startem E2EE: `UploadPhase.failed` z
  `RcE2eBlockedException(notReady)`. Pokaż „Szyfrowanie nie jest gotowe” i „Ponów”.
- `operations.createDiscussion` z `reply` w pokoju szyfrowanym rzuca `RcApiException`
  z kodem `error-invalid-arguments`. W pokoju szyfrowanym wyłącz pole pierwszej wiadomości jak
  klient web (napis `Discussion_first_message_disabled_due_to_e2e`).
- Komendy `/` w pokoju szyfrowanym (autor komend): wysyłaj jako zwykłą wiadomość, chyba że
  `E2E_Enable` jest wyłączone albo `E2E_Allow_Unencrypted_Messages` włączone.
- Przed wylogowaniem w stanie `savePassword` ostrzeż, że niezapisane hasło E2E przepadnie, i
  pokaż je jeszcze raz. Dobrze też ostrzec o niewysłanych wiadomościach w kolejce, bo `wipe`
  je usuwa.
- `E2eState.notStarted` trwa teraz do pobrania ustawień serwera. Nie pokazuj go jako błędu.
- Pobranie pliku szyfrowanego: ścieżkę buduj z `safeFileName(nazwa)`. Przez czas pobierania
  `<ścieżka>.part` zawiera niesprawdzoną jawną treść.

## Ryzyka dla użytkownika aplikacji

- **Jawna historia w bazie (F-09, bez zmian):** odszyfrowane wiadomości, podgląd listy pokoi
  i nazwy plików leżą w bazie konta jawnie. Odrzucony token zostawia bazę.
- **Niezapisane hasło po odrzuconym tokenie zostaje w magazynie** razem z kluczem prywatnym
  do ponownego logowania. To mniejsze zło niż utrata klucza, ale na wspólnym urządzeniu klucz
  zostaje do następnego logowania albo wylogowania.
- **Brak Secret Service albo błąd zapisu:** klucze są tylko w pamięci. Zamknięcie aplikacji
  w stanie `savePassword` przed zapisaniem hasła oznacza jego utratę. `SecureE2eKeyStore`
  ma `isPersistent`, ale `E2eeCubit` go nie wystawia, więc ekran nie może ostrzec. Chwilowy
  błąd odczytu przełącza magazyn na pamięć do końca działania i klient prosi o hasło (wpis w
  magazynie zostaje i wróci po restarcie).
- **Dwa uruchomienia naraz** (desktop, ten sam magazyn i baza): przy pierwszym tworzeniu
  kluczy instancja, która przegra wyścig na serwerze, usuwa wspólny wpis, także losowe hasło
  zwycięzcy. Zwycięzca dalej pokazuje hasło w pamięci, więc trzeba je zapisać przed
  zamknięciem.
- **Plik bez `hashes`** (starszy klient nadawcy): AES-CTR bez skrótu nie wykrywa podmiany
  szyfrogramu. Zachowanie jak w kliencie web.
- **Plik `.part`** po awarii w trakcie pobierania zostaje z częściową, niesprawdzoną jawną
  treścią.
- **Klucz pokoju utracony między przesłaniem a sprawdzeniem niepewnego potwierdzenia:**
  wiadomość z serwera jest wtedy nieodszyfrowana (bez `files`), wyszukiwanie po `fileId` jej
  nie znajdzie i potwierdzenie pójdzie drugi raz (duplikat). Przypadek rzadki, nie poprawiałem.

## Czego nie zrobiono

- Komendy `/` w pokoju szyfrowanym: poza zakresem plików (opis wyżej).
- Wystawienie `isPersistent` magazynu kluczy w `E2eeCubit` i ostrzeżenie przed wylogowaniem:
  wymaga decyzji o ekranach.
- Migracja w przeglądarce: nie uruchomiona (powód wyżej).
