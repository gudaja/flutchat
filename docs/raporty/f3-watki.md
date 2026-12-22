# Raport f3-watki

Gałąź `pc2/f3-watki`. Wątki, dyskusje, operacje na wiadomościach (przypinanie, gwiazdki,
nieprzeczytane od wiadomości, zgłoszenie), listy (przypięte, z gwiazdką, wzmianki, wątki),
wyszukiwanie w pokoju, permalinki z cytatem i przekazaniem, skok do wiadomości spoza
pobranej historii. Bez ekranów, `lib/src/app/**`, `lib/l10n/**` i `rc_ui`.

## Co zrobione

### Kontrakt i REST (`rc_core`, `rc_rest`)

- `Subscription`: `tunreadUser` → `unreadThreadMentions`, `tunreadGroup` →
  `unreadThreadGroupMentions`; `RoomEntry.isThreadUnread`, `isThreadMentioned`.
- Nowe kontrakty: `contracts/threads.dart` (`ThreadRepository`, `ThreadSnapshot`,
  `ThreadFilter`, `MessagePage`, `ThreadChanges`) i `contracts/message_operations.dart`
  (`MessageOperations`, `MessageWindow`, `MessageWindowSnapshot`). Celowo osobno od
  `MessageRepository`/`AccountRepository`, żeby nie łamać atrap w `test/room/**`.
- `RcRestApi`, osobny blok na końcu interfejsu i `DioRestApi` (f3-pliki dopisuje swój):
  `threadMessages` (`chat.getThreadMessages`, `sort={"ts":-1}`), `threadChanges`
  (`chat.syncThreadMessages`), `threads` (`chat.getThreadsList`; filtr `all` = bez `type`,
  bo serwer odrzuca `type=all`), `readThread`, `followThread`, `pinMessage`, `starMessage`,
  `markUnreadFrom` (`subscriptions.unread` z `firstUnreadMessage`; własna wiadomość →
  `RcForbiddenException` `error-action-not-allowed`), `reportMessage`,
  `pinnedMessages`/`starredMessages`/`mentionedMessages`, `searchMessages` (`chat.search`,
  bez `total`), `createDiscussion` (`rooms.createDiscussion`). Zachowanie serwera opisane
  w dokumentacji metod.

### Dane (`rc_data`)

- **Oś pokoju jest ciągła.** Ma jawną dolną granicę `(ts, _id)` (`SyncMarks`, klucz
  `low:<rid>|<_id>`). Wiadomości starsze niż granica (rodzic wątku pobrany dla wątku,
  stara wiadomość z okna skoku, spóźnione zdarzenie) leżą w bazie, ale nie ma ich na osi,
  póki `loadOlder` nie dojdzie do nich bez luki. Strona historii „zastępuje swój zakres”:
  znane wiadomości z jej przedziału, których na niej nie ma, są zapominane.
- **Wątki** (`SyncedThreadRepository`, `SyncedAccount.threads`): okno wątku z granicą
  (`thread:<rid>:<tmid>|<_id>`; `(0,'')` = wątek kompletny) i znacznikiem zmian
  (`tsync:<rid>:<tmid>`). Pierwsze otwarcie: najnowsza strona `getThreadMessages`; ponowne
  otwarcie i ponowne połączenie: `syncThreadMessages` od znacznika (z zakładką); starsze
  strony zachodzą na okno i cofają się, gdy usunięcia przesunęły offset. Odpowiedzi na
  żywo idą ze strumienia pokoju. Odpowiedź, która przyszła przed otwarciem wątku, jest w
  bazie, ale okno pokazuje ją dopiero razem z resztą (bez luki i bez powtórki).
  `markThreadRead` i `setFollowing` zmieniają stan lokalnie od razu (`tunread*`,
  `replies`), potem przychodzi wersja serwera. Pobranie pokoju od nowa czyści okna wątków.
- **Operacje** (`SyncedMessageOperations`, `SyncedAccount.operations`): pin/star z
  natychmiastową zmianą lokalną, nieprzeczytane od wiadomości (alert i `ls` = ts − 1 ms jak
  serwer), zgłoszenie, dyskusja (pokój od razu w bazie + odświeżenie listy), `findMessage`
  (baza, potem `chat.getMessage`), `openWindow`.
- **Skok do wiadomości:** osobne okno (`MessageWindow`) w pamięci, a nie znacznik luki na
  osi. Okno to `rooms.history` z `aroundId`, strony `older`/`newer`, edycje i usunięcia na
  żywo; gdy okno dojdzie do osi, łączy się z nią (`joined`), a oś przejmuje jego granicę.
  Cel już na osi → od razu `joined` bez zapytań. Wybór: oś zostaje prosta (zawsze ciągła),
  ekran pokazuje albo oś, albo okno.
- Poprawki znalezione przez rozszerzony test losowy:
  - usunięcie rodzica wątku: serwer zostawia go jako `t: rm` (sprawdzone na żywo), więc po
    `chat.delete` klient pyta `chat.getMessage` zamiast stawiać nagrobek (przy błędzie
    czeka na zdarzenie lub synchronizację);
  - płot po pobraniu pokoju od nowa obejmuje odpowiedzi w wątkach (wcześniej spóźnione
    zdarzenie wskrzeszało odpowiedź usuniętą w luce); wersję z tego samego ms co płot
    rozstrzyga `chat.getMessage` (wcześniej nowa wiadomość z tym ms ginęła).
- Bez migracji bazy (klucze `SyncMarks`), żeby nie kolidować z f3-pliki.

### Aplikacja

- `lib/src/permissions/room_rules.dart`: `MessageEditSettings` +
  `allowPinning`/`allowStarring`/`threadsEnabled`/`discussionEnabled`
  (`Message_AllowPinning`, `Message_AllowStarring`, `Threads_enabled`,
  `Discussion_enabled`); `MessagePermissionIds` (`pin-message`, `start-discussion`,
  `start-discussion-other-user`; w tym pliku, bo `permissions.dart` jest poza zakresem);
  `RoomRules.canPin`, `canStar`, `canMarkUnread`, `canReport`, `canReplyInThread`,
  `canStartDiscussion`, `canStartDiscussionFrom`, `canQuote`.
- `lib/src/room/timeline.dart`: `buildTimeline(..., inThread: true)` grupuje odpowiedzi.
- `lib/src/room/composer_cubit.dart`: interfejs `ComposerTarget` (implementują go
  `RoomCubit` i `ThreadCubit`), szkic na klucz `draftKey(rid, threadId)`,
  `setShowInChannel` (`tshow`, tylko w wątku), `addQuote`/`removeQuote`, „pisze…” z
  `threadId`. Zmiany w `RoomCubit` tylko po to, żeby był `ComposerTarget`.
- `lib/src/thread/thread_cubit.dart` — `ThreadCubit`.
- `lib/src/message_lists/message_links.dart` — `MessageLinks`, `MessageLink`, `quoteText`.
- `lib/src/message_lists/message_list_cubit.dart` — `MessageListCubit`,
  `DiscussionTileData`.

## Przewodnik dla autora ekranów

Złożenie: `SyncedAccount` ma `threads` (`ThreadRepository`) i `operations`
(`MessageOperations`); `Account.data` jest typu `AccountRepository`, więc składanie konta
(`lib/src/app/**`, `lib/src/session/account.dart`, poza moim zakresem) musi je udostępnić,
np. polami `Account.threads`/`Account.operations` albo rzutowaniem na `SyncedAccount`.

- **`ThreadCubit(account, threads, realtime, session, rid, threadId, permissions?)`** —
  otwiera wątek przy utworzeniu, zamyka w `close`. Stan `ThreadState`: `status`
  (`loading`/`ready`/`unavailable`/`failed`), `parent`, `items` (od najnowszej, jak
  `RoomState.items`), `history` + `loadOlder()`, `typing`, `busy`, `following` +
  `setFollowing(following:)` (błąd w `followFailures`), `unread`/`mentioned`,
  `rules`. `setVisibility(onTop, appActive, atBottom)` jak w pokoju — oznacza wątek jako
  przeczytany. Operacje: `retry`, `discard`, `delete`, `toggleReaction`, `edit`,
  `actionsFor`; błędy w `failures` (`RoomActionFailure`).
- **Pole wiadomości wątku:** `ComposerCubit(room: threadCubit, ...)` — wszystko jak w
  pokoju, plus `state.showInChannel`/`setShowInChannel` (przełącznik „Pokaż też na
  kanale”).
- **Cytat:** `links.permalink(room, message)` → `composer.addQuote(link)`; `state.quotes`
  pokazać nad polem z możliwością `removeQuote`. Wysyłka sama doklei `[ ](link)`.
- **Przekazanie:** `messages.send(innyRid, links.forward(link, comment: ...))`.
- **Kopiuj link:** `links.permalink(room, message)`. `MessageLinks.fromSettings(settings,
  session.baseUrl)` — link musi iść z `Site_Url`, inaczej serwer nie robi z niego cytatu.
  `links.parse(url)` rozpoznaje link do wiadomości (do nawigacji po dotknięciu).
- **Menu wiadomości:** widoczność pozycji z `RoomRules` (`state.rules`): przypnij/odepnij
  (`canPin`, `message.pinned`), gwiazdka (`canStar`, `message.starred` zawiera mnie),
  nieprzeczytane od tej (`canMarkUnread`), zgłoś (`canReport`), odpowiedz w wątku
  (`canReplyInThread`), nowa dyskusja (`canStartDiscussionFrom`), cytuj/przekaż/kopiuj link
  (`canQuote`). Wykonanie: `operations.setPinned/setStarred/markUnreadFrom/report/
  createDiscussion` (rzucają `RcException`, stan lokalny zmienia się od razu).
- **Listy:** `MessageListCubit(rest, rid, kind)` z `MessageListKind.pinned/starred/
  mentions/search/threads`: `refresh()`, `loadMore()`, `search(text)` (z opóźnieniem),
  `setFilter(ThreadFilter)` (wątki), `replace(message, remove:)` po operacji. Nieprzeczytany
  wątek na liście: `RoomEntry.isThreadUnread(parent.id)`; obserwowany:
  `parent.threadParticipants.contains(me.id)`.
- **Skok do wiadomości:** `operations.openWindow(rid, id)` → `MessageWindow`: `watch()`
  (`MessageWindowSnapshot`: wiadomości od najnowszej, `hasOlder`, `hasNewer`, `joined`),
  `loadOlder()`, `loadNewer()`, `close()`. Gdy `joined`, pokazać zwykłą oś i przewinąć do
  celu (jest na osi). Wiadomość w innym pokoju / nieznana: `operations.findMessage(id)`.
- **Kafelek dyskusji:** `DiscussionTileData.of(message)` (nazwa, `drid`, liczba wiadomości,
  ostatnia wiadomość). Dyskusja w pokoju: `room.parentRoomId`.

### Teksty potrzebne w l10n

Odpowiedz w wątku; Wątek; Wątki; Wszystkie / Obserwowane / Nieprzeczytane (filtr);
Obserwuj / Przestań obserwować; Pokaż też na kanale; {n} odpowiedzi; Załaduj starsze
odpowiedzi; Wiadomość początkowa usunięta / niedostępna; Przypnij / Odepnij; Przypięte;
Dodaj gwiazdkę / Usuń gwiazdkę; Z gwiazdką; Wzmianki; Oznacz jako nieprzeczytane od tej
wiadomości; Zgłoś wiadomość; Powód zgłoszenia; Zgłoszenie wysłane; Cytuj; Przekaż; Kopiuj
link; Link skopiowany; Nowa dyskusja; Nazwa dyskusji; Pierwsza wiadomość (opcjonalnie);
Zaproś użytkowników; Dyskusja: {n} wiadomości, ostatnia {czas}; Szukaj w pokoju; Brak
wyników; Przejdź do najnowszych; Nie znaleziono wiadomości; Brak uprawnień do przypinania.

## Testy

- `tool/check.sh`: wszystkie kroki OK (format, analyze, testy 6 pakietów).
- `tool/check.sh --live` (serwer testowy, `RC_URL=http://127.0.0.1:3000`): wszystkie kroki
  OK, rc_data 82,7 s.
- Nowe testy: `rc_rest` 23 jednostkowe + 6 live; `rc_data`: `threads_test` (16),
  `window_test` (11), `operations_test` (7), nowe przypadki w `sync_test` (płot), test
  losowy rozszerzony o wątki (200 ziaren w bramce; dodatkowo sprawdziłem ręcznie ziarna
  201–1000 — przechodzą), 3 scenariusze live (wątek z przerwą i `tunread`, okno skoku,
  operacje i dyskusja); aplikacja: `test/thread` (15), `test/message_lists` (26).
- Każda zmiana zachowania ma test, który bez niej pada; sprawdzone mutacjami (filtr osi,
  okno wątku, remis na płocie, płot dla odpowiedzi, usuwanie rodzica, grupowanie w wątku,
  `tmid` w polu wiadomości).
- Testy live sprzątają: grupy `f2-sync-*`/`f3-watki-rest-*` usuwane (z dyskusjami); po
  przebiegu brak pozostałości u alice i boba.
- W jednym pełnym przebiegu `live_test.dart` padł raz istniejący scenariusz „watchRoom
  ponad limit subskrypcji” (zależy od stanu limitu serwera po wcześniejszych testach);
  osobno i w `check.sh --live` przechodzi.

## Decyzje

- Skok do wiadomości: osobne okno w pamięci zamiast znacznika luki na osi (opis wyżej).
- Granice i znaczniki w `SyncMarks` zamiast nowej tabeli — bez migracji schematu.
- Wątki bez okna nie pokazują odpowiedzi, choćby były w bazie (np. przyszły na żywo):
  inaczej pierwsze otwarcie mogłoby pokazać jedną odpowiedź nad luką.
- Test losowy: każde żądanie przesuwa zegar atrapy serwera o 1 ms. Bez tego zmiana mogła
  dostać ms grupy, którą próg synchronizacji już pominął po pobraniu pokoju od nowa — na
  prawdziwym serwerze między synchronizacją, resetem i pobraniem mija kilka ms. Remis z
  płotem w obrębie jednego żądania zostaje w teście i jest obsłużony.
- Lista wątków to `MessageListCubit(kind: threads)`, a nie osobny `ThreadListCubit`: ta
  sama mechanika stron, filtr i wyszukiwanie.
- Cytat: linki z `Site_Url` (serwer robi załącznik tylko dla swojego hosta).

## Czego nie zrobiono

- Złożenie w aplikacji (udostępnienie `threads`/`operations` z konta, trasy, ekrany) —
  poza zakresem plików.
- Osobny cubit okna skoku i menu operacji: ekran używa bezpośrednio `MessageWindow`
  i `RoomRules` + `MessageOperations`.
- Lista wątków i listy przypiętych/gwiazdek nie odświeżają się same ze zdarzeń; ekran woła
  `refresh()`/`replace()` (np. po operacji albo wejściu na listę).
- Brak testu live dla cubitów aplikacji (live są na poziomie `rc_rest` i `rc_data`).
