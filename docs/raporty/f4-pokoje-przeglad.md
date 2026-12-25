# Raport f4-pokoje-przeglad

Gałąź `pc2/f4-pokoje-przeglad`. Niezależny przegląd zadania f4-pokoje: operacje na pokojach z
listy (`SubscriptionOverlay`), preferencje (`SyncedPreferences`), cubity `room_info`,
`room_create`, `preferences`, reguły (`RoomAdminRules`, `CreateRoomRules`, `room_rules.dart`),
kolejność listy pokoi, `rc_rest`, oraz znane błędy ze zlecenia. Ekranów, `lib/src/app`,
`session`, `media`, `emoji`, `l10n` i `rc_ui` nie ruszałem. Z `lib/src/room` niczego.

Porównanie z Rocket.Chat 9.1.2 opiera się na źródłach z publicznego repo (tag `9.1.2`,
sparse checkout poza repo) i na zachowaniu serwera testowego. Zgodność reguł, sortowania,
nazw i parametrów REST sprawdzał dodatkowo osobny agent, także na żywo we własnych pokojach.
Jego ustalenia zweryfikowałem w źródłach, zanim cokolwiek poprawiłem.

## Wyniki

- `tool/check.sh --live`: **wszystkie kroki OK** (format, analyze `--fatal-infos`, testy
  6 pakietów razem z `live`; rc_data 27–43 s).
- Test losowy synchronizacji, ziarna 1–1500 (`RC_SEEDS=1-1500`), po zmianie silnika: wszystkie
  przechodzą.
- Każda poprawka ma test regresji, który bez niej nie przechodzi. Dla każdego sprawdziłem, że
  pada przed poprawką. Dla zachowania wierszy okna skoku dodatkowo mutacja (pusta lista `keep`)
  łamie test.
- Pokoje testowe (`f4pp-*`) usunięte. Po przebiegu `rooms.adminRooms?filter=f4pp` jest
  puste. Ustawień serwera, haseł ani danych seed nie zmieniałem.

## Znalezione i poprawione (jeden commit na błąd)

### rc_data

1. **1fa2498: nakładka subskrypcji: „nieprzeczytany” wracał na chwilę po „przeczytany”.**
   - Po udanej operacji z listy do bazy szła sama zmiana. Gdy w trakcie przyszło inne
     zdarzenie subskrypcji, nie szło nic.
   - Dwa scenariusze, oba z testem:
     - Spóźnione zdarzenie poprzedniej operacji (nieprzeczytany, potem przeczytany, zdarzenia
       w drodze) nadpisywało wynik.
     - Nowa wiadomość w trakcie „przeczytany” zdejmowała zmianę z nakładki, zanim przyszło
       zdarzenie przeczytania.
   - Poprawka: po sukcesie nakładka pobiera subskrypcję (`subscriptions.getOne`) i zapisuje ją
     jak zdarzenie, czyli tylko gdy nie jest starsza (`_notOlder`).
     - Wersja z serwera ma `_updatedAt` późniejszy niż zdarzenia w drodze, więc te są potem
       odrzucane.
     - Nowsza zmiana z innego urządzenia (późniejszy `_updatedAt`) nadal wygrywa; ten test
       został.
     - Gdy pobranie się nie uda, działa jak dotąd (zmiana tylko przy niezmienionym
       `updatedAt`).
     - Koszt: jedno żądanie GET na operację. `markRead` z pokoju jest i tak dławiony
       przez `markReadInterval`.
   - Drugi, starszy powód mignięcia: drift odświeża obserwowane zapytania asynchronicznie, a
     nakładka zdejmowała zmianę zaraz po zapisie. Lista pokazywała wtedy poprzedni wynik
     zapytania bez zmiany. Nowe `LocalStore.settle()` czeka, aż zapytania odczytają zapis.
   - Test „już ukryty to nie błąd” wstrzykiwał `error-room-already-hidden`, gdy atrapa miała
     pokój otwarty. Ujednoliciłem atrapę z tym, co ten kod oznacza (ukryty na innym
     urządzeniu, zdarzenie w drodze).
2. **ad53568: preferencje: odpowiedzi i spóźnione `/me` cofały nowsze zmiany.**
   - Odpowiedź na własną zmianę preferencji (albo statusu) nadpisywała klucz, który w
     trakcie zmieniło zdarzenie z innego urządzenia. Teraz potwierdzenie pomija klucze
     zmienione zdarzeniem od początku zapisu. Takie zdarzenie niesie wartość tę samą albo
     nowszą.
   - `/me` po ponownym połączeniu, odczytane przed zdarzeniami, które przyszły w trakcie
     (także własnym potwierdzeniem), zastępowało stan i te zmiany znikały do następnego
     połączenia. Teraz zdarzenia z czasu odczytu są nakładane na wynik jeszcze raz. To samo
     dotyczy odczytu z bazy przy starcie.
   - Atrapa serwera dostała `meGate`: odpowiedź `/me` ze stanem z chwili odczytu.
3. **6c9b1d1: okno skoku opróżniane przy pobraniu pokoju od nowa** (znane ze zlecenia).
   - Przy zbyt dużej luce `resetRoomMessages` usuwał także wiadomości otwartego okna. Okno
     zostawało z granicami, ale puste.
   - Teraz silnik pamięta otwarte okna (`openWindow` do `closeWindow`, wołane z
     `SyncedMessageWindow.close`). Przy resecie wiadomości z zakresu okna zostają
     (`resetRoomMessages(keep:)`), więc okno nie pustoszeje. Po najnowszej stronie zakres
     okna jest pobierany od nowa i zastępuje swój zakres (zmiany i usunięcia z luki).
   - Wiadomość okna zniknęła (404 z `rooms.history`, sprawdzone na serwerze): okno łączy
     się z osią.
   - Nieudane odświeżenie zostaje oznaczone (`stale`) i jest ponawiane przy kolejnym
     uzupełnieniu pokoju.

### Aplikacja

4. **a0604e2: `RoomInfoCubit.save` po błędzie nie odświeżał pokoju.** Serwer
   (`saveRoomSettings`) najpierw sprawdza wszystkie pola, a potem zapisuje je po kolei.
   Błąd zapisu jednego pola (np. zajęta nazwa) zostawia zapisane wcześniejsze i nie wysyła
   zdarzenia zmiany pokoju. Formularz pokazywał stan sprzed zapisu. Teraz odświeżenie
   następuje zawsze.
5. **18f6a0c: `loadMore` członków i plików w trakcie opóźnienia filtra.** Strona była już dla
   nowego filtra, a trafiała do listy starego. Pliki kończyły przy tym stronicowanie. To ten
   sam błąd, który przegląd f3 poprawił w listach wiadomości.
6. **52be716: `room_rules.dart`** (znane ze zlecenia):
   - `canMarkUnread` i `canReport`: nie w omnichannel i nie bez subskrypcji (jak web 9.1.2
     `useMarkAsUnreadMessageAction`, `useReportMessageAction`).
   - `canMarkUnread` dla odpowiedzi w wątku tylko z `tshow`. Serwer (`unreadMessages`)
     przestawia `ls` głównej osi, więc dla odpowiedzi spoza kanału wynik byłby mylący.
   - `canPin`: odpięcie także w pokoju archiwalnym i tylko do odczytu. Sprawdziłem na
     serwerze: `chat.unPinMessage` (i `pinMessage`) w zarchiwizowanej grupie się udaje, a web
     pokazuje „Odepnij”. Wymagana subskrypcja i pokój spoza omnichannel (jak web).
   - `canStartDiscussion`: fałsz dla niewczytanego pokoju (nie wiadomo, czy to nie dyskusja)
     i w omnichannel.
7. **b8176e3: `pinnedMessages` „od najnowszej”** (znane ze zlecenia).
   `chat.getPinnedMessages` nie sortuje i nie przyjmuje `sort`. Na serwerze zwraca od
   najstarszej wiadomości, niezależnie od kolejności przypinania; web pokazuje tak samo.
   Poprawiony opis w kontrakcie i w `MessageListState.messages`. Test live w
   `threads_live_test.dart` utrwala kolejność przypiętych (od najstarszej) i gwiazdek (od
   najnowszej). To zmiana dokumentacji, więc test nie mógł paść przed nią. Utrwala za to
   zachowanie, na którym opiera się nowy opis.
8. **48c3875: `ThreadCubit.close()` po nieudanym `openThread`** (znane ze zlecenia). Zamykał
   wątek mimo to. Repozytorium liczy otwarcia, więc zdejmował otwarcie innego widoku tego
   samego wątku. Teraz zamyka tylko po udanym otwarciu. Kontrakt mówi, że błąd `openThread`
   oznacza brak otwarcia (`SyncedThreadRepository` liczy otwarcie, zanim cokolwiek może
   się nie udać).
9. **f614bca: zespoły w `RoomAdminRules`** (potwierdzone na serwerze testowym).
   - Główny pokój zespołu:
     - Zmiana typu jest dozwolona: serwer zmienia też typ zespołu, web pozwala.
     - Usunięcie nie: `rooms.delete` odpowiada `error-cannot-delete-team-channel`, służy do
       tego `teams.delete`.
   - Kanał w zespole wymaga dodatkowo uprawnień w zakresie głównego pokoju zespołu:
     - do zmiany typu `create-team-channel`/`-group`,
     - do usunięcia `delete-team-channel`/`-group`.
   - Ról użytkownika w tamtym pokoju reguły nie znają, więc liczą się role globalne. Wynik
     jest ostrożny: właściciel zespołu bez roli globalnej nie zobaczy tych akcji.
10. **ae9acd6: lista członków w omnichannel.** `rooms.membersOrderedByRole` odpowiada
    `error-room-type-not-supported`, a `rc_rest` nie zna ścieżki dla `l` (ekran dostałby
    mylący błąd „lokalnej bazy” z `guard`). `canViewMembers` jest tam teraz fałszywe.
11. **4660fcf: sekcja „Nieprzeczytane” bez wątków.** Web (`isUnreadRoom`) liczy `tunread`,
    a `RoomEntry.hasUnread` też je liczył. Pokój z samymi nieprzeczytanymi wątkami trafiał
    do kanałów.
12. **aeefe3c: zarchiwizowane na liście.** Web 9.1.2 (`getRoomCategory`) nie pokazuje
    subskrypcji z `archived` w żadnej sekcji. `groupRooms` ich teraz nie zwraca.
13. **b49dec7: tworzenie grupy, `encrypted` zawsze jawnie.**
    - Przy `E2E_Enabled_Default_PrivateRooms` serwer ustawia `encrypted ?? true`, a klient
      wysyłał pole tylko dla `true`. Formularz mówił „bez szyfrowania”, a powstawała grupa
      szyfrowana, której klient (bez E2E) nie przeczyta.
    - Przy wymuszeniu szyfrowania serwer odrzuci teraz jawne `false`
      (`error-encrypted-private-rooms-enforced`).
    - Sprawdziłem na serwerze, że `groups.create` przyjmuje `encrypted: false`.
14. **ebbffc7: nazwa zarchiwizowanego pokoju.** `error-archived-duplicate-name` (serwer:
    `getValidRoomName`) i `error-duplicate-handle` dają w formularzu stan „zajęta”, a nie
    ogólny błąd. Oba kody dodane do `RoomErrorCodes`.

8121abb: poprawka lintu w teście (stałe literały).

## Sprawdzone i bez zmian

- **Kolejka operacji po błędzie:** błąd poprzedniej operacji nie zatrzymuje następnej
  (`catchError`). Jego zmiana schodzi z nakładki, a kolejna leży dalej.
- **`wipe` w trakcie operacji:** nakładka zapomina zmiany, a zapisy po `wipe` ignoruje
  `LocalStore._wiped`. Test „wipe zapomina zmiany w toku” przechodzi także z nowym
  pobraniem subskrypcji.
- **Wyrzucenie z pokoju w trakcie operacji:** błąd serwera zdejmuje zmianę. `getOne`
  zwraca `null`, wtedy następuje powrót do starej ścieżki, która przy braku wiersza nic nie
  robi. Usunięcie przychodzi zdarzeniem.
- **Stronicowanie członków po usunięciu członka w tym cubicie:** przesunięcie równe długości
  listy jest poprawne, bo serwer przesuwa listę o tę samą osobę. Dodani w międzyczasie są
  pomijani jako powtórki.
- **Podwójne wysłanie:** `CreateRoomCubit.submit` (`canSubmit` przy `submitting`),
  `RoomPreviewCubit.join` (`joining`/`joined`). Emisje po `close` są chronione w
  cubitach.
- **Wydajność `groupRooms`/`sortRooms` przy 2000 pokoi:** O(n log n). Klucze małymi literami
  są liczone raz przed sortowaniem, każda sekcja przechodzi jedno sortowanie.
- **REST na żywo** (agent, potwierdzone w pokojach `f4pp-*`): `channels/groups.create`
  z payloadem klienta, `rooms.saveRoomSettings` (`roomType`), `membersOrderedByRole` z
  `status[]`, `im.members`, role, `invite`/`kick`, `*.files` z `typeGroup`/`name`/`sort`,
  `rooms.saveNotification` z `"0"`/`"1"`, `rooms.leave`/`join` z `joinCode`, `nameExists`,
  kody `already-*`/`not-*`/ostatni właściciel.

## Odrzucone albo niezrobione (z uzasadnieniem)

- **Opuszczenie pokoju przy otwartym widoku:** `leave` usuwa dane pokoju z bazy, ale nie zdejmuje
  pokoju z `_liveRooms` silnika. Naprawia to zdarzenie `SubscriptionRemoved` (normalna
  ścieżka) albo nowa epoka połączenia. Problem pojawi się tylko przy zgubionym zdarzeniu
  i ponownym dołączeniu bez rozłączenia. Niewysłane wiadomości opuszczonego pokoju znikają
  razem z nim. Wysyłka w toku zapisze się jako nieudana w pokoju bez subskrypcji, co jest
  nieszkodliwe. Bez zmian, do rozważenia przy ekranie pokoju (`lib/src/room` poza
  zakresem).
- **`RoomCubit.close()`** ma tę samą konwencję co dawny `ThreadCubit` („para dla openRoom,
  nawet nieudanego”). Z `SyncedMessageRepository` jest to nieosiągalne (`_ready` nie rzuca),
  a `lib/src/room` jest poza zakresem. Zostawiłem.
- **`canEncrypt` przy `E2E_Enable`** pozwala utworzyć grupę szyfrowaną, a klient nie obsługuje
  E2E. Decyzja należy do ekranu albo zadania E2E. Rozmowy bezpośrednie przy
  `E2E_Enabled_Default_DirectRooms` serwer szyfruje sam (`im.create`, poza f4).
- **Z przeglądu zgodności, bez poprawki** (małe skutki albo potrzebne dane, których klient
  tu nie ma):
  - Dołączanie do prywatnej dyskusji przez członka pokoju nadrzędnego: serwer pozwala,
    `canJoin` tylko dla kanałów. Reguła nie zna subskrypcji pokoju nadrzędnego.
  - `room.unmuted` w pokoju tylko do odczytu: serwer i web pozwalają pisać odciszonym, a
    model `Room` nie ma tego pola.
  - Omnichannel na liście: web dzieli na `Open_Livechats`/`On_Hold_Chats`, klient wrzuca do
    „Rozmów”.
  - `Favorite_Rooms` w `RoomListOrder.from`: web bierze tylko preferencję.
  - Dyskusja rozpoznawana po `room.parentRoomId`, a web po `subscription.prid`; model
    `Subscription` nie ma `prid`.
  - Sortowanie alfabetyczne po `fname` zamiast `name` przy `UI_Use_Real_Name=false`
    (różnica tylko przy znakach specjalnych).
  - `checkRoomName` przy `UI_Allow_room_names_with_special_chars` nie sprawdza sluga ani
    listy zablokowanych nazw. Serwer odrzuci i formularz pokaże `invalid`.
  - `canSetReactWhenReadOnly` bez wymogu `ro`; `canHide` dla `l` (serwer pozwala).
- **Wiele operacji na jednym pokoju z dwóch urządzeń w tym samym milisekundowym
  `_updatedAt`:** `_notOlder` przy remisie przyjmuje nowszy zapis. Teoretyczne, bez
  zmian.

## Decyzje

- Nakładka po sukcesie pobiera subskrypcję zamiast trzymać zmianę do następnego zdarzenia.
  Rozwiązanie deterministyczne, bez zegarów, kosztem jednego GET.
- Przypięcie (nie odpięcie) nadal wymaga możliwości pisania. Serwer pozwala przypiąć także
  w archiwum, ale wiadomość systemowa „przypięto” w zamrożonym pokoju byłaby dziwna.
  Odpięcie jest zawsze dozwolone, bo to porządkowanie.
- Reguły zespołów oparte na rolach globalnych: wolę nie pokazać akcji, niż pokazać taką,
  która skończy się odmową.
- Zarchiwizowane znikają z `groupRooms` jak w web. Dostęp do nich przez katalog i
  wyszukiwanie zostaje dla ekranów.
