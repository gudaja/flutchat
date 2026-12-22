# Raport f1-data: baza, repozytoria i synchronizacja

Gałąź `pc2/f1-data`. Zmiany tylko w `packages/rc_data/**` i w tym raporcie. Bez nowych zależności i bez zmian w `rc_core`.
Biblioteka zależy wyłącznie od `rc_core` i `drift`, nie importuje `dart:io` ani `drift/native`. Kompiluje się do JS:
sprawdzone `dart compile js` na pliku tymczasowym spoza repo.

## Co zrobione

### Pliki

| Plik | Zawartość |
|---|---|
| `lib/rc_data.dart` | eksport `SyncedAccount`, `SyncConfig`, `RcDatabase`, `ErrorReporter` |
| `lib/src/db/tables.dart` | schemat drift: `rooms`, `subscriptions`, `messages`, `tombstones`, `room_sync_states`, `sync_marks` |
| `lib/src/db/database.dart` (+ `database.g.dart` w gicie) | `RcDatabase`, wersja schematu 1, `migrationSteps` (miejsce na migracje), `deleteEverything` |
| `drift_schemas/drift_schema_v1.json` | zrzut schematu v1 pod przyszłe testy migracji (`drift_dev schema dump`) |
| `build.yaml` | opcje drift_dev (bez managerów, katalog schematów) |
| `lib/src/local_store.dart` | zapis z regułami scalania i powiadomienia o zmianach pokoi |
| `lib/src/sync_engine.dart` | stan połączenia, bufor zdarzeń, uzupełnianie przez REST, ponowienia, otwarte pokoje, historia |
| `lib/src/repositories.dart` | `RoomRepository` i `MessageRepository` (obserwacja, wysyłka, edycja, reakcje) |
| `lib/src/synced_account.dart` | `SyncedAccount implements AccountRepository` |
| `lib/src/sync_config.dart` | parametry: zakładka 2 s, 20 stron, rozmiary stron, opóźnienie ponowienia 5 s |
| `test/support/` | atrapy: `FakeServer` (serwer w pamięci, `RcRestApi`), `FakeRealtime` (`RcRealtime`), `Harness` |
| `test/*_test.dart` | testy reguł i test losowy |

### Użycie

```dart
final account = SyncedAccount(
  session: session, rest: rest, realtime: realtime,
  settings: publicSettings, executor: executorOtwartyPrzezAplikację,
);
await account.start();          // realtime.start(), nasłuch stanu i zdarzeń
account.rooms.watchRooms();     // lista z bazy, na żywo
await account.messages.openRoom(rid);
```

Jedna baza na konto: aplikacja otwiera `QueryExecutor` (np. `drift_flutter`, także web) i przekazuje go do konstruktora.
Poza kontraktem `SyncedAccount` ma `close()` (zamknięcie bazy, np. przed usunięciem pliku po `wipe`), `database`,
`isIdle`/`whenIdle()` (testy, diagnostyka), opcjonalne `onError` (błędy z pracy w tle) i `newId` (generator id do testów).

### Schemat

- `messages`: `id` (PK), `rid`, `ts`, `updated_at` (ms), `thread_id`, `show_in_channel`, `delivery` i cały JSON. Indeksy
  `(rid, ts, id)`, `(thread_id, ts)` i `(delivery)`. Stan wysyłki jest kolumną, bo nie ma go w JSON modelu.
- `subscriptions`: klucz to id subskrypcji, `rid` unikalne, kolumny `open`, `favorite` i `updated_at`.
- `rooms`: `updated_at`, `last_message_at` i JSON.
- `tombstones`: id usuniętej wiadomości, `rid` i `deleted_at` (czas serwera, pusty dla zdarzenia bez czasu).
- `room_sync_states`: na pokój znacznik zmian, znacznik usunięć, kursor starszej strony i `has_older`.
- `sync_marks`: znaczniki listy pokoi (`subscriptions`, `rooms`).
- Czasy jako ms (INTEGER), bez `DateTimeColumn`, bo drift domyślnie zapisuje sekundy.
- Migracje: `onUpgrade` wykonuje po kolei `migrationSteps[from+1..to]`, a brak kroku przerywa otwarcie (`StateError`)
  zamiast po cichu zgubić dane. Test sprawdza oba przypadki na bazie w pliku.

### Algorytm (research/02 §7, §11; research/01 §4–§6)

- **Wejście w `connected`**: nowa epoka, pusty bufor. Zdarzenia trafiają do bufora. Potem lista pokoi
  (`subscriptions`, potem `rooms` z `updatedSince = znacznik − 2 s`), potem otwarte pokoje równolegle, na końcu bufor
  w kolejności nadejścia. Wynik ze starszej epoki niczego nie oznacza jako bieżące i nie opróżnia bufora.
- **Pokój**: bez stanu albo bez znacznika ładuje najnowszą stronę `history`. Ze stanem przechodzi `updatedMessages`,
  a potem `deletedMessages` od `znacznik − 2 s`. Znaczniki przesuwa dopiero po przejściu wszystkich stron, do
  największego `_updatedAt`/`_deletedAt` z odpowiedzi serwera.
- **Zapis po `_id`**: wiadomość ze znacznikiem usunięcia nie wraca. Zapis tylko, gdy `_updatedAt` nie jest starszy.
  Wersja z serwera zawsze zastępuje lokalną wysyłaną lub nieudaną. Identyczny wiersz nie jest zapisywany ponownie,
  więc powtórki nie odświeżają widoków.
- **Luka**: gdy po 20 stronach (zmian albo usunięć) serwer ma jeszcze kolejną, wiadomości pokoju z serwera są usuwane,
  a pobierana jest najnowsza strona. Wysyłane i nieudane zostają, znaczniki usunięcia też.
- **Subskrypcje**: `removedIds` i `SubscriptionRemoved.id` to id subskrypcji. Usunięcie subskrypcji usuwa pokój,
  wiadomości, znaczniki usunięcia i stan synchronizacji. Pierwsza synchronizacja (bez znacznika) to pełna lista, więc
  usuwa lokalne subskrypcje, których na niej nie ma.
- **Widoki**: oś `ts DESC, id DESC`, wątek `ts ASC, id ASC` razem z wiadomością początkową. Odpowiedzi w wątku są na osi
  tylko z `tshow`. Obserwator osi powtarza zapytanie tylko po zmianie wiadomości swojego pokoju i nie emituje
  niezmienionej listy; rozkodowane wiadomości pamięta, dopóki wiersz się nie zmieni. Lista pokoi idzie od ostatnio
  aktywnego (`RoomEntry.activityAt`, potem `rid`), bez ukrytych (`open == false`).
- **Wysyłka**: od razu wiersz `pending` z id klienta. Wysyłki jednego pokoju idą po kolei przez kolejkę na pokój.
  Odpowiedź REST i zdarzenie zapisują to samo po `_id`, w dowolnej kolejności. Przy `RcNetworkException` albo
  `RcApiException` (np. powtórzone id) najpierw `message(id)`: jeśli wiadomość istnieje i jest moja, staje się wysłaną,
  w przeciwnym razie nieudaną. Przy tworzeniu konta `pending` z poprzedniego uruchomienia stają się `failed`.
  `retry` ponawia nieudaną, `discard` usuwa nieudaną.
- **Edycja, usunięcie, reakcja, markRead, markUnread, setFavorite, hide**: najpierw REST, a zmiana lokalna dopiero po
  zgodzie serwera. Edycja zapisuje wersję z odpowiedzi, usunięcie zostawia znacznik usunięcia. Reakcja i operacje na
  liście zmieniają wiersz bez zmiany `_updatedAt`, więc nowsza wersja z serwera je zastąpi.
- **Błąd REST w synchronizacji**: bufor i tak jest nakładany (dalej na żywo), a całość ponawiana po `retryDelay`
  (5 s, przy `RcRateLimitedException` co najmniej `retryAfter`). Połączenie nie jest zrywane: brak `stop` i
  `reconnectNow`. `RcUnauthorizedException` nie jest ponawiany.
- **`openRoom`/`closeRoom`**: licznik na pokój. `watchRoom` jest wywoływane przy przejściu 0→1, a `unwatchRoom` przy 1→0.
  Nadmiarowe `closeRoom` niczego nie robi. Pokój otwarty przed `start` zaczyna być obserwowany po starcie.
  **`stop`**: anuluje subskrypcje strumieni i timer ponowienia, wywołuje `unwatchRoom` dla otwartych pokoi i
  `realtime.stop()`. Liczniki zostają i wracają po `start`. **`wipe`**: `stop`, potem usunięcie wszystkich tabel. Późne
  odpowiedzi niczego już nie zapisują, a obserwatorzy dostają puste listy.
- **Ustawienia**: `watchSettings` daje najpierw bieżące, potem zmiany ze `ServerSettingChanged`. Ustawienia są tylko
  w pamięci.

## Wyniki testów

Bramka `tool/check.sh` na końcu pracy:

```
pub get (flutter)                               OK         0.4 s
format                                          OK         0.1 s
analyze                                         OK         2.3 s
test flutchat [flutter]                         OK         6.8 s
test rc_core (packages/rc_core) [dart]          OK         0.9 s
test rc_data (packages/rc_data) [dart]          OK         8.5 s
OK: wszystkie kroki przeszły.
```

`rc_data`: 246 testów (`sync_test` 21, `messages_test` 15, `account_test` 10, `random_sync_test` 200), wszystkie
na bazie w pamięci (`NativeDatabase.memory()`, dwa na pliku tymczasowym: restart i migracje) i ręcznie
napisanych atrapach. Każda reguła ze zlecenia ma osobny test:

| Reguła | Test |
|---|---|
| bufor, potem REST, potem bufor | `sync_test`: subskrypcja o równym `_updatedAt` z bufora wygrywa z REST; w trakcie REST baza pusta |
| `_updatedAt` nie starszy; usunięta nie wraca | `sync_test` „zapis po _id” (zdarzenia i REST po usunięciu) |
| znaczniki z czasu serwera, po wszystkich stronach, zakładka 2 s, powtórki | `sync_test` „znaczniki synchronizacji” (zegar atrapy w 1970 r., błąd 2. strony, kursor −2000 ms, −1 ms na granicy strony, brak emisji przy powtórkach) |
| luka ponad 20 stron | `sync_test` „zbyt duża luka” (20 wywołań, reset, nieudana zostaje) i „luka mniejsza” (bez resetu) |
| `removedIds` to id subskrypcji | `sync_test` „lista pokoi” (delta i zdarzenie; id pokoju niczego nie usuwa) |
| sortowanie; inny pokój nie odświeża osi | `messages_test` „oś pokoju” |
| wysyłka: pending, wersja serwera, obie kolejności, restart, po kolei | `messages_test` „wysyłka” i „po restarcie aplikacji” |
| edycja/usunięcie/reakcja bez zmian przy odmowie | `messages_test` „odmowa serwera” |
| oczekujące nie wpływają na znaczniki | `sync_test` „wiadomości wysyłane i nieudane…” |
| openRoom/closeRoom, stop, wipe | `account_test` |
| błąd REST ponawiany bez zrywania | `sync_test` „błąd REST podczas synchronizacji” |

**Test losowy** (`random_sync_test.dart`): 200 stałych ziaren, każde 400 kroków na dwóch pokojach. Serwer w pamięci
ma własny zegar, którego krok bywa zerowy, więc różne dokumenty mają identyczne czasy. Kursory zmian i usunięć są
ostre (`$gt`, jak na serwerze), jest kosz z `_deletedAt` i odmowa powtórzonego id. W krokach są wysyłki (także z błędem
przed i po zapisie), edycje, usunięcia, reakcje, `retry`/`discard`, `loadOlder`, `markRead`, otwieranie i zamykanie
pokoju b, zerwania, zdarzenia przestawione i zdublowane, spóźnione powtórki z bieżącego połączenia, usunięcia zbiorcze
z listą id i bez niej, wiadomości „z innego urządzenia” w nieobserwowanym pokoju, błędy dowolnych wywołań REST oraz
zmiany na serwerze w trakcie żądań. Na koniec następuje ponowne połączenie i `loadOlder` do początku. Test sprawdza,
że wiadomości wysłane w bazie są równe wiadomościom serwera (pełna równość modeli), że niewysłane są tylko `failed`
i nie ma ich na serwerze, że oś jest posortowana oraz że subskrypcje i pokoje są równe serwerowym. Przebieg jest
deterministyczny: id z generatora z ziarnem, ponowienia z opóźnieniem 0, `whenIdle` bez zegara. Dwa uruchomienia
dały identyczne odciski dzienników wywołań. 200 ziaren trwa około 7 s.

**Błędy znalezione przez test losowy i poprawione:**
1. Bufor przeżywał zerwanie. Zdarzenia z połączenia, którego uzupełnienie się nie skończyło, nakładały się po
   późniejszym załadowaniu najnowszej strony i przywracały wiadomość usuniętą w przerwie (ziarno 162). Teraz bufor jest
   czyszczony przy każdej zmianie epoki. Te zdarzenia obejmuje następne uzupełnienie, bo znaczniki od nich nie urosły.
2. Najnowsza strona nie usuwała wiadomości, które wcześniej przyszły zdarzeniem (np. moja z innego urządzenia
   w nieotwartym pokoju), a potem zostały usunięte bez zdarzenia. Teraz strona zastępuje wiadomości osi znane przed
   żądaniem. Te, które przyszły w trakcie żądania, zostają.
3. Granica pobranej historii porównywała tylko `ts`. Przy równym czasie przepuszczała wiadomości spoza pobranego
   fragmentu. Teraz porównuje `(ts, _id)`.
4. Kursor `next` z ostrym `$gt` gubił wiadomości o tym samym ms na granicy strony. Teraz kolejna strona zaczyna się
   1 ms wcześniej. Gdy cała strona ma jeden czas tuż za kursorem, ta sama strona jest pobierana z podwojonym `count`.

**Kontrola mutacyjna** (kod celowo psuty skryptem, potem przywracany): wykryte zostały wyłączenie porównania
`_updatedAt`, znaczników usunięcia, bufora, przejścia `pending→failed`, kolejki wysyłek, limitu 20 stron, kursora −1 ms,
ponawiania, zachowania niewysłanych przy resecie, liczenia `openRoom`, zwalniania pokoi w `stop`, `removedIds` jako id
subskrypcji, zmiany lokalnej przed odpowiedzią przy edycji, czyszczenia bufora i zastępowania najnowszej strony.
Niewykryte, bo nie zmieniają zachowania:
- filtr `rid` w obserwatorze osi: brak emisji zapewnia też porównanie list, filtr oszczędza tylko zapytania;
- pomijanie wiadomości wysyłanych przy liczeniu granicy historii: czas wysyłanej jest zawsze najnowszy w pokoju.

## Decyzje

- **Znaczniki tylko z przejść REST**, nigdy ze zdarzeń. `RcRealtime.watchRoom` nie sygnalizuje, kiedy subskrypcja
  pokoju naprawdę działa, więc przesuwanie znacznika zdarzeniami mogłoby przeskoczyć zmianę z okna między zrzutem
  REST a startem subskrypcji. Koszt: po zerwaniu znacznik bywa starszy i strony się powtarzają. Zakładka −1 ms daje
  przy `count=100` około 99 nowych pozycji na stronę.
- **Znacznik usunięć jest osobny od znacznika zmian.** Inaczej usunięcie zaobserwowane później mogłoby przesunąć
  znacznik przed niewidzianą zmianą.
- **Granica historii**: nowa wiadomość starsza niż najstarsza pobrana jest pomijana przy synchronizacji i
  w zdarzeniach, gdy istnieją starsze strony (`hasOlder`). Dzięki temu edycja dawnej wiadomości nie robi dziury na
  osi, a `loadOlder` i tak pobierze jej aktualną wersję.
- **Pokój bez subskrypcji** (po synchronizacji listy) nie jest uzupełniany, nawet gdy jest otwarty, bo serwer i tak
  by odmówił. Podgląd kanału bez członkostwa wymaga zmiany tej reguły.
- **`openRoom`** czeka na pierwszą próbę uzupełnienia. Błąd nie jest rzucany, tylko ponawiany w tle, a dane lokalne
  są dostępne od razu.
- **Czas wiadomości wysyłanej**: `max(teraz, najnowszy ts w pokoju + 1 ms)`, tylko do pokazania na końcu osi. Nie
  trafia do znaczników ani do granicy historii.
- **Edycja, reakcja i usunięcie wiadomości niewysłanej** rzucają `RcApiException(code: 'error-message-not-sent')`.
  Wyjątek: usunięcie nieudanej działa jak `discard`. Nieznane id daje `RcApiException(code: 'error-message-not-found')`.
  Błędy spoza `RcException` (np. bazy) są zamieniane na `RcApiException(code: 'local-database')`, bo kontrakt dopuszcza
  tylko `RcException`.
- **Reakcja**: klucz z dwukropkami (`tada` → `:tada:`), kierunek z bieżącego stanu (`usernames` zawiera mój login).
- **Znaczniki usunięcia** nie wygasają. Znikają razem z pokojem i przy `wipe`. Zajmują tylko id.
- **`MessagesDeleted` bez id**: reset wiadomości pokoju z serwera. Otwarty pokój jest od razu pobierany od nowa.
- **Test losowy powtarza tylko zdarzenia z bieżącego połączenia.** Według research/02 (TL;DR pkt 4) po zerwaniu
  zdarzenia przepadają, więc powtórka zdarzenia sprzed zerwania jest poza kontraktem. Wewnątrz połączenia zdarzenia
  są dowolnie przestawiane i dublowane. W atrapie kolejne zmiany jednego dokumentu mają rosnący `_updatedAt`, a różne
  dokumenty mogą mieć identyczny.
- `SyncedAccount` to fabryka z nazwanymi parametrami. Repozytoria są wystawione jako typy z kontraktu.

## Czego nie zrobiono / uwagi dla innych

- **Brak testu na żywym serwerze.** `rc_data` nie ma części sieciowej: `RcRestApi` i `RcRealtime` powstają równolegle
  w `f1-rest` i `f1-realtime`. Serwera testowego nie używałem. Test na żywo ma sens po scaleniu fali 1.
- **Uwagi do kontraktów `rc_core`** (nie zmieniałem ich):
  1. `RcRealtime.watchRoom` nie daje sygnału gotowości subskrypcji pokoju. Pokój otwarty w stanie `connected` jest
     uzupełniany od razu, więc zmiana z okna między zrzutem REST a startem subskrypcji pojawi się dopiero przy
     następnym uzupełnieniu (ponowne połączenie albo ponowne otwarcie). Propozycja: zdarzenie „pokój gotowy” albo
     `Future<void> watchRoom`.
  2. `updatedMessages`/`deletedMessages`: kontrakt nie mówi, czy `rc_rest` kompensuje ostry kursor `$gt`. `rc_data`
     cofa kursor o 1 ms; jeśli `rc_rest` też to robi, będą tylko powtórki.
  3. `history`: nie wiadomo, czy zwraca odpowiedzi w wątkach. Zastępowanie najnowszej strony dotyczy więc tylko
     wiadomości osi (bez ukrytych odpowiedzi). Brak REST dla wątków, więc `watchThread` pokazuje tylko to, co jest lokalnie.
  4. Dwie różne wersje tej samej wiadomości z identycznym `_updatedAt` są nierozróżnialne: wygrywa ostatnio zapisana.
     Ograniczenie samej reguły, bo serwer nie podaje numeru wersji.
  5. `MessageDeleted` nie ma czasu usunięcia, więc znaczniki usunięcia ze zdarzeń mają `deleted_at = null`.
  6. Wysłana i usunięta zanim klient się o tym dowiedział (zerwana odpowiedź i nieudane sprawdzenie) zostaje lokalnie
     jako `failed`. Ponowienie trafi na odmowę i znów sprawdzi `message(id)`.
- **Poza zakresem**: obecność, pisanie, powiadomienia i `OwnUserChanged` (aplikacja bierze je wprost z `RcRealtime`),
  automatyczne ponawianie nieudanych po powrocie sieci (F-08), szyfrowanie bazy (F-09), przechowywanie ustawień
  serwera w bazie, otwieranie pliku bazy (aplikacja, np. `drift_flutter`).
- `build.yaml` ma `test_dir: test/drift/` dla `drift_dev make-migrations`; katalogu nie tworzyłem, bo przy jednej
  wersji schematu nie ma czego testować. Przy wersji 2: `dart run drift_dev make-migrations`.
- Testy restartu i migracji celowo otwierają drugą instancję `RcDatabase` (inny executor), więc na czas tych testów
  wyłączają ostrzeżenie drift o wielu instancjach. Przy zielonych testach w wyjściu nie ma ostrzeżeń.
