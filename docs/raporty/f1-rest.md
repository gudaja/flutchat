# Raport f1-rest: klient REST

Gałąź `pc2/f1-rest`. Zmienione pliki wyłącznie w `packages/rc_rest/**` oraz ten raport. Kontraktów `rc_core` nie zmieniałem,
nowych zależności nie dodałem (`dio`, `rc_core`, w testach `test`).

## Co zrobione

Publiczne API (`package:rc_rest/rc_rest.dart`):

| Element | Opis |
|---|---|
| `DioServerApi({Dio? dio})` | `RcServerApi`: `discover`, `publicSettings`, `login`, `sendTwoFactorEmail`, `close()` |
| `DioRestApi(session, {Dio? dio})` | `RcRestApi`: wszystkie metody kontraktu, `close()` |
| `normalizeServerAddress(String)` | adres wpisany przez użytkownika na `Uri` bazowe; rzuca `FormatException` |
| `apiUri`, `serverUri` | składanie adresów z zachowaniem podkatalogu (bez `Uri.resolve`) |
| `userAvatarUrl`, `roomAvatarUrl` | `/avatar/<username>`, `/avatar/room/<rid>` z `format=png`, `size`, `etag`, `rc_uid`, `rc_token` |
| `protectedFileUrl(session, link)` | `/file-upload/...` z `rc_uid`/`rc_token`; token tylko dla adresów tego samego serwera |

Pliki: `lib/src/urls.dart` (adresy), `lib/src/http.dart` (wspólna warstwa żądań i mapowanie błędów),
`lib/src/server_api.dart`, `lib/src/rest_api.dart`.

### Najważniejsze zachowania

- **Adres**: usuwa białe znaki, `\` na `/`, `user:pass@`, zapytanie, fragment i końcowe `/`, ścieżkę (podkatalog) zostawia.
  Bez schematu daje `https://`, dla `localhost` i `127.x.x.x`/`::1` `http://`. Wpisane `http://` zostaje. Samo słowo bez
  kropki (≥ 3 znaki) daje `https://<słowo>.rocket.chat`, jak w oficjalnej aplikacji.
- **discover**: `GET <base>/api/info` (bez `/v1`). Nie-JSON, brak `success:true` albo `version` → `RcNotAServerException`.
  Po przekierowaniu (np. `http` → `https`) przyjmuje adres docelowy. Nazwę serwera bierze z `settings.public?_id=Site_Name`;
  jej brak nie przerywa wykrywania.
- **publicSettings**: wszystkie strony po 100 (`count`/`offset`/`total`); na serwerze testowym 370 ustawień.
- **login**: `POST login {user, password, code?}`. Kod 2FA tylko w polu `code` (nie w nagłówkach `x-2fa-*`).
  `totp-required`/`totp-invalid` → `RcTwoFactorRequiredException` z `method`, `availableMethods`, `invalidCode`,
  `codeSent` (`details.codeGenerated`). Inne 401 → `RcUnauthorizedException`.
- **logout**: `POST logout` (pusta odpowiedź 200 jest obsługiwana), nigdy `users.logout`.
- **history**: `rooms.history` z `showThreadMessages=false`, `count` przycięty do 1…100. Serwer porównuje ostro, więc
  zwracany `older` = `cursor.previous + 1`, a `newer` = `cursor.next − 1` (kolejna strona powtarza wiadomości z granicy).
  Gdy przesunięcie nie dałoby postępu (cała strona ma jeden czas, a grupa jest większa niż `count`), kursor zostaje bez
  przesunięcia, żeby pętla się nie zawiesiła. Null = brak strony w tym kierunku (serwer daje null przy niepełnej stronie).
- **updatedMessages / deletedMessages**: `chat.syncMessages?type=UPDATED|DELETED&next=<ms>&count=` (`next` zawsze
  podany). Zwracany `next` cofnięty o 1 ms z tą samą ochroną przed brakiem postępu; null przy ostatniej stronie.
- **sendMessage**: `chat.sendMessage {message:{_id, rid, msg, tmid?, tshow?}}` (`tshow` tylko z `tmid`). Po
  `RcNetworkException` albo odmowie bez kodu błędu (tak wygląda odmowa dla istniejącego `_id`: „Cannot read properties
  of undefined (reading 'u')”) pyta `chat.getMessage`. Zapisaną wiadomość zwraca tylko, gdy `u._id` to my i `rid` się
  zgadza; w przeciwnym razie (także gdy sprawdzenie się nie uda) rzuca pierwotny błąd. Odmowy z kodem (np.
  `error-message-size-exceeded`) i 401/403/429 nie są sprawdzane.
- **message**: `chat.getMessage`; 400 `{"success":false}` bez kodu → null.
- **createDirectMessage**: `im.create {username}` dla jednej osoby, `{usernames:"a,b"}` dla grupy.
- **presence**: `users.presence?ids=a,b` w porcjach po 100; brak w odpowiedzi = `offline`; pusty zbiór bez żądania.
- Pozostałe: `me`, `subscriptions.get`/`rooms.get` z `updatedSince` (ISO UTC), `rooms.info`, `chat.update`,
  `chat.delete`, `chat.react {shouldReact}`, `subscriptions.read {rid, readThreads?}`, `subscriptions.unread {roomId}`,
  `rooms.favorite`, `rooms.hide`, `spotlight`, `permissions.listAll`, `users.setStatus`, `users.setPreferences {data}`.

### Błędy (§12)

Kod błędu: `errorType`, potem `[kod]` na końcu `error`, przy logowaniu samo `error`.

| Sytuacja | Wyjątek |
|---|---|
| wyjątek dio (brak połączenia, timeout, certyfikat, przerwanie) | `RcNetworkException` |
| 502, 503, 504 | `RcNetworkException` (nie wiadomo, czy operacja się wykonała) |
| 429 | `RcRateLimitedException`, `retryAfter`: liczba z komunikatu → `Retry-After` → `X-RateLimit-Reset` względem nagłówka `Date` serwera → 60 s |
| `totp-required` / `totp-invalid` (401 przy logowaniu, 400 gdzie indziej) | `RcTwoFactorRequiredException` |
| 401 | `RcUnauthorizedException` (przy logowaniu `totp-max-attempts` → `RcApiException`) |
| 403 albo kod `error-forbidden`, `error-not-allowed`, `error-not-authorized`, `error-action-not-allowed` (bywa 400) | `RcForbiddenException(code)` |
| inne odmowy, 404 `text/plain`, 200 z `success:false`, odpowiedź nie-JSON lub o złym kształcie | `RcApiException(code, statusCode)` |

Komunikaty zawierają metodę, ścieżkę (bez zapytania), status, kod i tekst serwera. Nie zawierają nagłówków ani ciała
żądania, więc ani tokenu, ani hasła; token nie trafia też do adresów REST (sprawdzają to testy). Pakiet niczego nie loguje.

## Testy

- `dart test` w `packages/rc_rest`: **125 testów, wszystkie przechodzą** (19 testów `live` pominiętych bez tagu).
  - `urls_test.dart`: normalizacja (16 przypadków poprawnych, 5 błędnych), `apiUri` z podkatalogiem, avatary, pliki
    chronione (podkatalog, polskie znaki, obcy serwer bez tokenu, `javascript:` i `//host` odrzucone).
  - `server_api_test.dart`: `discover` (normalizacja, nazwa, przekierowanie, 4 rodzaje „to nie serwer”, zły adres,
    błąd sieci), `publicSettings` (3 strony; koniec bez `total`), `login` na fixture (sukces, `code` w ciele,
    totp-required, totp-invalid, e-mail z wysłanym kodem, złe hasło, hasło nie trafia do wyjątków), `sendTwoFactorEmail`.
  - `rest_api_test.dart` na `test/fixtures/rest` z atrapą `HttpClientAdapter`: nagłówki, kształt każdego żądania, delta
    pokoi i subskrypcji, kursory historii i zmian, symulacja serwera z ostrymi kursorami i kolizjami czasu (wstecz, w przód,
    grupa jednego czasu większa niż strona), wszystkie ścieżki `sendMessage`, każdy typ błędu z tabeli, 6 typów wyjątków
    dio, 429 w czterech wariantach.
  - Kontrola mutacyjna: po usunięciu przesunięcia kursora pada 6 testów, po usunięciu ochrony przed brakiem postępu 2.
- `test/live_test.dart` (tag `live`; zmienne `RC_URL`, `RC_TEST_PASSWORD`, opcjonalnie `RC_USER`/`RC_USER2`, domyślnie
  alice i bob; bez zmiennych grupa jest pomijana). Wynik na `http://127.0.0.1:3000` (RC 9.1.2):
  **19/19 przechodzi**: wykrycie i ustawienia, złe hasło, me i listy, pełna historia `flutchat-history` wstecz (count 50
  i 7) i w przód (count 9): **130/130 bez braków**, wysyłka, ponowienie z tym samym id, cudze id odrzucone, wątek
  z `tshow` i bez, edycja, reakcja dodana i zdjęta, zmiany po kursorze, usunięcie i usunięte po kursorze, usunięty rodzic
  wątku, odczyt/ulubione/ukrycie, DM, spotlight, uprawnienia, obecność, brak dostępu do cudzej grupy, wylogowanie jednej
  sesji (potem 401, sesja drugiego użytkownika działa).
  Kontrola: bez przesunięcia kursora ten sam test na żywym serwerze gubi `seedhist0101` (wstecz, count 7)
  i `seedhist0037` (w przód).
- `tool/check.sh`: wszystkie kroki OK; `tool/check.sh --live` (z `RC_URL` i `RC_TEST_PASSWORD`): wszystkie kroki OK.

Uruchomienie live: `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… dart test -t live test/live_test.dart`.

## Decyzje

1. **Kursor przesuwany na wyjściu**, nie na wejściu: wartość kursora to dokładnie parametr serwera, więc da się wykryć brak
   postępu. Gdy grupa wiadomości o jednym czasie jest większa niż `count`, nadmiar może zginąć (ograniczenie API serwera);
   pętla się kończy. Przy `count` ≥ 10 na seedzie nie występuje.
2. **null jako koniec stron** w `history` i `*Messages`, tak jak robi serwer przy niepełnej stronie. `next` z
   `updatedMessages` nie nadaje się na znacznik synchronizacji (jest null na końcu); znacznik trzeba liczyć z `_updatedAt`
   danych, jak w research/02 §11.
3. **Odmowa dla istniejącego `_id`** rozpoznawana jako `RcApiException` bez kodu (serwer nie ma osobnego kodu). Każda taka
   odmowa kosztuje jedno `chat.getMessage`; jeśli wiadomości nie ma, wraca pierwotny błąd.
4. **502/503/504 → `RcNetworkException`**: brama nie wie, czy serwer wykonał operację, więc wysyłka sprawdza `chat.getMessage`.
5. **`logout` przy 401 kończy się bez błędu**: token już nieważny to też wylogowanie.
6. **429 bez informacji o czasie → 60 s** (zalecenie z research/01 §9); czas liczony z nagłówków serwera, nie z zegara urządzenia.
7. **Błędy programisty** (dwa kursory naraz w `history`, pusta lista w `createDirectMessage`) rzucają `ArgumentError`,
   nie `RcException`.
8. **Odpowiedź jako tekst** (`ResponseType.plain`, `validateStatus` przyjmuje wszystko): JSON parsuje pakiet, więc puste
   ciało `logout` i 404 `text/plain` nie wywracają dio, a ustawienia własnego `Dio` podanego z zewnątrz nie przeszkadzają.
   POST nie podąża za przekierowaniami.
9. **Bez `User-Agent` i `sendTimeout`**: przeglądarka nie pozwala ustawić `User-Agent`, a na natywnych platformach
   domyślny agent dio jest stały, czego wymaga „zapamiętanie” 2FA (research/01 §3.6). `sendTimeout` bez ciała psuje web.
10. **Hasło jawnie w `login`** (po TLS). Wariant `{"digest","algorithm":"sha-256"}` wymagałby SHA-256, czyli nowej
    zależności (`crypto`), a LDAP i tak potrzebuje jawnego hasła. Do decyzji przy 2FA.
11. **Basic auth z adresu (`user:pass@`) jest odrzucany**, nie przechowywany (oficjalna aplikacja wysyła go osobnym
    nagłówkiem). Poza zakresem.

## Ustalenia dla innych zadań

- **Usunięcie rodzica wątku nie usuwa wiadomości**: zostaje jako wiadomość systemowa `t:"rm"` z pustym `msg` (z
  zachowanym `tcount`) i przychodzi w `updatedMessages`, nie w `deletedMessages`. f1-data i renderer muszą to obsłużyć.
- `rooms.history` z `next` zwraca wiadomości najstarsze po kursorze (w przód), ale strona i tak jest od najnowszej.
- `chat.syncMessages` i `rooms.history` zwracają `null` w kursorze, gdy strona jest niepełna; przy pustej oba null.
- `chat.getMessage` dla nieistniejącego id daje 400 z samym `{"success":false}`.
- `users.presence` pomija użytkowników offline.

## Problemy z kontraktem `rc_core`

Żaden kontrakt nie był niewykonalny. Uwagi:
- `RcRestApi` nie ma tworzenia kanałów ani grup; test live tworzy i usuwa własną grupę bezpośrednim żądaniem
  `groups.create`/`groups.delete`.
- `MessageChangesPage.next` nie przenosi znacznika po ostatniej stronie (decyzja 2); jeśli f1-data chce go zapisywać,
  kontrakt mógłby zwracać też największy `_updatedAt`.
- `message()` nie odróżnia „nie istnieje” od innej odmowy bez kodu (serwer odpowiada tak samo).

## Ślady na serwerze testowym

- Testy live tworzą własne grupy `f1-rest-live-<id>` i usuwają je na końcu; po przebiegach nie zostały żadne.
- Podczas rozpoznania API utworzyłem przez `im.create` grupowy DM alice–bob–carol (`bob, carol` na liście alice);
  usunięcie DM wymaga admina, więc został. Test live wywołuje `im.create` dla istniejącego DM alice–bob (operacja idempotentna).
- Przy rozpoznaniu wywołałem `users.setStatus` dla alice (busy, potem online z pustym opisem). Status alice przelicza się
  przy następnym połączeniu lub rozłączeniu DDP; jeśli f1-realtime zobaczy alice „online” bez połączenia, to stąd.
- Każde logowanie testowe kończy się `POST logout`, więc tokeny nie zostają. Haseł i tokenów nie ma w repo ani w logach.

## Czego nie zrobiono

- Upload plików (`rooms.media`/`mediaConfirm`), wątki, piny, gwiazdki, wyszukiwanie w pokoju, członkowie, rejestracja,
  reset hasła, PAT, OAuth: poza kontraktem tego zadania.
- Kolejkowanie żądań po 429 i ponawianie: pakiet tylko zgłasza `retryAfter`, ponowienie należy do wywołującego.
- 429 i podkatalog serwera sprawdzone tylko na atrapie (na serwerze testowym limiter jest wyłączony, a brak reverse proxy).
- 2FA na żywo: konta testowe nie mają TOTP, a włączenie go to zmiana danych kont. Sprawdzone na fixture.
- Działanie na Flutter web (CORS) nie było uruchamiane; kod nie używa nagłówków spoza listy CORS serwera.
