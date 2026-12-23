# Raport f4-pokoje

Gałąź `pc2/f4-pokoje`. Operacje na pokojach z listy, tworzenie i dołączanie (także z hasłem),
podgląd kanału bez członkostwa, informacje o pokoju, członkowie i role, pliki pokoju,
powiadomienia per pokój, preferencje użytkownika i własny status. Sama logika, bez ekranów,
`lib/src/rooms`, `lib/src/session`, `lib/src/app`, `lib/l10n` i `rc_ui`. `sync_engine.dart`
i `threads.dart` (przegląd f3) nietknięte.

## Co zrobione

### Kontrakt (`rc_core`)

- `Room.joinCodeRequired`; `Subscription`: `muteGroupMentions`, `desktopNotifications`,
  `mobilePushNotifications`, `emailNotifications`, `audioNotificationValue` (kod freezed
  i json wygenerowany od nowa).
- `models/room_admin.dart`: `RoomErrorCodes` (kody błędów serwera sprawdzone na serwerze
  testowym), `CreateRoomRequest`, `RoomRole` (owner/moderator/leader), `MemberStatusFilter`,
  `RoomMember`, `MemberPage`, `RoomFile`, `FilePage`, `RoomFileType`, `RoomSettingsChange`,
  `NotificationLevel`, `RoomNotificationSettings` (`of(Subscription)`, `applyTo`, `toJson`
  z napisami `"0"`/`"1"`, bo serwer przyjmuje tylko napisy), `presenceFromName`.
- `models/preferences.dart`: `PreferenceKeys`, enumy `RoomSortBy`, `ClockMode`,
  `SendOnEnter`, `SidebarViewMode`, `ThreadToChannel`, `RoomSectionKind`; `UserPreferences`
  (surowa mapa z typowanymi getterami; nieznane albo złe wartości dają domyślną wartość
  klienta, bo serwer ich nie sprawdza); `OwnStatus`.
- `contracts/room_operations.dart`: osobne kontrakty `RoomOperations` i
  `PreferencesRepository`.
- `RcRestApi`, opisany blok na końcu: `openRoom`, `leaveRoom`, `joinRoom`, `createRoom`,
  `roomNameExists`, `subscription`, `saveRoomSettings`, `roomMembers`, `setRoomRole`,
  `inviteToRoom`, `kickFromRoom`, `roomFiles`, `saveRoomNotifications`.

### REST (`rc_rest`)

- Implementacja bloku w `DioRestApi`. Członkowie: `rooms.membersOrderedByRole` (właściciele
  pierwsi, z rolami) dla kanałów i grup, `im.members` dla DM, bo serwer zwraca tam
  `error-room-type-not-supported`. `status[]` jest powtarzany w zapytaniu. Pliki:
  `channels|groups|im.files` z `typeGroup`, `name`, `sort={"uploadedAt":-1}` (`rooms.files`
  nie istnieje). Pusta `RoomSettingsChange` nie wysyła żądania.
- `mapErrorResponse`: sam napis `error-…` w polu `error` (bez `errorType`, np.
  `error-room-already-hidden`) staje się kodem błędu także poza logowaniem.

### Dane (`rc_data`)

- `SubscriptionOverlay` (`room_operations.dart`): zmiany optymistyczne listy pokoi.
  Zmiana jest widoczna od razu, baza zmienia się dopiero po odpowiedzi serwera, po błędzie
  zmiana znika. Odpowiedź serwera trafia do bazy tylko wtedy, gdy `updatedAt` subskrypcji
  nie zmienił się od początku operacji: nowsze zdarzenie z serwera (np. z innego urządzenia)
  wygrywa. Operacje na jednym pokoju idą po kolei, liczą się do `isIdle`.
- `SyncedRoomRepository`: `markRead`, `markUnread`, `setFavorite`, `hide` przez nakładkę;
  `watchRooms`/`watchRoom` pokazują nakładkę.
- `SyncedRoomOperations` (`SyncedAccount.roomOperations`): `reopen`; `leave` (pokój znika
  od razu, wraca po błędzie, np. ostatni właściciel); `join` i `create` (potem
  odświeżenie listy pokoi); `nameExists`; `fetchRoom`; `previewHistory` (historia bez
  członkostwa, bez zapisu do bazy); `saveSettings` (potem `fetchRoom`); `members`;
  `setRole` (kody „już ma rolę”/„nie ma roli” to sukces); `invite`; `kick`; `files`;
  `notificationSettings`/`saveNotifications` (przez nakładkę).
- `SyncedPreferences` (`SyncedAccount.preferences`): start z `session.me`, potem stan
  zapamiętany w `server_cache`; odświeżenie `/me` po każdym połączeniu; zmiany na żywo ze
  zdarzeń `userData` (`settings.preferences.X`, `settings.preferences`, `settings`,
  `status`, `statusText`); zmiany w toku widoczne nad stanem serwera i wycofywane po błędzie.
- `LocalStore`: `patchSubscription(onlyIfUpdatedAt:)`, `subscriptionFor`, `room`,
  `watchRoomEntries(includeHidden:)`.

### Aplikacja (`lib/src/permissions`, `room_info`, `room_create`, `preferences`)

- `permissions/room_admin_rules.dart`: `RoomAdminRules` (co wolno w danym pokoju:
  ulubiony, ukrycie, opuszczenie, edycja, typ, hasło, członkowie, role, podgląd,
  dołączenie), `CreateRoomRules` (`create-c`/`create-p`, szyfrowanie), `RoomAdminSettings`.
- `preferences/room_list_order.dart`: czyste `sortRooms`, `sectionOf`, `groupRooms`,
  `RoomListOrder.from(prefs, settings)`. Logika jak `useRoomList` w kliencie web.
- Cubity: `RoomInfoCubit`, `RoomMembersCubit`, `RoomFilesCubit`, `CreateRoomCubit`,
  `UserPickerCubit`, `RoomPreviewCubit`, `PreferencesCubit`; `room_create/room_name.dart`
  (`checkRoomName` według `UTF8_Channel_Names_Validation` i
  `UI_Allow_room_names_with_special_chars`, jak serwer).

## Przewodnik dla autora ekranów

Skąd brać zależności: `SyncedAccount.roomOperations` (`RoomOperations`),
`SyncedAccount.preferences` (`PreferencesRepository`), `SyncedAccount.rooms`
(`RoomRepository`), `Me` z sesji, `Permissions` z istniejącego cubitu uprawnień,
`ServerSettings` z `watchSettings()`. `AccountRepository` celowo ich nie wystawia (żeby nie
łamać istniejących atrap), więc `lib/src/app` musi je przekazać, np. przez
`RepositoryProvider<RoomOperations>` i `RepositoryProvider<PreferencesRepository>`.

Wszystkie cubity mają w stanie `failure` (`Failure` z `kind` i `code`); akcje zwracają
`Future<bool>` (sukces), więc ekran może zamknąć arkusz albo pokazać błąd.

- **`RoomInfoCubit(rid, rooms, operations, me, permissions?, settings?)`**: informacje
  i akcje z menu pokoju. Stan: `status` (`loading`/`ready`/`failed`), `room`
  (baza połączona z `rooms.info`), `entry`, `isFavorite`, `isHidden`, `hasUnread`,
  `notifications`, `rules: RoomAdminRules`, `action` (trwająca akcja), `failedAction`,
  `actionFailure`, `left`. Metody: `refresh`, `save(RoomSettingsChange)`,
  `setFavorite`/`toggleFavorite`, `hide`, `reopen`, `markRead`, `markUnread`, `leave`
  (`left` po wyjściu), `saveNotifications`, `clearActionFailure`. Ostatni właściciel:
  `state.isLastOwnerFailure` → komunikat „wyznacz innego właściciela”.
- **`RoomMembersCubit(rid, operations)`**: strony członków. `load`, `loadMore`,
  `setFilter(text)` (z opóźnieniem 300 ms), `setStatusFilter(all|online)`,
  `setRole(member, role, granted:)`, `remove(member)`, `invite(userIds)`. Stan: `members`,
  `total`, `hasMore`, `status: PagedStatus`, `busy` (id członków w trakcie akcji). Spóźnione
  odpowiedzi po zmianie filtra są odrzucane. Uprawnienia do przycisków: `RoomAdminRules.canSetRole`,
  `canRemove`, `canAddMembers`.
- **`RoomFilesCubit(rid, operations)`**: `load`, `loadMore`, `setType(RoomFileType)`,
  `setName(text)` (z opóźnieniem). Stan jak u członków.
- **`CreateRoomCubit(operations, me, permissions, settings, settingsChanges)`**:
  formularz. `setName` (stan `nameStatus`: `empty`/`invalid`/`checking`/`available`/
  `taken`/`unknown`), `setPrivate`, `setReadOnly`, `setBroadcast` (wymusza tylko do
  odczytu: `effectiveReadOnly`), `setEncrypted` (tylko grupa przy `E2E_Enable`), `setTopic`,
  `addMember`/`removeMember`, `submit()` → `rid` albo null. `canSubmit`, `allowed`
  (uprawnienia), `createdRid`. Do pola członków: **`UserPickerCubit(rest, myId, excluded)`**
  (`search`, `select`, `unselect`, `clear`; podpowiedzi z `spotlight`).
- **`RoomPreviewCubit(rid, rooms, operations, me, permissions)`**: kanał bez członkostwa.
  Stan: `room`, `messages` (od najnowszej, tylko do odczytu), `hasOlder`, `needsJoinCode`,
  `wrongJoinCode`, `joining`, `joined`, `rules`. Metody: `loadOlder`, `join({joinCode})`.
  Po `joined` ekran przechodzi do zwykłego widoku pokoju. Bez `preview-c-room` historia
  jest pusta, a informacje o pokoju są.
- **`PreferencesCubit(preferences)`**: `state.preferences: UserPreferences`,
  `state.status: OwnStatus`, `isSaving`, `failure`. Settery: `setSortBy`, `setGroupByType`,
  `setShowUnread`, `setShowFavorites`, `setViewMode`, `setSidebarDisplayAvatar`,
  `setClockMode`, `setSendOnEnter`, `setDesktopNotifications`, `setPushNotifications`,
  `setEmailNotifications` (tylko `mentions`/`nothing`, jak serwer), `setNewMessageSound`,
  `setNewRoomSound`, `setNotificationsVolume` (0–100), `setMuteFocusedConversations`,
  `setUnreadAlert`, `setAlsoSendThreadToChannel`, `setStatus(presence, text:)`,
  `setStatusText`, `update(Map)`.
- **Lista pokoi**: `groupRooms(entries, RoomListOrder.from(prefs, settings))` daje sekcje
  (`RoomSection.kind`, `rooms`) w kolejności jak w web; `sortRooms` samo sortowanie.
- Format godziny: `UserPreferences.clockMode` (`byServer` → ustawienie
  `Message_TimeFormat`). Enter: `sendOnEnter` (`normal` = Enter wysyła,
  `alternative` = Ctrl/Shift+Enter wysyła, `desktop` = Enter wysyła tylko na desktopie).

### Teksty potrzebne w l10n (pl / en)

| klucz (propozycja) | pl | en |
|---|---|---|
| roomLastOwner | Jesteś ostatnim właścicielem. Wyznacz innego właściciela, zanim opuścisz pokój. | You are the last owner. Set another owner before leaving the room. |
| roomNameTaken | Ta nazwa jest już zajęta | This name is already taken |
| roomNameInvalid | Nazwa zawiera niedozwolone znaki | The name contains invalid characters |
| roomNameChecking | Sprawdzanie nazwy… | Checking name… |
| roomNameAvailable | Nazwa jest wolna | Name is available |
| roomJoinCodeRequired | Ten pokój wymaga hasła | This room requires a password |
| roomJoinCodeInvalid | Nieprawidłowe hasło | Wrong password |
| roomJoin / roomPreviewReadOnly | Dołącz / Podgląd: dołącz, aby pisać | Join / Preview: join to write |
| roomCreateChannel / roomCreateGroup | Nowy kanał / Nowa grupa prywatna | New channel / New private group |
| roomPrivate, roomReadOnly, roomBroadcast, roomEncrypted, roomTopic, roomMembers | Prywatny, Tylko do odczytu, Transmisja, Szyfrowany, Temat, Członkowie | Private, Read only, Broadcast, Encrypted, Topic, Members |
| roomFavorite / roomUnfavorite | Dodaj do ulubionych / Usuń z ulubionych | Favorite / Unfavorite |
| roomHide / roomLeave / roomMarkRead / roomMarkUnread | Ukryj / Opuść / Oznacz jako przeczytany / Oznacz jako nieprzeczytany | Hide / Leave / Mark as read / Mark as unread |
| roomDescription, roomAnnouncement, roomJoinCode | Opis, Ogłoszenie, Hasło | Description, Announcement, Password |
| memberSetOwner / memberRemoveOwner | Ustaw jako właściciela / Odbierz rolę właściciela | Set as owner / Remove as owner |
| memberSetModerator / memberRemoveModerator | Ustaw jako moderatora / Odbierz rolę moderatora | Set as moderator / Remove as moderator |
| memberSetLeader / memberRemoveLeader | Ustaw jako lidera / Odbierz rolę lidera | Set as leader / Remove as leader |
| memberRemove / memberAdd | Usuń z pokoju / Dodaj członków | Remove from room / Add members |
| membersOnline / membersAll | Online / Wszyscy | Online / All |
| filesAll, filesImages, filesVideos, filesAudio, filesTexts, filesFiles | Wszystkie, Obrazy, Wideo, Audio, Teksty, Pliki | All, Images, Videos, Audio, Texts, Files |
| sectionUnread, sectionFavorites, sectionTeams, sectionDiscussions, sectionChannels, sectionDirect, sectionConversations | Nieprzeczytane, Ulubione, Zespoły, Dyskusje, Kanały, Wiadomości bezpośrednie, Rozmowy | Unread, Favorites, Teams, Discussions, Channels, Direct messages, Conversations |
| prefSortActivity / prefSortAlphabetical | Według aktywności / Alfabetycznie | By activity / Alphabetical |
| prefGroupByType, prefShowUnread, prefShowFavorites | Grupuj według typu, Osobno nieprzeczytane, Osobno ulubione | Group by type, Unread on top, Group favorites |
| prefClockServer / prefClock12 / prefClock24 | Jak na serwerze / 12-godzinny / 24-godzinny | Server default / 12-hour / 24-hour |
| prefEnterSends / prefCtrlEnterSends / prefEnterDesktop | Enter wysyła / Ctrl+Enter wysyła / Enter wysyła na komputerze | Enter sends / Ctrl+Enter sends / Enter sends on desktop |
| notifDefault, notifAll, notifMentions, notifNothing | Domyślnie, Wszystkie, Wzmianki, Nic | Default, All messages, Mentions, Nothing |
| notifMute, notifMuteGroupMentions, notifHideUnread, notifHideMentions, notifSound | Wycisz pokój, Wycisz @all i @here, Ukryj licznik nieprzeczytanych, Ukryj licznik wzmianek, Dźwięk | Mute room, Mute @all and @here, Hide unread counter, Hide mention counter, Sound |
| statusOnline, statusAway, statusBusy, statusOffline, statusText | Dostępny, Zaraz wracam, Zajęty, Niewidoczny, Opis statusu | Online, Away, Busy, Invisible, Status message |

## Testy

- `tool/check.sh --live` (format, analyze `--fatal-infos`, testy wszystkich pakietów
  łącznie z tagiem `live` na serwerze testowym): **wszystkie kroki OK**
  (flutchat 14 s, rc_core 1 s, rc_data 105 s, rc_realtime 3 s, rc_rest 3 s, rc_ui 13 s).
- Nowe testy jednostkowe: rc_core 17 (`room_admin_test`, `preferences_test`), rc_rest
  `rooms_api_test` (żądania, kody błędów, `status[]`, DM), rc_data 33
  (`room_operations_test` 23, `preferences_test` 10), aplikacja 96 (reguły 26, kolejność
  listy 16 tabelarycznie, `RoomInfoCubit` 9, `RoomMembersCubit` 7, `RoomFilesCubit` 3,
  `CreateRoomCubit` 10, `checkRoomName` 12 tabelarycznie, `RoomPreviewCubit` 6,
  `UserPickerCubit` 3, `PreferencesCubit` 4).
- Nowe testy live: `packages/rc_rest/test/rooms_live_test.dart` (9: tworzenie,
  `nameExists`, zła i zajęta nazwa, grupa z broadcast, członkowie z filtrem, `status[]`
  i stronami, role, ustawienia i odmowa dla nie-właściciela, ukryj/otwórz/ulubiony,
  powiadomienia, wyrzucenie, podgląd i dołączenie z hasłem, pliki z rodzajem i nazwą,
  ostatni właściciel) i `packages/rc_data/test/rooms_live_test.dart` (4, przez
  `SyncedAccount` z DDP: preferencje i opis statusu zmienione z innego urządzenia na żywo,
  operacje z listy, powiadomienia, ostatni właściciel z wycofaniem, podgląd i dołączenie
  z hasłem). Pokoje usuwane w `tearDownAll` także po błędzie; po przebiegu sprawdziłem, że
  żadne `f4-pokoje-*` nie zostały.
- Mutacja: bez warunku `onlyIfUpdatedAt` pada test „nowsze zdarzenie z innego urządzenia
  wygrywa z odpowiedzią”.

## Decyzje

- **Osobne kontrakty** `RoomOperations` i `PreferencesRepository` zamiast rozszerzania
  `AccountRepository`/`RoomRepository`: atrapy w `test/helpers/fakes.dart` (spoza zakresu)
  nadal się kompilują.
- **Nakładka zamiast zapisu z góry**: zmiana optymistyczna nie trafia do bazy przed
  odpowiedzią, więc błąd nie zostawia śladu, a zdarzenie z serwera nie jest nadpisywane.
  Skutek uboczny: przy niezwiązanym zdarzeniu subskrypcji w trakcie operacji odpowiedź nie
  jest zapisywana, a stan końcowy przychodzi zdarzeniem `subscriptions-changed` (możliwe
  krótkie mignięcie).
- `hide` już ukrytego pokoju (`error-room-already-hidden`) i role „już ma”/„nie ma” są
  traktowane jako sukces: stan docelowy jest osiągnięty.
- Podgląd kanału nie zapisuje nic do bazy i nie subskrybuje zdarzeń (historia na żądanie).
- Status: `OwnStatus.presence` to efektywny `status` z `/me`, nie `statusDefault`.
- E-mail per pokój i w preferencjach: tylko `mentions`/`nothing` (serwer nie ma `all`).
- Preferencje w `server_cache` (rodzaj `user`), żeby po restarcie bez sieci były od razu.
- Nazwa pokoju: wzorzec serwera kotwiczony `^…$`, bez flagi unicode jak w serwerze; zły
  wzorzec w ustawieniach → domyślny `[0-9a-zA-Z-_.]+`. Wynik `nameExists` jest tylko
  podpowiedzią: przy błędzie sieci (`unknown`) tworzenie jest dozwolone, serwer i tak sprawdzi.
- Nowy pokój domyślnie jako grupa prywatna (jak web); bez `create-p` formularz przełącza się
  na kanał.

### Zmiany na kontach testowych (nie dane seed, ale do wiadomości)

- **alice**: test live zapisuje i przywraca `sidebarSortby` i `sidebarGroupByType`. Serwer
  nie pozwala usunąć klucza (null odrzucany), więc po teście są zapisane jawnie z wartościami
  sprzed testu (`activity`, `true`, czyli jak domyślne). Opis statusu wraca do poprzedniego
  (pusty), `statusDefault` = `online`.
- **carol** (sondy curl): `sidebarSortby`/`sendOnEnter` przywrócone na `activity`/`normal`
  (zapisane jawnie, efekt jak domyślny); `statusDefault` `online`, `statusText` pusty.
- DM alice–bob (`im.create`) otwarty podczas sond; istniał już wcześniej.

## Czego nie zrobiono

- Archiwizacja i usuwanie pokoju: reguły są (`canArchive`, `canDelete`), metod REST nie
  dodałem (testy usuwają pokoje bezpośrednim `rooms.delete`).
- Własne dźwięki serwera (`custom-sounds.list`): preferencje przyjmują id dźwięku, ale
  listy dźwięków nie ma.
- Zespoły (tworzenie, członkowie zespołu) i szyfrowanie E2E: flaga `encrypted` jest
  przekazywana, ale nie testowana na serwerze (E2E wyłączone).
- Podgląd kanału nie odświeża się na żywo (nie ma subskrypcji `stream-room-messages` bez
  członkostwa).
- Ekrany i teksty l10n (poza zakresem; lista tekstów wyżej).
