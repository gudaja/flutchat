# Raport f2-synchronizacja: sygnał obserwacji pokoju i test całości na żywym serwerze

Gałąź `pc2/f2-synchronizacja`. Zmiany w `packages/rc_core/lib/src/contracts/realtime.dart` (nowe zdarzenie i jego opis),
`packages/rc_realtime/**`, `packages/rc_data/**` i w tym raporcie. `rc_rest` bez zmian: test na żywo nie wykazał w nim błędu.
Do `dev_dependencies` pakietu `rc_data` doszły `rc_rest` i `rc_realtime` z repo. Nic z zewnątrz.

## Co zrobione

### 1. Sygnał „pokój obserwowany”

**Kontrakt (`rc_core`)**
- Nowe zdarzenie `RoomWatchStarted(rid)`. Przychodzi, gdy wszystkie subskrypcje obserwowanego pokoju zaczęły działać
  w stanie `connected`: po `watchRoom` w trakcie połączenia albo po udanym ponowieniu po limicie.
- Nie przychodzi dla subskrypcji, które działały już przy wejściu w `connected`, dla pokoju porzuconego przez
  `unwatchRoom` ani ze starego gniazda.
- Opis dodany przy zdarzeniu, przy `watchRoom` i przy `RealtimeStatus.connected`.

**Subskrypcje użytkownika (najprostszy sygnał).** Lista pokoi zależy od `subscriptions-changed` i `rooms-changed`. Gdy
taka subskrypcja zacznie działać po ponowieniu po limicie, `DdpRealtime` przechodzi synchronicznie `connecting` →
`connected`. Kontrakt już mówi, że każde wejście w `connected` oznacza uzupełnienie przez REST, więc `rc_data` nie
potrzebuje żadnej zmiany: odświeża listę i otwarte pokoje. Zachowanie opisuje dokumentacja `RealtimeStatus.connected`.

**`DdpRealtime` (`rc_realtime`)**
- `_Sub` zna swój pokój (`rid`, null dla subskrypcji użytkownika).
- Zbiór `_startedRooms` zawiera pokoje, których subskrypcje działają na bieżącym gnieździe:
  - przy wejściu w `connected` dostaje bez zdarzenia wszystkie pokoje gotowe w tej chwili;
  - czyszczą go zerwanie gniazda i `unwatchRoom`.
- `ready` w stanie `connected`:
  - dla subskrypcji pokoju sprawdza, czy wszystkie subskrypcje pokoju są gotowe. Jeśli tak, a wcześniej nie były,
    emituje `RoomWatchStarted`;
  - dla subskrypcji użytkownika daje ponowne wejście w `connected`, opisane wyżej.
- Liczy się tylko faktyczne przejście w gotowość. Zdublowana ramka `ready` dla działającej subskrypcji niczego nie
  emituje. Tę obronę dodałem po teście, który ją wykrył.

**`rc_data`**
- `SyncConfig.roomWatchWait`, domyślnie 1 s.
- `openRoom` w stanie `connected` rejestruje oczekiwanie przed `watchRoom`. Potem czeka na `RoomWatchStarted` najwyżej
  `roomWatchWait`, a dopiero wtedy uzupełnia pokój. Zwykłe otwarcie to więc jedno uzupełnienie: jedno `history`, bez
  `updatedMessages`.
- `RoomWatchStarted` bez czekającego `openRoom` (spóźnione, np. po limicie) wymusza ponowne uzupełnienie otwartego pokoju
  (`_syncRoom(force: true)`). Działa to także wtedy, gdy pokój był już oznaczony jako uzupełniony w tej epoce.
- Zmiana epoki (zerwanie, `stop`) i `closeRoom` od razu zwalniają czekające `openRoom`.
- Dane lokalne są widoczne od razu: `watchTimeline` nie zależy od `openRoom` (test).

### 2. Strony zmian według doprecyzowanego kontraktu

- `_pages` bierze `next` z `RcRestApi` bez własnego −1 i bez podwajania `count`. `next == kursor` (brak postępu)
  traktuje jak zbyt dużą lukę: pokój jest pobierany od nowa.
- `FakeServer` zachowuje się jak `DioRestApi`:
  - `next` to czas ostatniego elementu minus 1 ms, null na ostatniej stronie;
  - `count` jest przycięty do 1…100 (także w `history`);
  - `removeMany(sameTime: true)` daje jeden `_deletedAt` dla całej partii, jak `rooms.cleanHistory`.
- Test losowy (200 ziaren, 400 kroków) dostał trzy zmiany:
  - usunięcia zbiorcze z jednym `_deletedAt` dla 6 wiadomości przy stronie 4;
  - opóźniony start obserwacji pokoju b (`FakeRealtime.delayWatch` i krok `startWatches`);
  - końcową fazę bez wymuszonego ponownego połączenia, gdy połączenie trwa. Wcześniej ono przykrywało brak
    uzupełnienia po spóźnionym starcie.
- `FakeRealtime` modeluje start obserwacji:
  - zdarzenia pokoju docierają dopiero po starcie;
  - pokoje obserwowane przy `connected` ruszają razem z nim;
  - `watchRoom` w trakcie połączenia daje `RoomWatchStarted` w kolejnym mikrozadaniu, a przy `delayWatch` dopiero
    po `startWatches()`.

**Błędy znalezione przez rozszerzony test losowy i poprawione.** Wszystkie trzy wcześniej przykrywało wymuszone
ponowne połączenie na końcu testu.
1. **Usunięcie zbiorcze bez listy id (ziarno 175).** Otwarty pokój był czyszczony i pobierany od nowa, bez znaczników
   usunięcia. Duplikat starego `MessageChanged` przywracał usuniętą wiadomość.
   - Poprawka: w otwartym pokoju zwykłe uzupełnienie. Usunięte są w koszu serwera, więc `deletedMessages` daje ich id
     i znaczniki usunięcia.
   - Nieotwarty pokój jest czyszczony jak dotąd.
2. **Powtarzane pobieranie pokoju od nowa (ziarno 139).** Grupa z jednym `_deletedAt` większa niż strona zostawała
   w zakładce 2 s, więc każde kolejne uzupełnienie znów trafiało na brak postępu.
   - Na żywo po `rooms.cleanHistory` ponad 100 wiadomości pokój byłby pobierany od nowa przy każdym otwarciu i każdym
     połączeniu, aż pojawi się zmiana starsza o ponad 2 s.
   - Poprawka: po takim pobraniu `_pages` zapamiętuje w pamięci próg na pokój. Przy braku postępu to kursor + 1 ms,
     przy limicie stron ostatni kursor. Kolejne strony zaczynają się od `max(znacznik − zakładka, próg)`.
   - Po restarcie aplikacji próg znika, co kosztuje najwyżej jedno dodatkowe pobranie.
3. **Wiadomość przywrócona z bufora po pobraniu pokoju od nowa (ziarno 141).** Zdarzenie edycji czekało w buforze
   uzupełnienia. Potem uzupełnienie trafiło na brak postępu i pobrało pokój od nowa (bez znaczników usunięcia), a bufor
   przywrócił usuniętą wiadomość.
   - Poprawka: płot na pokój, tylko w pamięci. Przed czyszczeniem pokoju płot ustawia się na czas grupy, a po pobraniu
     najnowszej strony podnosi do jej najnowszego `_updatedAt`.
   - `MessageChanged` o wersji nie nowszej niż płot nie dodaje wiadomości osi, której nie ma lokalnie: taka wiadomość
     została usunięta albo jest starsza niż pobrana strona. Odpowiedzi w wątkach płot pomija.

### 3. Test całości na żywym serwerze: `packages/rc_data/test/live_test.dart`

**Konfiguracja**
- Tag `live`, zmienne `RC_URL` i `RC_TEST_PASSWORD`, opcjonalnie `RC_USER` i `RC_USER2`. Bez zmiennych test jest
  pomijany.
- Alice: `DioRestApi`, `DdpRealtime` i `SyncedAccount` na `NativeDatabase.memory()`, osobne konto na każdy scenariusz.
- Bob: tylko REST (`DioRestApi` oraz `groups.create`, `groups.kick`, `groups.delete` i `rooms.cleanHistory` przez
  `HttpClient`).

**Sprzątanie i czekanie**
- Grupy prywatne `f2-sync-<etykieta>-<losowe>` zakłada bob z alice jako członkiem.
- Grupy są usuwane w `addTearDown` każdego testu i jeszcze raz w `tearDownAll`, także po błędzie. Po przebiegach,
  również celowo nieudanych, na serwerze nie zostały żadne (sprawdzone przez `rooms.get` alice i boba).
- Każde czekanie to warunek z limitem czasu (`_eventually`, sprawdzanie co 200 ms), bez stałych opóźnień.

**Narzędzia testu**
- Przerwę w połączeniu robi lokalny pośrednik TCP przed gniazdem DDP (`_Proxy`). `cut()` zrywa połączenia i odrzuca
  nowe, `restore()` plus `reconnectNow()` wznawia. REST działa w przerwie. Pośrednik był potrzebny, bo `rc_data` nie
  może importować `web_socket_channel` (fabryka kanału wymaga tego typu).
- Pośrednik umie też opóźnić dane do serwera (`latency`).
- `_CountingRest` liczy wywołania REST alice.

**Kryterium.** Po każdym scenariuszu oś w bazie alice, po `loadOlder` do początku, jest równa pełnej historii
`rooms.history`. Porównanie po id: typ, treść, `_updatedAt`, `editedAt`, `tcount` i reakcje. Nie może zostać nic
niewysłanego.

| Scenariusz | Co sprawdza |
|---|---|
| na żywo | wysyłka alice, wiadomość boba, edycje obu, usunięcie przez boba i przez alice, reakcje obu; wszystko zdarzeniami, bez ani jednego wywołania uzupełniającego i bez ponownego połączenia |
| natychmiast po `openRoom` (12 pokoi) | bob wysyła w trakcie `openRoom` (pokoje parzyste) albo zaraz po nim (nieparzyste). DDP ma 300 ms opóźnienia jak w sieci komórkowej, bo na localhost okno jest zbyt krótkie, by błąd się ujawnił. Dokładnie jedno `history` na pokój. `updatedMessages` tylko tyle razy, ile `RoomWatchStarted` przyszło po czasie oczekiwania (limit serwera przy współdzielonym koncie) |
| przerwa | 130 wiadomości boba (więcej niż strona 100), edycje starej i nowej, dwa usunięcia, reakcja, wysyłka alice przez REST w trakcie przerwy |
| wyrzucenie w przerwie | `groups.kick`: pokój znika z `watchRooms` i `watchRoom`, drugi pokój zostaje |
| rodzic wątku w przerwie | po usunięciu przez boba rodzic z dwiema odpowiedziami jest lokalnie `t: "rm"` z pustą treścią, oś równa REST |
| `rooms.cleanHistory` | **bob jako właściciel grupy dostaje 403.** Test oznacza się jako pominięty z tym powodem (decyzja 5) |
| liczniki | wiadomość boba i wzmianka `@alice`: `alert`, `unread`, `userMentions`, `groupMentions` równe `subscriptions.get`. Po `markRead` od razu zera lokalnie, potem zgodność z serwerem |
| ponad limit (osobny test, limit 4 min) | 16 pokoi otwartych naraz (48 subskrypcji `stream-notify-room`), potem bob usuwa wiadomość w każdym. Test wymaga, żeby część usunięć faktycznie nie dotarła. Potem wszystkie pokoje mają się uzupełnić bez ponownego połączenia (`connected` raz), a każdy z nich dostaje `RoomWatchStarted` |

W przebiegach limit objął 10 z 16 pokoi (okno limitu na użytkownika było częściowo zużyte przez poprzedni scenariusz),
a uzupełnienie przyszło po 14–17 s.

## Wyniki testów

- `rc_realtime`: **74 testy zaliczone, 1 pominięty** (live). Wcześniej było 68.
  - Nowe testy `RoomWatchStarted`: po ostatnim `ready` i tylko raz; bez zdarzenia przed `connected` i po ponownym
    połączeniu; limit przy zakładaniu (także drugi limit z rzędu); limit po `watchRoom` w `connected`; porzucony pokój
    i zerwane gniazdo.
  - Nowy test subskrypcji użytkownika po limicie: `connecting` i znów `connected`.
- `rc_data`: **257 testów zaliczonych, 8 pominiętych** (live). `sync_test` 32 (wcześniej 21), `messages_test` 15,
  `account_test` 10, `random_sync_test` 200.
  - Nowe grupy w `sync_test`: „strony zmian” (brak postępu, limit 100, płot, próg), „start obserwacji pokoju”
    (czekanie, dane lokalne od razu, spóźniony start, start w trakcie uzupełnienia, ignorowanie zdarzenia, ponowne
    wejście w `connected`) i „usunięcie bez listy id”.
- `live_test.dart` w `rc_data`: **7 zaliczonych, 1 pominięty** (`rooms.cleanHistory`, 403), około 36 s.
- `tool/check.sh`: **OK**. `tool/check.sh --live` (z `RC_URL` i `RC_TEST_PASSWORD`): **OK**, w tym live `rc_rest`,
  `rc_realtime` i `rc_data`.

**Każdy nowy test pada bez poprawki, której dotyczy.** Sprawdziłem to mutacjami: plik psuty skryptem i przywracany
z kopii.

| Mutacja | Co padło |
|---|---|
| `openRoom` bez czekania | jednostkowy „czeka na RoomWatchStarted”; live „natychmiast”: `updatedMessages` 12 zamiast 0 |
| bez ponownego uzupełnienia po spóźnionym starcie | 2 testy jednostkowe; test losowy: 4 ziarna; live „ponad limit”: usunięta wiadomość została po 90 s |
| bez czekania i bez ponownego uzupełnienia | live „natychmiast”: zgubiona wiadomość „natychmiast 0” |
| bez flagi `force` | jednostkowy „start w trakcie uzupełnienia” |
| zdarzenie zamkniętego pokoju albo bez połączenia nie jest ignorowane | jednostkowy test tego przypadku |
| brak postępu traktowany jak koniec stron | jednostkowy „usunięcia o jednym _deletedAt” |
| bez płotu | jednostkowy test bufora; test losowy: 1 ziarno |
| bez progu | jednostkowy „kolejne uzupełnienie omija grupę” |
| usunięcie bez id znów czyści otwarty pokój | test losowy: 1 ziarno |
| `DdpRealtime` bez zdarzenia i bez ponownego wejścia | 4 testy `rc_realtime`; przed implementacją padały wszystkie pozytywne nowe testy |
| zignorowane `removedIds` subskrypcji | live „wyrzucenie” |
| tylko pierwsza strona zmian | live „przerwa”: brak „w przerwie 129” |

Testy, które z natury nie mają mutacji „bez poprawki”:
- „dane lokalne widać od razu”: strażnik zachowania;
- „ponowne wejście w connected uzupełnia listę”: dokumentuje wybrany sygnał, `rc_data` obsługiwał to już wcześniej;
- „rozmiar strony przycięty do 100”: wierność atrapy.

## Decyzje

1. **Sygnał dla subskrypcji użytkownika to chwilowe `connecting` → `connected`**, a nie nowe zdarzenie. Kontrakt już
   wiąże wejście w `connected` z uzupełnieniem, więc `rc_data` nie zmienia się wcale. Koszt to pełne uzupełnienie listy
   i otwartych pokoi, ale ten przypadek jest rzadki: limit na użytkownika przy wielu połączeniach. Interfejs może
   pokazać mignięcie stanu, bo oba stany przychodzą tuż po sobie.
2. **`roomWatchWait` = 1 s.** Przy dłuższym czasie `openRoom` dłużej czeka na świeże dane, choć dane lokalne są widoczne
   od razu. Przy krótszym wolna sieć częściej da drugie, tanie uzupełnienie.
3. **Usunięcie zbiorcze bez listy id w otwartym pokoju to zwykłe uzupełnienie**, nie pobranie od nowa. Kosz serwera
   widzi `rooms.cleanHistory` (research 02, weryfikacja §7.2), więc znaczniki usunięcia powstają.
4. **Próg i płot tylko w pamięci**, bez migracji schematu. Po restarcie pierwsze uzupełnienie takiego pokoju może raz
   jeszcze pobrać go od nowa.
5. **`rooms.cleanHistory` na żywo nie sprawdzone.** Uprawnienie `clean-channel-history` ma domyślnie tylko admin, a bob
   jako właściciel grupy dostaje 403. Nie używałem konta admina: zlecenie każe zostać przy zmiennych testów live, a
   ścieżkę „grupa jednego `_deletedAt` większa niż strona” pokrywają testy jednostkowe i losowy na atrapie wiernej
   `DioRestApi`.
6. **Opóźnienie 300 ms na DDP** w scenariuszu „natychmiast po `openRoom`”. Bez niego na localhost wyścig się nie
   ujawnia: mutacja „bez czekania i bez ponownego uzupełnienia” przechodziła. Z nim padła w przebiegu kontrolnym.
7. **Test na żywo nie wymaga dokładnie jednego uzupełnienia, gdy zadziała limit serwera.** Konto alice jest współdzielone
   (inni agenci, poprzednie scenariusze), więc spóźnione `RoomWatchStarted` jest liczone i dopuszcza dokładnie tyle
   dodatkowych `updatedMessages`.
8. Pozostałe istniejące testy zmieniłem tylko tam, gdzie zmienił się kontrakt:
   - „kolejna strona 1 ms wcześniej” ma teraz stronę 3 zamiast 2, bo przy 2 trzy wiadomości o jednym czasie to według
     kontraktu brak postępu. Ten przypadek ma osobny test;
   - „usunięcie bez listy id” używa kosza serwera (`removeMany`) zamiast usuwania z pominięciem kosza, które nie
     zdarza się na serwerze. Doszedł test pokoju nieotwartego.

## Czego nie zrobiono / uwagi

- **Limit subskrypcji użytkownika na żywo:** nie wywoływałem go celowo. Wymagałby ponad 80 subskrypcji
  `stream-notify-user` alice w 40 s, co zakłóciłoby innych agentów na wspólnym koncie. Sprawdzają go testy jednostkowe
  `DdpRealtime` i `rc_data`.
- **Płot nie chroni przed zdarzeniem nowszym niż płot**, które przyszło w trakcie pobierania pokoju od nowa dla
  wiadomości usuniętej później w tej samej luce. Takie zdarzenie naprawi dopiero kolejne uzupełnienie (np. ponowne
  połączenie). Przypadek wymaga jednocześnie dużej grupy usunięć i przestawionych zdarzeń; test losowy go nie trafił.
- Pobranie pokoju od nowa (`resetRoomMessages` i `_loadLatest`) nie jest atomowe. Oś na chwilę pokazuje pustą listę.
  Zachowanie sprzed zadania; przy stronie 100 zdarza się rzadko.
- `rc_rest` bez zmian: test na żywo nie wykazał w nim błędu.
- Sekrety: hasło brane jest ze zmiennej środowiskowej i nie trafia do logów ani do repo. Błędy żądań pomocniczych
  zawierają tylko ścieżkę, status i kod błędu serwera.
