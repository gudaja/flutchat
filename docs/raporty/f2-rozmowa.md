# Raport f2-rozmowa: logika ekranu rozmowy i uprawnień

Gałąź `pc2/f2-rozmowa`. Zmiany wyłącznie w nowych katalogach `lib/src/room/`, `lib/src/permissions/`, `test/room/`,
`test/permissions/` i w tym raporcie. Bez nowych zależności, bez zmian w pakietach, trasach i l10n. Cubity nie zawierają
tekstów dla użytkownika: zwracają enumy i typy (`WriteBlock`, `ComposerResult`, `Failure` z `lib/src/app/failures.dart`).

## Co zrobione

| Plik | Zawartość |
|---|---|
| `lib/src/room/timeline.dart` | elementy osi (sealed `TimelineItem`), `CalendarDay`, czyste funkcje `buildTimeline`, `isSequential`, `firstUnreadId` |
| `lib/src/room/room_cubit.dart` | `RoomCubit`, `RoomState`, `RoomStatus`, `HistoryStatus`, `MessageAction`, `RoomActionFailure` |
| `lib/src/room/composer_cubit.dart` | `ComposerCubit`, `ComposerState`, `ComposerResult`, `ComposerDrafts` |
| `lib/src/room/clock.dart` | `RoomClock` (zegar i liczniki do wstrzyknięcia), `LocalTime`, `deviceLocalTime` |
| `lib/src/room/presence_registry.dart` | `PresenceRegistry`: wspólny zbiór śledzonej obecności z licznikiem odwołań |
| `lib/src/permissions/permissions.dart` | `Permissions` (role uprawnień, reguła F-05), `PermissionIds` |
| `lib/src/permissions/permissions_cubit.dart` | `PermissionsCubit`: `permissions()` przy każdym połączeniu |
| `lib/src/permissions/room_rules.dart` | `RoomRules` (edycja, usuwanie, reakcje, pisanie), `MessageEditSettings`, `WriteBlock` |

## Publiczne klasy dla autora ekranu

### Składanie

```dart
final permissions = PermissionsCubit(rest: account.api, realtime: account.realtime); // jeden na konto
final presence = PresenceRegistry(account.realtime);                                 // jeden na konto
final drafts = ComposerDrafts();                                                     // jeden na konto

final room = RoomCubit(
  account: account.data, realtime: account.realtime, session: account.session, rid: rid,
  permissions: permissions, rest: account.api, presence: presence,
);
final composer = ComposerCubit(
  room: room, account: account.data, realtime: account.realtime, drafts: drafts,
);
// Zamknięcie: najpierw composer, potem room (room zamyka pokój w repozytorium).
```

Parametry opcjonalne `RoomCubit`: `clock` (domyślnie zegar systemowy), `toLocal` (strefa liczenia dni, domyślnie strefa
urządzenia), `markReadInterval` (2 s). Bez `permissions` obowiązują uprawnienia podstawowe, bez `rest` nie ma
początkowego stanu obecności, bez `presence` cubit nie zgłasza rozmówcy do śledzenia.

### `RoomCubit` → `RoomState`

- `status`: `loading` → `ready`; `unavailable`, gdy `watchRoom` daje null (pokój usunięty, brak subskrypcji; wraca do
  `ready`, gdy pokój się pojawi); `failed`, gdy baza zgłosi błąd.
- `items`: lista od najnowszego, gotowa do `ListView(reverse: true)`. Elementy (sealed `TimelineItem`, każdy ma stały
  `key` na klucz widżetu):
  - `MessageItem(message, continuation)`: `continuation == false` to pierwsza wiadomość grupy (z nagłówkiem),
    `true` to kolejna tego samego autora. Stan wysyłki w `message.delivery`.
  - `SystemMessageItem(message)`: tekst wybiera ekran po `message.systemType` (także `rm`).
  - `DaySeparator(day)`: nad najstarszą wiadomością dnia; `day.asDateTime` do formatowania.
  - `UnreadSeparator()`: nad pierwszą nieprzeczytaną.
- `history`: `idle` (mogą być starsze), `loading`, `failed` (powód w `historyFailure`), `complete` (początek historii).
- `typing`: kto pisze, w kolejności rozpoczęcia; `useRealName` mówi, czy to nazwiska.
- `peerPresence`: obecność rozmówcy w rozmowie jeden na jeden, null gdy nieznana albo to nie taka rozmowa.
- `busy`: id wiadomości, na których trwa operacja (np. do wskaźnika i wyłączenia menu).
- `connection`: stan połączenia na żywo (pasek „łączenie…”).
- `rules` (`RoomRules`), `entry` (subskrypcja i pokój, np. tytuł), `writeBlock`.

Metody:
- `setVisibility(onTop:, appActive:, atBottom:)`: ekran zgłasza każdą zmianę. Pokój oznaczany jako przeczytany tylko
  przy trzech prawdach i gdy subskrypcja ma nieprzeczytane.
- `loadOlder()`: wołać przy dojściu do góry osi; równoległe wywołania i wywołania po `complete` nic nie robią, po
  `failed` ponawia.
- `actionsFor(message)` → `Set<MessageAction>` (`retry`, `discard`, `edit`, `delete`, `react`), liczone teraz,
  z limitami czasu. Do budowy menu wiadomości.
- `retry`, `discard`, `delete`, `toggleReaction(id, emoji)`, `edit(id, text)` → `Future<bool>`. Błąd trafia do
  strumienia `failures` (`RoomActionFailure(action, messageId, failure)`) i nie zmienia listy. Operacja niedozwolona
  albo na nieznanej wiadomości daje `FailureKind.forbidden` bez wywołania serwera. `delete` na nieudanej wysyłce
  usuwa ją z urządzenia.
- `lastEditableOwnMessage()`: używa tego `ComposerCubit.editLast`.

### `ComposerCubit` → `ComposerState`

- `text`, `editing` (edytowana `Message` albo null), `saving`, `block` (`WriteBlock?`), `maxLength`.
- Pochodne: `trimmed`, `isTooLong` (długość po przycięciu > `Message_MaxAllowedSize`, w jednostkach UTF-16 jak na
  serwerze), `canSubmit`, `isEditing`.
- `setText(text)` przy każdej zmianie pola: zapisuje szkic, wysyła „pisze…” (połączenie samo opóźnia start, ponawia
  i kończy po bezczynności).
- `submit()` → `ComposerResult`: `sent`, `edited`, `empty`, `tooLong`, `blocked`, `busy` (trwa zapis edycji), `failed`.
  Przy `failed` tekst zostaje w polu; szczegół błędu edycji przychodzi z `RoomCubit.failures`.
- `startEditing(message)` → bool, `cancelEditing()`, `editLast()` → bool (strzałka w górę w pustym polu).
- `WriteBlock`: `archived`, `blockedByMe`, `blockedByOther`, `readOnly` (`ro` bez `post-readonly`), `muted`;
  kolejność wartości to pierwszeństwo.

### Uprawnienia

- `Permissions.has(id, userRoles:, roomRoles:)`: role uprawnienia ∩ (role użytkownika ∪ role w subskrypcji) ≠ ∅.
  `Permissions.unknown` (przed pobraniem) daje tylko `Permissions.basic` = `{delete-own-message}`.
- `PermissionsCubit`: stan `Permissions`, pobierany przy każdym wejściu w `RealtimeStatus.connected`; błąd zostawia
  poprzedni stan, równoległe odświeżenia łączą się w jedno z powtórką.
- `RoomRules(me:, entry:, permissions:, settings:)`: `canEdit(m, now)`, `canDelete(m, now)`, `canReact(m)`,
  `canRetry(m)`, `canDiscard(m)`, `writeBlock`, `canPost`, `has(id)`.

## Zachowanie i decyzje

1. **Grupowanie** jak `isMessageSequential` (web) / `isSameUser` (mobile): ten sam `u._id` i `alias`, żadna nie jest
   systemowa ani odpowiedzią w wątku (`tmid`), obie `groupable`, odstęp od poprzedniej w `[0, Message_GroupingPeriod)`,
   ten sam dzień, brak separatora nieprzeczytanych między nimi. Okres 0 wyłącza grupowanie. Ukryte typy systemowe
   (`Hide_System_Messages`) są pomijane i nie przerywają grupy. `room.sysMes` nie jest w modelu `Room`, więc
   ukrywanie per pokój czeka na rozszerzenie `rc_core`.
2. **Dzień** liczony funkcją `toLocal` (domyślnie strefa urządzenia). Test sprawdza strefę UTC+2 niezależnie od
   strefy maszyny.
3. **Separator nieprzeczytanych**: granica to `ls` (albo `ts` dołączenia, gdy `ls` brak) z pierwszej migawki
   subskrypcji, która ma nieprzeczytane (`alert`, `unread`, wzmianki), a użytkownik akurat nie czyta. Raz ustalona nie
   zmienia się do zamknięcia pokoju, więc oznaczenie jako przeczytany ani nowe wiadomości jej nie przesuwają.
   Separator stoi nad najstarszą cudzą, zwykłą i wysłaną wiadomością nowszą niż granica. Wiadomości, które przychodzą,
   gdy użytkownik jest na dole osi, separatora nie dostają; te, które przychodzą, gdy przewinął w górę, dostają.
   Gdy granica leży przed załadowaną stroną, separator jest nad najstarszą załadowaną nieprzeczytaną, a po
   `loadOlder` przesuwa się na właściwe miejsce (pole `firstUnread` z `rooms.history` nie jest dostępne w kontrakcie).
4. **Oznaczanie jako przeczytany**: tylko przy `onTop && appActive && atBottom` i nieprzeczytanych w subskrypcji;
   najwyżej raz na `markReadInterval`, przy częstszych zmianach jedno opóźnione wywołanie. Repozytorium po udanym
   `markRead` zeruje liczniki, więc kolejne zdarzenie nie wywołuje następnego. Po błędzie brak automatycznego
   ponawiania: kolejna próba dopiero przy zmianie danych lub widoczności (bez pętli przy braku sieci).
5. **Otwarcie i zamknięcie**: `openRoom` przy utworzeniu, `closeRoom` przy `close` zawsze po zakończeniu `openRoom`
   (także nieudanym), bo repozytorium liczy otwarcia.
6. **Kto pisze**: `TypingChanged` tego pokoju bez `threadId`, bez własnej nazwy (login, a przy `UI_Use_Real_Name`
   także nazwisko). Po wyjściu ze stanu `connected` lista jest czyszczona (research/02 §6).
7. **Obecność**: rozmówca z `room.uids` (bez siebie, tylko gdy dokładnie jeden), a bez `uids` z `rid` rozmowy
   bezpośredniej (złączenie id obu osób). Stan początkowy z `RcRestApi.presence`, odświeżany po każdym połączeniu,
   zmiany z `PresenceChanged`. `RcRealtime.watchPresence` zastępuje cały zbiór, dlatego `PresenceRegistry` łączy
   zgłoszenia wielu ekranów; aplikacja powinna mieć jeden rejestr na konto.
8. **Edycja**: reguła jak w metodzie serwera `updateMessage`: `edit-message` **albo** (`Message_AllowEditing` i własna),
   potem limit `…BlockEditInMinutes` (0 = bez limitu) z wyjątkiem `bypass-time-limit-edit-and-delete`. To różni się od
   skrótu w research/01 §6.2 („`Message_AllowEditing` i (…)”): moderator z `edit-message` edytuje także przy
   wyłączonym ustawieniu. Jeśli serwer jednak odmówi, użytkownik dostaje zwykły błąd akcji.
9. **Usuwanie**: `force-delete-message` zawsze; inaczej `delete-message` albo (`Message_AllowDeleting`, własna i
   `delete-own-message`), w limicie `…BlockDeleteInMinutes` z wyjątkiem bypass. Jak w mobile, edycja i usuwanie są
   niedostępne w pokoju, w którym nie można pisać.
10. **Reakcje**: nie w pokoju zarchiwizowanym, zablokowanym ani przy wyciszeniu; w `ro` tylko z `reactWhenReadOnly`
    albo `post-readonly`.
11. **Wysyłka**: tekst przycinany `trim()` z obu stron (jak oryginał). Pole czyszczone od razu; jeśli zapis lokalny
    rzuci, tekst wraca, o ile użytkownik nie zaczął pisać nowego. Błąd sieci widać jako `DeliveryStatus.failed`.
12. **Szkic** osobny dla `rid` w `ComposerDrafts` (pamięć do końca działania aplikacji). Tekst edycji nie trafia do
    szkicu; po zapisie albo anulowaniu wraca tekst sprzed edycji. Edycja nie wysyła „pisze…”.
13. **Uprawnienia bez danych**: tylko `delete-own-message` (domyślne uprawnienie roli `user` istotne dla wiadomości).
    Pisanie w pokoju `ro`, edycja i usuwanie cudzych czekają na dane. Role globalne biorę z `session.me.roles`; zmian
    ról na żywo (`OwnUserChanged`) cubit nie śledzi.
14. **Operacje** na jednej wiadomości nie nakładają się: druga w trakcie pierwszej zwraca fałsz bez zdarzenia.

## Testy

| Plik | Testy | Co sprawdza |
|---|---|---|
| `test/room/timeline_test.dart` | 17 | grupowanie i jego warunki, strefa UTC+2, separatory, ukryte typy, klucze |
| `test/room/room_cubit_test.dart` | 33 | cykl życia, stany, separator, oznaczanie (warunki, częstotliwość, brak pętli, błąd), pisanie, obecność, historia, operacje i zdarzenia błędów |
| `test/room/composer_cubit_test.dart` | 21 | szkice, wysyłka, limit, „pisze…”, edycja (zapis, anulowanie, błąd, w trakcie zapisu), strzałka w górę, tylko do odczytu |
| `test/room/room_flow_test.dart` | 8 | oba cubity na `SyncedAccount` z bazą w pamięci, `FakeRestServer` i `FakeRoomRealtime`: otwarcie, starsza strona i początek historii, oznaczenie jako przeczytany, wysyłka i odpowiedź serwera, edycja, usunięcie, wiadomość na żywo, zerwanie połączenia (nieudana wysyłka, luka uzupełniona po powrocie, ponowienie), `ro` |
| `test/permissions/room_rules_test.dart` | 19 | reguła ról, brak danych, edycja, usuwanie, limity, force/bypass, powody blokady, reakcje |
| `test/permissions/permissions_cubit_test.dart` | 6 | pobieranie przy połączeniu i po ponownym, błąd, łączenie odświeżeń |

Atrapy: `test/room/fakes.dart` (zegar, połączenie, repozytoria, konto; rozszerza `test/helpers/fakes.dart`) i
`test/room/fake_server.dart` (serwer REST w pamięci ze zdarzeniami).

Kontrola testów mutacjami (ręcznie, cofnięte): usunięcie warunku „ma nieprzeczytane” przed `markRead` oblewa test
„bez pętli po własnym zdarzeniu”; liczenie separatora z bieżącego `ls` oblewa „nie przeskakuje…”.

Wynik `tool/check.sh` (bez `--live`, `--golden`):

```text
pub get (flutter)                               OK
format                                          OK
analyze                                         OK
test flutchat [flutter]                         OK
test rc_core (packages/rc_core) [dart]          OK
test rc_data (packages/rc_data) [dart]          OK
test rc_realtime (packages/rc_realtime) [dart]  OK
test rc_rest (packages/rc_rest) [dart]          OK
test rc_ui (packages/rc_ui) [flutter]           OK
OK: wszystkie kroki przeszły.
```

## Czego nie zrobiono

- Ekran, trasy i napisy: następne zadanie. Aplikacja nie tworzy jeszcze `PermissionsCubit`, `PresenceRegistry` ani
  `ComposerDrafts`; trzeba je dodać przy koncie (np. obok `RoomListCubit`).
- Brak testu na żywym serwerze: zakres dotyczył logiki, a sieć jest już sprawdzona w `rc_rest`, `rc_realtime` i
  `rc_data`. Aplikacji nie uruchamiałem, bo nie ma jeszcze ekranu.
- Wątki: oś i pole działają tylko dla głównej rozmowy (szkic po `rid`, bez `tmid`).
- Szkice nie są zapisywane na serwerze (`rooms.saveDraft`, CMP-05) ani na dysku.
- Edycja do pustego tekstu zwraca `empty`; oryginał proponuje wtedy usunięcie wiadomości: decyzja dla ekranu.
- `room.sysMes` (ukrywanie typów systemowych per pokój) i `firstUnread`/`unreadNotLoaded` z `rooms.history`:
  wymagają zmiany kontraktu w `rc_core`.
