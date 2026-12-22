# Raport f1-realtime: połączenie na żywo (DDP)

Gałąź `pc2/f1-realtime`, zakres `packages/rc_realtime/**`. Backlog: F-02, F-03 (część DDP).

## Co zrobione

`DdpRealtime(session, {channelFactory, clock, random, config, useRealName, log})` implementuje `RcRealtime` z `rc_core`
na `web_socket_channel`. Nie dodałem żadnych zależności.

| Plik | Zawartość | Research |
|---|---|---|
| `lib/src/ddp_realtime.dart` | automat stanów, gniazdo, rejestr subskrypcji, obecność, „pisze…” | §1, §2, §4, §5, §6, §8, §10; RT-2, RT-3, RT-4, RT-7, RT-8 |
| `lib/src/event_parser.dart` | ramki `changed` zamieniane na zdarzenia z kontraktu | §4.2; RT-5 |
| `lib/src/ejson.dart` | EJSON: `$date`, `$binary`, `$InfNaN`, `$escape` w obie strony | §1.2; RT-1, F-03 |
| `lib/src/ddp_error.dart` | błąd DDP (`error` int\|String, `timeToReset`), zamiana na `RcException` | §1.3; RT-1 |
| `lib/src/clock.dart`, `config.dart` | wstrzykiwany zegar monotoniczny i timery; wszystkie czasy w jednym miejscu | |

Zachowanie:
- **Kolejność:** `connect` idzie dopiero po otwarciu gniazda i zawsze jako pierwsza ramka. Potem `login {resume}`,
  a subskrypcje dopiero po udanym logowaniu. Na `ping` serwera klient odpowiada `pong` (z tym samym `id`) dopiero
  po `connected`.
- **Stany:** `stopped` → `connecting` (otwieranie, handshake, logowanie, subskrypcje) → `connected`, gdy każda
  subskrypcja (także obecności) dostała `ready` albo `nosub`. Zerwanie lub błąd daje `waiting`, a 401/403 przy `resume`
  daje `unauthorized`. W tym stanie nie ma dalszych prób; `start` i `reconnectNow` są ignorowane. Chwilowe błędy
  (500, zamknięcie, timeout, brak sieci) prowadzą do `waiting`.
- **Ponawianie:** opóźnienie `min(30 s, 1 s·2^n)`, rozrzucone losowo o ±20% i ucięte do 30 s. Licznik `n` wraca do zera
  po osiągnięciu `connected`. Przy `too-many-requests` na `login` czekamy co najmniej `timeToReset + 250 ms`.
- **Epoki:** każde gniazdo to osobny obiekt `_Connection` z własnymi timerami i metodami w locie. Ramki, zamknięcia
  i timery starego gniazda są ignorowane (sprawdzane przez `identical`). Metody w locie przy zerwaniu kończą się
  `RcNetworkException`.
- **Subskrypcje:** zbiór pożądany, niezależny od gniazda, z kluczem `(nazwa, eventName)`, więc nie ma podwójnych kopii.
  Po każdym połączeniu jest zakładany od nowa. `nosub too-many-requests` powoduje ponowienie po `timeToReset + 250 ms`
  (domyślnie 40 s, gdy serwer nie poda czasu). Takie odrzucenie liczy się jako odpowiedź, więc nie blokuje `connected`.
  Inne `nosub` są logowane, a subskrypcja wraca przy następnym połączeniu.
  - stałe: `stream-notify-user` `<uid>/{subscriptions-changed, rooms-changed, notification, userData, force_logout}`,
    `stream-notify-logged updateAvatar`, `stream-notify-all public-settings-changed`;
  - na pokój (`watchRoom`): `stream-room-messages <rid>`, `stream-notify-room <rid>/{user-activity, deleteMessage,
    deleteMessageBulk}`. Wywołania są liczone; `unsub` idzie dopiero po ostatnim `unwatchRoom`.
- **Watchdog:** po 35 s bez ramki od serwera klient wysyła własny `ping` z `id`. Brak `pong` w ciągu 10 s daje `waiting`.
  Czas liczy zegar monotoniczny, a nie interwał.
- **`reconnectNow`:** w `waiting` łączy od razu. W `connected` najpierw wysyła ping; jeśli w 2 s nie wróci `pong`,
  otwiera nowe gniazdo bez czekania. W pozostałych stanach nic nie robi.
- **Obecność:** `watchPresence` zbiera zmiany przez 2 s i wysyła jedną subskrypcję `stream-user-presence` z różnicą
  `added`/`removed`. Po ponownym połączeniu wysyła całą listę. Przy limicie ponawia po `timeToReset`.
  `setActive` wysyła `UserPresence:away/online` z opóźnieniem 1 s, tylko gdy stan faktycznie się zmienił. Po ponownym
  połączeniu w stanie nieaktywnym od razu idzie `away`.
- **„Pisze…” (tylko `user-activity`):**
  - wysyłanie: start po 500 ms (krótki wpis nic nie wysyła), odświeżenie co 5 s, stop po `setTyping(false)` albo
    po 15 s bez `setTyping(true)`; w wątku `extras.tmid`; `stop()` wysyła koniec pisania przed zamknięciem;
  - odbiór: jedno `TypingChanged(typing: true)` na początek; odświeżenie przedłuża wskaźnik bez nowego zdarzenia;
    wygaszenie po 15 s; własny użytkownik jest pomijany; zerwanie i `unwatchRoom` gaszą wskaźniki (`typing: false`).
- **Odporność:** ramka, która nie jest JSON-em, binarna, nie-obiekt, o nieznanym typie albo z danymi o złym kształcie
  jest logowana i pomijana; strumień zdarzeń działa dalej.
- `force_logout` powoduje ponowne połączenie: jeśli token jest unieważniony, `resume` da 401 i stan `unauthorized`.

## Testy

| Plik | Liczba | Co sprawdza |
|---|---|---|
| `test/ddp_realtime_test.dart` | 41 | automat na kanale w pamięci i fałszywym zegarze: każde przejście stanu, `connect` jako pierwsza ramka, brak `pong` przed `connected`, kolejność login → sub, `connected` dopiero po wszystkich odpowiedziach, opóźnienia 1/2/4/8/16/30/30 s, rozrzut 0,8–1,2 i limit 30 s, timeouty handshake/login/sub, watchdog, `reconnectNow` (oba warianty), 401/403/500/limit logowania, limit subskrypcji, ignorowanie starego gniazda, liczenie `watchRoom`, odtworzenie subskrypcji i obecności, „pisze…” w obie strony, `setActive`, zła ramka, `force_logout`, brak aktywnych timerów po `stop` w każdym stanie |
| `test/fixtures_test.dart` | 20 | EJSON, błędy oraz wszystkie nagrane ramki z `test/fixtures/ddp` przeliczone na zdarzenia |
| `test/fake_server_test.dart` | 7 | lokalny serwer WebSocket (`dart:io`), który jak RC 9.1.2 wysyła `ping` przed `connect` i zamyka gniazdo kodem 1002 przy złamaniu protokołu: pełne połączenie, zdarzenia, zerwanie (4000) i odtworzenie identycznego zestawu subskrypcji, limit z ponowieniem, zły token, `stop` (zamknięcie 1000, brak timerów), niedostępny serwer |
| `test/live_test.dart` (tag `live`) | 1 | żywy serwer, alice i bob we własnym kanale `f1rt-live-<ms>`: wiadomość, edycja, usunięcie, „pisze…” start/stop (bez echa u nadawcy), obecność busy/online/away, zerwanie gniazda boba, powrót przez `waiting` → `connecting` → `connected` i odbiór wiadomości po powrocie. Na końcu usuwa kanał i wylogowuje własne tokeny |

Wyniki:
- `dart test` w `packages/rc_realtime`: **68 testów zaliczonych, 1 pominięty (live)**; trzy kolejne przebiegi bez
  różnic, każdy poniżej 1 s.
- `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… dart test -t live test/live_test.dart`: **zaliczony** w trzech
  przebiegach po kolei (każdy około 2 s).
- `tool/check.sh`: **OK** (format, analyze, testy wszystkich pakietów).

## Decyzje

1. **Fabryka kanału** ma typ `WebSocketChannel Function(Uri)`, a domyślnie używa `WebSocketChannel.connect`. Zegar to
   interfejs `RealtimeClock` (`elapsed` + `timer`). Własne interfejsy zamiast `fake_async`/`clock`, bo zlecenie
   zabrania nowych zależności. Atrapa kanału w testach implementuje `WebSocketChannel`, a resztę interfejsu
   `StreamChannel` obsługuje przez `noSuchMethod`.
2. **Nazwa w „pisze…”:** kontrakt nie zna ustawienia `UI_Use_Real_Name`. Dodałem parametr konstruktora
   `useRealName: bool Function()`. Przy `true` klient podpisuje się nazwiskiem i pomija echo również po nazwisku.
3. **Timeout subskrypcji (30 s) prowadzi do `waiting`**, tak jak inne timeouty etapów. Dzięki temu `connected` zawsze
   oznacza „wszystkie odpowiedziały”. Przy bardzo wolnym serwerze grozi to pętlą ponowień, ale 30 s to duży zapas.
4. **`OwnUserChanged.diff`:** pola z `unset` serwera trafiają do mapy z wartością `null`, np. usunięty `statusText`.
5. **`__my_messages__`** nie jest subskrybowane, bo kontrakt obserwuje pokoje przez `watchRoom`. Parser go jednak
   obsługuje (z filtrem `roomParticipant == true`), gdyby było potrzebne.
6. **`SubscriptionRemoved` nie zdejmuje subskrypcji pokoju automatycznie**, bo zbiorem pokoi steruje aplikacja przez
   `watchRoom`. Serwer i tak usuwa ją po swojej stronie.
7. **Obecność w teście live** sprawdzam przez REST `users.setStatus`, a nie przez `setActive`. Status `away`
   z połączeń pojawia się tylko wtedy, gdy wszystkie połączenia alice są nieaktywne, a inni agenci mogą być
   zalogowani jako alice. Na końcu testu status alice wraca do `online` bez tekstu.
8. `stop()` nie czeka na zamknięcie gniazda przez serwer: wysyła `close(1000)` i od razu kończy, bez timerów w tle.
   Po `stop()` można znów wywołać `start()`.

## Problemy z kontraktem `rc_core` (niezmieniony)

- Brak zdarzeń dla: wiadomości efemerycznych (`<uid>/message` od rocket.cat), `roles-change`, `Users:Deleted`,
  zmian własnych emoji i statusów (`update/deleteEmojiCustom`, `update/deleteCustomUserStatus`), `uiInteraction`
  i `permissions-changed`. Tych strumieni nie subskrybuję. Parser zwraca dla nich `null`, co pokazuje test
  na fixture.
- `TypingChanged` zna tylko pisanie. Nagrywanie i wysyłanie pliku (`user-recording`, `user-uploading`) są traktowane
  jak koniec pisania.
- `RcRealtime` nie ma `dispose()`, więc kontrolery strumieni zostają otwarte do końca życia obiektu. Przy wielu
  kontach (KS-06) warto dodać `dispose`.
- Kontrakt nie przekazuje ustawienia `UI_Use_Real_Name`; obejście opisuje decyzja 2.
- Stan początkowy obecności (REST `users.presence` po założeniu subskrypcji, §5.3) i ukrywanie statusów przy
  `Presence_broadcast_disabled` (§5.4) należą do `rc_data` albo aplikacji.

## Czego nie zrobiono

- Synchronizacja REST (§11, RT-6): należy do `rc_data`. Wejście w `connected` jest sygnałem do uzupełnienia luki.
- Cykl życia platform (RT-9): zamykanie gniazda w tle na iOS i Androidzie, `visibilitychange` na web, wykrywanie
  uśpienia na desktopie. Aplikacja ma do tego `setActive`, `reconnectNow`, `stop` i `start`.
- Testy kontraktowe limitów ogólnych na żywym serwerze (RT-10: 11. metoda, 41. subskrypcja, timeout 4000 po 65 s).
  Limit subskrypcji sprawdzają testy na fałszywym kanale i lokalnym serwerze.
- Wywoływanie metod DDP na zewnątrz (np. `setUserStatus`) nie jest wystawione, bo kontrakt go nie przewiduje.
