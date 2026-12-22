# Raport f2-teksty: napisy rozmowy, wiadomości systemowe i szukanie rozmówców

Gałąź `pc2/f2-teksty`. Zmiany tylko w nowych katalogach `lib/src/room/text/`, `lib/src/directory/`,
`test/room/text/`, `test/directory/`, na końcu `lib/l10n/app_pl.arb` i `app_en.arb` (same dopiski, 121 kluczy) oraz
w plikach wygenerowanych z nich przez `flutter gen-l10n` (`lib/l10n/generated/*`, są w repozytorium). Bez nowych
zależności, bez zmian w ekranach, trasach, `lib/src/session` i `packages/`.

**Uwaga przy scalaniu:** jeśli inne zadanie też dopisało klucze do ARB, po złączeniu ARB trzeba uruchomić
`flutter gen-l10n`, a nie scalać ręcznie plików `generated/`.

## Co zrobione

| Plik | Zawartość |
|---|---|
| `lib/src/room/text/system_messages.dart` | `systemMessageText`, `systemMessageTypes`, `roleName`, `authorName` |
| `lib/src/room/text/moment_format.dart` | `MomentFormat`: wzorzec moment.js z serwera → formatter `intl` |
| `lib/src/room/text/date_texts.dart` | `MessageDateFormats`, `messageTimeText`, `messageDateText`, `daySeparatorText`, `roomListTimeText`, `editedText` |
| `lib/src/room/text/room_texts.dart` | `typingText`, `writeBlockText`, `roomActionFailureText`, `messageFailureReason` |
| `lib/src/room/text/message_texts.dart` | `lastMessagePreview`, `messagePreview`, `messagePlainText`, `timestampText`, `messageSemanticsLabel` |
| `lib/src/room/text/texts.dart` | eksport wszystkich powyższych |
| `lib/src/directory/directory_search_cubit.dart` | `DirectorySearchCubit`, `DirectorySearchState`, `DirectorySearchStatus`, `OpenDirectResult` (`OpenDirectDone`, `OpenDirectFailed`, `OpenDirectIgnored`) |
| `lib/src/directory/directory_texts.dart` | `directoryStatusText`, `directorySelectionText`, `directoryLimitText`, `directorySearchFailureText`, `directoryOpenFailureText` |

## Publiczne funkcje dla autora ekranu

Wszystkie napisy to czyste funkcje `(AppLocalizations l10n, dane, {opcje}) → String`. Jeden import:
`package:flutchat/src/room/text/texts.dart`. Czas: `now` z `RoomClock.now()`, strefa `toLocal` ta sama, którą
dostaje `RoomCubit` (domyślnie `deviceLocalTime`). Ustawienia serwera: `MessageDateFormats.fromSettings(settings)`
i `settings.useRealName`.

### Oś rozmowy

| Element osi / miejsce | Wywołanie | Przykład (pl) |
|---|---|---|
| `SystemMessageItem` | `systemMessageText(l10n, m, useRealName:)` | „jan dodaje anna”, „Wiadomość usunięta” |
| `DaySeparator(day)` | `daySeparatorText(l10n, day, now:, toLocal:, formats:)` | „Dzisiaj”, „Wczoraj”, „20 grudnia 2026” |
| godzina przy wiadomości | `messageTimeText(l10n, m.ts, formats:, toLocal:)` | „14:05” |
| znacznik „edytowano” | `l10n.messageEdited` | „edytowano” |
| podpowiedź do znacznika | `editedText(l10n, m, now:, toLocal:, formats:, useRealName:)` → `String?` | „Edytowano wczoraj o 14:05 przez anna” |
| autor w nagłówku | `authorName(m, useRealName:)` | alias, nazwisko albo login |
| pasek „pisze…” | `typingText(l10n, state.typing)` → `String?` | „anna i jan piszą…”, „a, b i jeszcze 5 osób piszą…” |
| zamiast pola wiadomości | `writeBlockText(l10n, state.writeBlock!)` | „Wyciszono Cię w tym pokoju.” |
| `RoomCubit.failures` (snackbar) | `roomActionFailureText(l10n, failure)` | „Nie udało się usunąć wiadomości. Brak uprawnień do tej operacji.” |
| etykieta `Semantics` wiadomości | `messageSemanticsLabel(l10n, m, useRealName:, toLocal:, formats:)` | „anna, 14:05. Cześć. Reakcje: thumbsup: 2 osoby. Edytowano. Nie wysłano.” |
| `<t:…>` w treści | `timestampText(l10n, mdTimestamp, toLocal:)` | „00:13” |

### Lista pokoi

- `lastMessagePreview(l10n, entry, myUserId: session.userId, useRealName:, toLocal:)`: „Brak wiadomości”, tekst
  systemowy, „Wiadomość usunięta”, „Ty: …”, „anna: …”, „anna: Wysłano załącznik”, „Zaszyfrowana wiadomość”. Treść
  przez `plainText(messageBlocks(m))` z `rc_core` (bez składni, spoilery jako `•••`, jeden wiersz). W rozmowie jeden
  na jeden cudza wiadomość jest bez autora, w grupowej (więcej niż 2 `uids`) z autorem. `messagePreview` robi to
  samo dla samej wiadomości.
- `roomListTimeText(l10n, entry.activityAt, now:, toLocal:)`: dziś godzina, „Wczoraj”, w ostatnim tygodniu nazwa dnia
  („Niedziela”), dalej krótka data („15.12.2026”). Formaty języka, jak `formatDate` w aplikacji mobilnej.

### Szukanie rozmówców i pokoi (`DirectorySearchCubit`)

```dart
final search = DirectorySearchCubit(
  account: account.data, rest: account.api, me: account.session.me,
  // clock:, debounce: (300 ms), peopleOnly: (false)
);
search.search(text);          // przy każdej zmianie pola
await search.retry();         // przycisk przy błędzie
search.toggle(user) / select(user) / deselect(userId);   // select → false przy limicie albo dla siebie
final result = await search.openWith(user);   // dotknięcie osoby: rozmowa jeden na jeden
final result = await search.openSelected();   // przycisk „Rozpocznij rozmowę” w trybie wyboru
switch (result) {
  case OpenDirectDone(:final rid): context.go(...rid...);
  case OpenDirectFailed(:final failure): snackbar(directoryOpenFailureText(l10n, failure, maxSelected: state.maxSelected));
  case OpenDirectIgnored(): break;   // drugie naciśnięcie w trakcie albo nikogo nie wybrano
}
```

Stan `DirectorySearchState`:
- `status`: `idle` (puste pole), `searching`, `ready`, `failed` (+ `failure`).
- Sekcje: `myRooms` (`RoomEntry`, lokalne, od razu), `people` (`UserRef`), `channels` (`Room` spoza mojej listy).
  Nagłówki: `l10n.directorySectionMyRooms`, `directorySectionPeople`, `directorySectionChannels`.
- `selected`, `maxSelected`, `canSelectMore`, `isSelected(id)`, `opening` (wyłączyć przyciski), `useRealName`,
  `titleOf(entry)`, `nameOf(user)`, `hasResults`, `noResults`.
- Teksty: `directoryStatusText(l10n, state)` (null = pokaż wyniki), `directorySelectionText` („Wybrano 3 osoby”),
  `directoryLimitText` („…najwyżej 7 osób.”), `l10n.directorySearchHint`, `l10n.directoryStartConversation`.

Ekran wyboru osób do rozmowy grupowej tworzy osobny cubit z `peopleOnly: true`.

## Zachowanie i decyzje

1. **Brzmienie wiadomości systemowych.** Teksty z tłumaczeń serwera 9.1.2 (`/i18n/pl.json`, `/i18n/en.json`) i rejestracji
   typów (`@rocket.chat/message-types/src/registrations/*.ts` z kontenera serwera). Polski oryginał używa form męskich
   („dołączył”, „zmienił”), więc użyłem czasu teraźniejszego, który nie zależy od płci: „jan dołącza do kanału”,
   „jan zmienia nazwę pokoju na …”, „Wyciszono Cię w tym pokoju”. Tam, gdzie polski oryginał miał błąd albo go nie
   było („ustaw {username} jako {role}”, brak `User_added_to`), tekst napisałem sam. Angielski jak oryginał z autorem
   na początku.
2. **Autor w tekście.** Oryginał (web) pokazuje autora obok tekstu; funkcja zwraca całe zdanie z autorem, więc ekran
   nie musi go składać. Autor: `alias`, a dalej nazwisko przy `UI_Use_Real_Name` albo login. Osoba, której zdarzenie
   dotyczy (`msg` w `au`, `ru`, `user-muted`…), jest w danych tylko jako login i tak zostaje.
3. **Komplet typów:** wszystkie z rejestracji serwera (wspólne, E2EE, wideokonferencja, livechat, omnichannel),
   `discussion-created`, `e2e` i dawne `new-moderator`/`owner-removed`/… (pokazywane jak zmiana roli). Typy
   livechat/omnichannel, które potrzebują pól spoza modelu (`transferData`, `navigation`, `priorityData`…), mają tekst
   bez szczegółów („Rozmowa przekazana”). Nieznany typ (np. `mute_unmute`, `command`) daje „Wiadomość systemowa”.
   Pusty temat, opis i ogłoszenie: „(brak)”, jak `(none)` w oryginale. `room_changed_privacy` tłumaczy
   `public`/`private`, inne wartości dają zdanie bez typu.
4. **Formaty dat serwera.** `Message_TimeFormat` (LT) i `Message_DateFormat` (LL) czytane z ustawień; formaty lokalne
   moment.js (`LT`, `LTS`, `L`…`LLLL`, `l`…`llll`) zamieniam na szkielety `intl` w języku interfejsu, a znaczniki
   `YYYY YY MMMM MMM MM M DD Do D dddd ddd dd d HH H hh h mm m ss s A a` i `[tekst]` formatuję sam. Jak moment.js:
   `MMMM` przy dniu miesiąca jest w dopełniaczu („22 grudnia”), bez dnia w mianowniku („grudzień 2026”). Wzorzec z
   nieznanym znacznikiem, bez znaczników albo z niedomkniętym nawiasem jest odrzucany w całości → format języka.
   Formatery są buforowane (do 32 wzorców).
5. **Separator dnia**: „Dzisiaj”, „Wczoraj”, dalej `Message_DateFormat` (bez nazwy dnia tygodnia, jak web). Dni
   liczone na datach kalendarzowych w strefie `toLocal`, więc zmiana czasu letniego nie przesuwa granicy.
6. **Czas na liście pokoi** jak `formatDate` w mobile (`calendar`: `LT` / „Wczoraj” / `dddd` / `L`), z formatami
   języka, nie serwera. Nazwę dnia piszę wielką literą, żeby pasowała do „Wczoraj” (moment.js po polsku daje małą).
   Czas z przyszłości (rozjechany zegar) inny niż dziś daje datę.
7. **„X pisze…”**: 1, 2 i 3 osoby imiennie, od 4 dwie pierwsze i „jeszcze N osoby/osób”.
8. **Błędy operacji**: zdanie „co się nie udało” + powód. Kody `error-message-size-exceeded`,
   `error-message-editing-blocked`, `error-message-deleting-blocked`, `error-action-not-allowed` mają własny powód,
   reszta przez `failureMessage`.
9. **Opis dla czytnika ekranu**: zdania „autor, godzina. treść. załączniki. odpowiedzi w wątku. reakcje. Edytowano.
   Wysyłanie/Nie wysłano.” Reakcja czytana jako nazwa kodu bez dwukropków i podkreśleń („white check mark: 1 osoba”).
   Dzień jest w osobnym elemencie osi (separator), więc tu tylko godzina.
10. **Szukanie**: lokalne trafienia (tytuł, `name`, `fname`, bez wielkości liter i polskich znaków, `searchKey`) są w
    stanie od razu; `spotlight` po 300 ms od ostatniej zmiany. Każde zapytanie ma numer; odpowiedź i błąd ze starszym
    numerem, po wyczyszczeniu pola albo po zamknięciu są odrzucane. W czasie nowego wyszukiwania widać poprzednie
    wyniki serwera (lista nie miga przy każdej literze). `retry` pyta od razu.
11. **Bez powtórzeń**: osoby bez siebie (po id i loginie), bez osób bez loginu, bez powtórzeń id i bez osób, których
    rozmowa jeden na jeden już jest w „moich pokojach” wśród trafień (jak `search.ts` w mobile). Kanały bez pokoi z
    lokalnej listy, bez rozmów bezpośrednich i bez powtórzeń. Przedrostek `@` zawęża lokalne trafienia do rozmów,
    `#` do pokoi (serwer robi to samo).
12. **Limit rozmowy grupowej**: klucz na serwerze to `DirectMesssage_maxUsers` (literówka oryginalna, sprawdzone przez
    `settings.public`; wartość 8). Serwer liczy go razem z tworzącym (`createDirectMessage`: `targets + 1 > maxUsers`),
    więc `maxSelected = max(1, maxUsers − 1)`, domyślnie 7. Kod `error-direct-message-max-user-exceeded` z serwera daje
    tekst limitu.
13. **Podwójne naciśnięcie**: flaga ustawiana przed pierwszym `await`; drugie wywołanie w trakcie (także
    `openWith` innej osoby) zwraca `OpenDirectIgnored` bez wywołania repozytorium. Wybór osób zostaje przy zmianie
    zapytania.

## Testy

| Plik | Testy | Co sprawdza |
|---|---|---|
| `test/room/text/system_messages_test.dart` | 168 | tabela: każdy typ (i nieznane) × pl/en × 5 argumentów × nazwisko × 4 role — tekst niepusty, bez `{`, `}`, `$`, `null`, bez kodu typu, znane ≠ „Wiadomość systemowa”; różne typy dają różne teksty; 25 plików `sys-*` z serwera z dokładnym tekstem; `UI_Use_Real_Name`, `rm`, nieznany typ, role, „(brak)”, prywatność, ABAC z odmianą, alias |
| `test/room/text/date_texts_test.dart` | 22 | formaty moment.js w obu językach, dopełniacz/mianownik miesiąca, 12 h, nieznany format; godzina w UTC+2 i UTC−5; separator dnia na granicach dni w strefach UTC, UTC+2, UTC−5 i na przełomie roku; czas na liście pokoi; „edytowano” z datą i edytującym |
| `test/room/text/room_texts_test.dart` | 7 | „pisze…” dla 1–3 i wielu osób z odmianą (2, 4, 5, 12, 14, 22, 25), powody blokady, błędy operacji i kody serwera |
| `test/room/text/message_texts_test.dart` | 14 | podgląd (brak, kanał, „Ty:”, DM 1:1 i grupowy, załącznik, systemowa, usunięta, E2E, bez `md`, spoiler, `<t:…>` w UTC+2, alias), opis dla czytnika ekranu |
| `test/directory/directory_search_cubit_test.dart` | 31 | opóźnienie, jedno zapytanie przy szybkim pisaniu, 5 wyścigów (spóźniona odpowiedź, kolejność, po wyczyszczeniu, spóźniony błąd, stare wyniki w trakcie), błąd i ponowienie, sekcje bez powtórzeń, `@`/`#`, polskie znaki, zmiany listy pokoi, tryb osób, limit, wybór, otwieranie, podwójne naciśnięcie, błąd otwierania, zamknięcie |
| `test/directory/directory_texts_test.dart` | 5 | teksty stanów, odmiana „Wybrano N osób”, limit, błąd otwierania |

Kontrola mutacjami (ręcznie, cofnięte): bez sprawdzania numeru zapytania padają 4 testy wyścigów; bez blokady
otwierania pada test podwójnego naciśnięcia; bez pomijania osób z istniejącą rozmową padają 2 testy sekcji.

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

Serwer testowy: tylko odczyt (`/i18n/*.json`, `settings.public`, kod w kontenerze) i dwa wywołania `spotlight` na
koncie administratora, żeby sprawdzić kształt odpowiedzi; sesję potem wylogowałem. Nic nie zmieniałem.

## Braki kontraktu (`rc_core`, do osobnego zadania)

- `Message` nie ma pola `role`, choć serwer je wysyła w `subscription-role-added/removed` (fixture
  `sys-subscription-role-added.json`: `"role": "moderator"`). Dlatego `systemMessageText` ma parametr `role:`; bez
  niego tekst brzmi „jan nadaje nową rolę: anna”. Po dodaniu pola wystarczy przekazać `role: m.role`.
- `Message` nie ma `comment`, `transferData`, `navigation`, `priorityData`, `slaData`: teksty livechat/omnichannel są
  bez szczegółów.
- `spotlight` zwraca `UserRef` bez `status` i `outside`, więc na liście osób nie ma obecności ani znacznika „spoza
  moich rozmów”.
- Brak nazwisk osób, których dotyczy wiadomość systemowa (w `msg` jest tylko login); żeby pokazać nazwiska przy
  `UI_Use_Real_Name`, potrzebny byłby słownik użytkowników.

## Czego nie zrobiono

- Ekrany (lista wyników, wybór osób, użycie napisów na osi i liście pokoi): zakres to tylko logika i napisy.
  Aplikacji nie uruchamiałem, bo nie ma ekranu, który by z tego korzystał.
- Brak testu na żywym serwerze dla `DirectorySearchCubit`; `spotlight` i `im.create` są pokryte w `rc_rest`/`rc_data`.
- `Do` (liczebnik porządkowy) poza angielskim zawsze z kropką („22.”); inne języki niż pl/en nie są obsługiwane.
- Czas względny (`<t:…:R>`) w podglądzie pokazuję jako datę i godzinę, nie „2 godziny temu”.
