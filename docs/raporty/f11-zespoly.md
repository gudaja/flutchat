# f11-zespoly: raport

Zakres: TEAM-02 (kanały zespołu), TEAM-05 (konwersja kanał↔zespół, usunięcie zespołu),
RL-15 (zaproszenia do pokoi), domknięcie TEAM-01/03/04/06. Wzorzec: Rocket.Chat 9.1.2
(kod serwera i klienta web przejrzany lokalnie).

## Commity

| Commit | Co |
|---|---|
| `7fa36a4` | Kontrakty `RcTeamsApi` i `RcRoomInviteApi`, REST w `DioRestApi`, `Subscription.status`/`inviter`, kody błędów zespołów |
| `1291068` | Panel „Kanały zespołu” (lista, szukanie, filtr, autoJoin, dodanie istniejących, nowy kanał, wyjęcie, usunięcie, zmiany na żywo) |
| `dc0e8ab` | Nazwa zespołu w nagłówku kanału z przejściem do zespołu |
| `1857bd3` | Zamiana kanał→zespół i zespół→kanał, przeniesienie do zespołu, opuszczenie i usunięcie zespołu z kreatorem, usunięcie członka z zespołu |
| `0b405ab` | RL-15: ekran zaproszenia, znak na liście, brak historii przed przyjęciem |
| `6d9f784` | Format testu |

## Co zrobione, po punktach

Legenda: **[na żywo]** sprawdzone w aplikacji na własnym Xvfb przeciw własnemu serwerowi
9.1.2 (localhost:3200); **[REST na żywo]** test `live` w `rc_rest` na tym serwerze;
**[test]** tylko testy widżetów, cubitów i goldeny.

### 1. Panel „Kanały zespołu” (TEAM-02)

- Akcja `#` w nagłówku tylko w głównym pokoju zespołu; panel `kanaly-zespolu`. [na żywo]
- Lista stronicowana (25 na stronę, doładowanie przy przewinięciu), licznik „Widoczne: x z y”,
  szukanie (300 ms), filtr Wszystkie / Automatyczne dołączanie. Lista [na żywo], szukanie i filtr [test].
- Wiersz: awatar, ikona typu (publiczny/prywatny), nazwa, znacznik „Autodołączanie”; etykieta
  czytnika ekranu z typem i autoJoin. [na żywo] (znacznik), [test] (semantyka)
- Otwarcie kanału z listy. [test]. Kanał spoza mojej listy otwiera istniejący podgląd z „Dołącz”
  (RoomPreview z f4).
- „Dodaj istniejące” (`move-room-to-team`, podpowiedzi `rooms.autocomplete.availableForTeams`)
  [na żywo]; „Utwórz nowy” (`create-team-channel`/`create-team-group` w zakresie głównego pokoju,
  `teamId` w `channels.create`/`groups.create`, bez przechodzenia do kanału, jak w oryginale) [test].
- Menu wiersza: autoJoin (`edit-team-channel`), „Wyjmij z zespołu” z potwierdzeniem
  (`remove-team-channel`), „Usuń kanał” z potwierdzeniem (`delete-team-channel/group` w zespole
  i `delete-c/p` z moimi rolami w kanale). [test]
- Zmiany innych na żywo: odświeżenie po wiadomości systemowej `user-added/removed/deleted-room-from-team`
  w głównym pokoju oraz po zmianie `teamId` pokoi z mojej listy. [na żywo]: bob (moderator)
  wyjął kanał przez REST, lista u alice odświeżyła się sama. Oryginał tego nie ma.
- Wąsko (320 px) i tekst 200%: filtry w kolumnie, bez przepełnień. [test]
- Goldeny `test/teams/goldens/kanaly/` (5 motywów × desktop/touch; właściciel w oknie, członek na telefonie).

### 2. Nagłówek (TEAM-01)

- Kanał w zespole pokazuje znacznik z nazwą zespołu; klik prowadzi do głównego pokoju. Widoczny,
  gdy zespół jest publiczny albo mam subskrypcję głównego pokoju; przy błędzie `teams.info` znika
  (jak `ParentTeam`). [na żywo] dla zespołu publicznego; zespół prywatny i błąd [test].
- Ikona zespołu (team/teamLock) na liście, w nagłówku i w informacjach była już z f4; potwierdzona
  [na żywo], podobnie grupa „Zespoły” na liście (TEAM-06).

### 3. Zarządzanie (TEAM-05, TEAM-03)

- Wspólny kreator `team_rooms_wizard.dart`: wczytanie kanałów, tabela z „Zaznacz wszystkie”,
  kolumnami „Nazwa kanału” / „Dołączono” (data `ts` pokoju, jak w oryginale), wiersze
  `isLastOwner` wyłączone z ikoną ostrzeżenia (tooltip i etykieta czytnika), potem potwierdzenie
  z „Wstecz”. Bez kanałów od razu potwierdzenie. Błąd wczytania z „Spróbuj ponownie”.
  Golden `test/teams/goldens/kreator/`.
- Opuszczenie zespołu (`teams.leave` z wybranymi kanałami, `teams.listRoomsOfUser`).
  [na żywo]: alice jako jedyna właścicielka. Kanały wyłączone przez `isLastOwner` z serwera,
  a po potwierdzeniu komunikat serwera `last-owner-can-not-be-removed` po polsku.
- Usunięcie zespołu (`teams.delete` z `roomsToRemove`, lista z `teams.listRooms`; potwierdzenie
  wymienia kanały usuwane i zostające). Zastępuje dotychczasowe `rooms.delete` z `teamId`. [test];
  sam endpoint [REST na żywo].
- Zamiana zespołu w kanał (`teams.convertToChannel`, kanały z `canUserDelete`). [test] + [REST na żywo]
- Zamiana kanału/grupy w zespół (`channels/groups.convertToTeam`). [test] + [REST na żywo]
- Przeniesienie do zespołu: wybór zespołu (`teams.autocomplete`, opis skutków jak w oryginale),
  potwierdzenie, `teams.addRooms`. [test] + [REST na żywo]
- Usunięcie członka z zespołu: w głównym pokoju „Usuń z zespołu” zastępuje „Usuń z pokoju”
  (lista członków i karta osoby), kreator z kanałami tej osoby, `teams.removeMember`.
  [na żywo] do kroku potwierdzenia (menu, kreator z kanałami carol, potwierdzenie). Ostatni klik
  nie doszedł, bo sesja Xvfb została zatrzymana z zewnątrz (SIGTERM, bez błędu w logu).
  Wywołanie [REST na żywo], zachowanie po nim [test].

### 4. Zaproszenia do pokoi (RL-15)

- Ustalenie w kodzie serwera 9.1.2: subskrypcję `status: 'INVITED'` z `inviter` tworzy wyłącznie
  federacja Matrix (`createRoom` dla członków federacyjnych, `createDirectRoom`,
  `federation-matrix/src/events/member.ts`); `rooms.invite {roomId, action}` woła
  `FederationMatrix.handleInvite`, które wymaga natywnie federowanego pokoju.
  **Na serwerze testowym tego stanu nie da się wywołać, więc RL-15 nie jest sprawdzone na żywo.**
  Implementacja według payloadów z kodu serwera (`unread: 1`, `userMentions: 1`, `open: true`,
  `inviter {_id, username, name}`).
- Ekran zaproszenia zamiast pokoju (`room_create/room_invite_view.dart`): nagłówek bez akcji,
  „Zaproszenie do rozmowy”, zapraszający (awatar, nazwa, login), „Odrzuć” (secondary-danger,
  potwierdzenie z tekstem dla rozmowy i dla pokoju) i „Przyjmij”. Po przyjęciu serwer zdejmuje status,
  a ekran sam przechodzi w zwykły pokój. [test], goldeny `test/room_create/goldens/zaproszenie/`.
- Bez historii przed przyjęciem: przy zaproszeniu `RoomPage` nie tworzy cubitów pokoju, a `SyncEngine`
  pomija takie pokoje (`LocalStore.isInvited`). Test w `rc_data` nie przechodzi bez tej zmiany.
- Lista: koperta zamiast ikony typu, „zaproszenie” w etykiecie czytnika ekranu; licznik to istniejąca
  plakietka wzmianki (`userMentions: 1`). [test]

### TEAM-03, TEAM-04, TEAM-06

- TEAM-03 (członkowie zespołu): panel członków głównego pokoju z f4 + usunięcie z zespołu (wyżej).
- TEAM-04 (tworzenie zespołu): okno tworzenia zespołu było z f4; doszło tworzenie kanału w zespole.
- TEAM-06 (moje zespoły): grupa „Zespoły” na liście i zakładka zespołów w katalogu były z f4/f5;
  grupa potwierdzona [na żywo].

## Wyniki testów

- `tool/check.sh --golden`: format, analyze i testy wszystkich 7 pakietów OK (z goldenami).
- `tool/check.sh --live` (RC_URL na własny serwer 3200, po idempotentnym seedzie
  `docker/rocketchat/seed.py`): format, analyze i 5 z 7 pakietów OK. Dwa błędy, oba spoza tej zmiany:
  - `rc_rest/test/live_test.dart` „komplet zmian flutchat-history (count 3)”: świeży seed wysyła
    wiadomości równolegle, więc ponad 3 mają ten sam `_updatedAt` i strona po 3 nie przesuwa
    kursora. To zależy od danych; `updatedMessages` nie było zmieniane. Count 7 i 13 przechodzą.
  - `test/session/live_test.dart` „ustawienia i uprawnienia z serwera są dostępne bez sieci”:
    `Bad state: Cannot add new events after calling close` w `rc_e2ee` (`E2eClient._setState`).
    Ten sam błąd jest z `open_account.dart` sprzed f11, więc nie pochodzi z tej zmiany.
- Testy zespołów w `rc_rest/test/teams_live_test.dart`: 10/10 na serwerze 3200.
- Nowe testy: `test/teams/` (panel 11, cubit 7, nagłówek 4, zarządzanie 13, goldeny 20),
  `test/permissions/team_rules_test.dart`, `test/room_create/room_invite_view_test.dart` (6)
  i goldeny (10), test listy w `room_list_pane_test.dart`, test zaproszenia w `rc_data/test/sync_test.dart`,
  `rc_rest/test/teams_api_test.dart` (10).

## Decyzje

- Strona listy kanałów 25 (oryginał 10), szukanie po 300 ms (oryginał 800 ms).
- Zmiany na żywo dodane, choć oryginał ich nie ma. Przełącznika autoJoin innej osoby serwer
  nie ogłasza (`teams.updateRoom` nie wysyła zdarzenia), więc ten jeden przypadek nie odświeża się sam.
- Zamiana zespołu w kanał wymaga `convert-team` (tak sprawdza serwer). Web pokazuje ją przy
  `edit-team-channel`, przez co moderator dostałby odmowę.
- Przeniesienie do zespołu tylko z `edit-room`, jak w oryginale; `move-room-to-team` serwer sprawdza
  w wybranym zespole.
- Opuszczenie zespołu bez uprawnienia; ostatniego właściciela zatrzymuje serwer.
- Usunięcie członka z zespołu: `remove-user` (jak web) i `edit-team-member` (jak serwer).
- Znacznik autoJoin w wierszu ma krótki tekst „Autodołączanie” (osobny klucz); pełne
  „Automatyczne dołączanie” zostaje w filtrze, menu i etykiecie czytnika ekranu.
- Znak zaproszenia to koperta w miejscu ikony typu. Kolor info z oryginału wymagałby zmiany `RcRoomTile`
  (`rc_ui` poza zakresem).
- Osobne kontrakty `RcTeamsApi`/`RcRoomInviteApi` i pola `Account.teams`/`invites`; konto bez nich
  chowa akcje zespołów.
- Kody błędów zespołów bez prefiksu `error-` dopisane do `_bareCodes` w `rc_rest`, żeby trafiały
  do `RcApiException.code`.
- Usunięte klucze l10n, które przestały być używane: `roomInfoDeleteTeamTitle/Body`, `roomInfoViewChannels`.

## Wstawki we wspólnych plikach

- `lib/src/session/account.dart`, `open_account.dart`: opcjonalne pola `teams`, `invites`.
- `lib/src/room/panels/room_panels.dart`: id i wpis panelu „Kanały zespołu”.
- `lib/src/room/room_header.dart`: `TeamParentLink` w slocie `parent` (dyskusja ma pierwszeństwo).
- `lib/src/room/room_page.dart`: przy zaproszeniu `RoomInviteView` zamiast ekranu pokoju (11 linii).
- `lib/src/rooms/room_list_pane.dart`: koperta i „zaproszenie” w etykiecie (2 miejsca).
- `packages/rc_data`: `LocalStore.isInvited` i warunek w `SyncEngine._syncRoom`.
- Testowe: `test/helpers/fakes.dart`, `moderation_fakes.dart`, `test/room/room_page_harness.dart`
  (atrapa `FakeTeamsApi` w `test/helpers/team_fakes.dart`).

## Weryfikacja na żywo

Aplikacja (build debug) na własnym Xvfb, szyna sesji `dbus-run-session --config-file=test/helpers/linux_session_bus.conf`
z własnym `XDG_RUNTIME_DIR` i osobnymi katalogami danych. Serwer 3200: zespół z alice (właścicielka),
bob (moderator), carol (członkini), dave poza zespołem; kanały publiczne i grupa prywatna.
W aplikacji sprawdzone tylko konto alice. Role boba sprawdzone przez REST (wyjęcie kanału), role carol i dave'a
tylko w testach widżetów. Zrzuty nie są w repo. Na koniec usunięte z serwera: zespół testowy z kanałami
i pokoje-sondy.

Uwaga do koordynacji: wyświetlacz `:93` był zajęty przez inny proces. Moja aplikacja wystartowała
na nim na chwilę, zanim to zauważyłem; zatrzymałem ją po PID i przeszedłem na `:90`.

## Czego nie zrobiono

- RL-15 bez weryfikacji na żywo: stan `INVITED` powstaje tylko przez federację.
- W aplikacji na Xvfb brak przejścia kontami moderatora, członka i osoby spoza zespołu oraz brak
  końcowych kliknięć: usunięcia członka, usunięcia zespołu, obu konwersji i przeniesienia
  (sesja Xvfb zatrzymana z zewnątrz). Te ścieżki mają testy widżetów i testy REST na żywo.
- `check.sh --live` nie jest w pełni zielony (dwa błędy opisane wyżej, spoza tej zmiany).
- Ostrzeżenie kolorem info przy kopercie zaproszenia (wymaga `rc_ui`).
