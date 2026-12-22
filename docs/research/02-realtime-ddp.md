# 02. Kanał czasu rzeczywistego: WebSocket `/websocket` i DDP w Rocket.Chat 9.1.2

Badanie z 2026-12-22 na serwerze testowym RC **9.1.2** (docker, monolit, bez licencji EE; ogólne limity DDP IP/User/Connection wyłączone w `compose.yml`, limity „per method” **włączone**, bo mają wartości domyślne).

Oznaczenia źródeł:
- **[serwer]**: sprawdzone na żywo klientem testowym node (`ddp/`, pliki `t01…t10*.mjs`, wyniki w `out/`). Testy szły na własnych kontach `r-ddp-u1..u3` i pokojach `r-ddp-*`. Po zakończeniu wszystko zostało usunięte.
- **[kod: ścieżka]**: przeczytane w źródłach. Prefiksy: `S:` = `server/apps/meteor/`, `P:` = `server/packages/`, `EE:` = `server/ee/packages/`, `M:` = `mobile/` (Rocket.Chat.ReactNative 4.80.0).
- **[dok: url]**: dokumentacja online.
- **[niepotwierdzone]**: nie dało się sprawdzić. Powód podaję przy twierdzeniu.

Fixture (prawdziwe ramki, tokeny `<REDACTED>`, host `rc.example.test`, daty EJSON `{"$date": ms}`) leżą w `test/fixtures/ddp/` (spis w §15).

Ważne dla czytającego starsze opisy: w 9.x serwer **nie używa już serwera DDP Meteora**. WebSocket obsługuje własny pakiet `@rocket.chat/ddp-server` (`P:ddp-server/src`) [kod: S:../../docs/features/ddp-sessions.md, S:CHANGELOG.md 9.1.0 #43281]. W 9.0 usunięto 157 metod DDP [kod: S:CHANGELOG.md 9.0.0 #40656]. Większość poradników w sieci jest przez to nieaktualna.

---

## 0. Najważniejsze wnioski i pułapki (TL;DR)

1. **DDP służy w 9.1.2 prawie wyłącznie do strumieni.** Prawie wszystkie metody „biznesowe” (`sendMessage`, `loadHistory`, `readMessages`, `spotlight`, `joinRoom`, `getUsersOfRoom`, …) zwracają `Method 'X' not found [404]`. Zostały: `login`, `logout`, `UserPresence:online|away`, `setUserStatus`, zapisy do strumieni (`stream-notify-room` dla pisania) i kilka metod „cache” (`subscriptions/get`, `rooms/get`, `permissions/get`, `public-settings/get`). **Decyzja: REST do wszystkiego, DDP do subskrypcji, obecności i wskaźnika pisania.** [serwer, kod: S:CHANGELOG.md 9.0.0]
2. **Serwer wysyła `{"msg":"ping"}` około 20–30 ms po otwarciu gniazda, jeszcze przed `connect`.** Pierwsza ramka klienta musi być `connect`. Jeśli klient najpierw odpowie `pong`, serwer zamyka gniazdo kodem **1002**. Wysyłaj `connect` natychmiast w `onOpen`, a na `ping` odpowiadaj dopiero po `connected`. [serwer, kod: P:ddp-server/src/Session.ts]
3. **Timeout bezczynności:** po 30 s bez żadnej ramki od klienta serwer wysyła `ping`. Jeśli przez kolejne 30 s nic nie przyjdzie, zamyka gniazdo kodem **4000 `TIMEOUT`**. Ramki kontrolne WebSocket (ping/pong z `IOWebSocketChannel(pingInterval:)`) **nie liczą się**, bo licznik resetują tylko ramki DDP. [serwer, kod: P:ddp-server/src/Session.ts, constants.ts]
4. **Sesji DDP nie da się wznowić.** Pole `session` w `connect` jest ignorowane, a każde połączenie dostaje nowe `session`. Po reconnect trzeba ponownie wysłać `login {resume}`, **ponownie założyć wszystkie subskrypcje** i dociągnąć lukę przez REST. Zdarzenia z czasu rozłączenia przepadają. [serwer]
5. **Subskrypcje założone przed `login` nie są powtarzane po zalogowaniu.** Te, które wymagają zalogowania, dostają od razu `nosub not-allowed`. Kolejność: `connect` → `login` → `sub`. [serwer, kod: docs/features/ddp-sessions.md]
6. **Limity (domyślnie włączone nawet na tym serwerze):** 10 wywołań tej samej metody na 10 s na połączenie, 20 na 10 s na użytkownika (wszystkie jego połączenia). Dla nazw `stream-*`: **40 subskrypcji lub zapisów na 40 s na połączenie** dla jednej nazwy strumienia. `login`: 5 na 10 s na połączenie. `setUserStatus`: 1/s. Błąd: `too-many-requests` z `details.timeToReset` (ms). [serwer]
7. **Nie subskrybuj per pokój wszystkiego dla całej listy pokoi.** Limit 40 subskrypcji na 40 s na nazwę strumienia szybko się kończy. Listę pokoi utrzymują `stream-notify-user` `<uid>/subscriptions-changed` i `<uid>/rooms-changed`. Strumienie per pokój zakładaj tylko dla pokoi otwartych na ekranie. [serwer, kod: M:app/lib/services/sdk.ts:230]
8. **`__my_messages__` przysyła wiadomości także z publicznych kanałów, w których użytkownik NIE jest członkiem.** Drugi argument ma wtedy `roomParticipant:false`. Filtruj po `roomParticipant === true`. [serwer]
9. **Duplikaty są normalne.** Ta sama wiadomość przychodzi raz na każdą subskrypcję tego samego `eventName` oraz dodatkowo przez `__my_messages__`. Własna wiadomość wysłana przez REST też wraca strumieniem. Zawsze rób upsert po `_id` z porównaniem `_updatedAt`. [serwer]
10. **Kolejność zdarzeń nie jest kolejnością `ts`.** Przy 30 równoległych wysyłkach 10 zdarzeń przyszło „wstecz” względem `ts`. Sortuj lokalnie po `ts`. Zdarzenie strumienia o własnej wiadomości przychodzi 0–3 ms **po** odpowiedzi HTTP (12/12 prób), ale to dwa różne połączenia TCP i gwarancji kolejności nie ma. [serwer]
11. **Usunięcie wiadomości nie przychodzi w `stream-room-messages`.** Przychodzi `stream-notify-room` `<rid>/deleteMessage` `{_id}` albo `<rid>/deleteMessageBulk`. Usunięcie pokoju lub wyrzucenie z pokoju przychodzi tylko jako `subscriptions-changed` `"removed"`, bez `rooms-changed`. [serwer]
    - **Wyjątek (weryfikacja):** usunięcie wiadomości z odpowiedziami w wątku (`tcount>0`) **nie** wysyła `deleteMessage`. Przychodzi zwykły `stream-room-messages` z tą samą wiadomością w stanie `t:"rm"`, `msg:""` [serwer, kod: S:server/lib/messages/deleteMessage.ts].
    - Przy `Message_ShowDeletedStatus=true` tak samo zachowuje się **każde** usunięcie [kod].
    - Klient musi traktować `t:"rm"` jako usunięcie (placeholder), a nie jako nową wiadomość.
12. **Brak połączenia DDP = użytkownik offline.** Obecność liczy się z połączeń DDP. Klient tylko-REST jest „offline” nawet po `users.setStatus busy` (zdarzenie z kodem 0). [serwer, kod: EE:presence/src/Presence.ts]
13. **CE bez licencji: powyżej 200 połączeń na serwerze** wyłącza się rozgłaszanie obecności (`Presence_broadcast_disabled=true`). Zdarzenia statusów przestają przychodzić. [kod: EE:presence/src/Presence.ts:17,188,438]
14. **Wymuszone wylogowanie zwykle wygląda jak zwykłe zamknięcie gniazda (kod 1005).** Ramka `force_logout` nie dotarła, bo gniazdo zamknięto wcześniej. Rozpoznanie: po reconnect `login {resume}` zwraca błąd **401** (`User not found`). Wtedy wyczyść sesję i pokaż ekran logowania. [serwer]
15. **Wynik metody równy `false`/`0`/`""`/`null` nie ma pola `result`** (serwer robi `...(result && {result})`). Traktuj brak `result` jako `null`. [kod: P:ddp-server/src/codec.ts, serwer]
16. Wywołania metod i subskrypcji jednej sesji są **wykonywane sekwencyjnie** (łańcuch Promise per sesja). Wolna metoda opóźnia kolejne `sub`. [kod: P:ddp-server/src/Session.ts `enqueue`]
17. Zapis do strumienia bez uprawnień (np. pisanie „w imieniu” innego użytkownika albo stare `<rid>/typing`) **niczego nie zwraca i nie rzuca błędu**: `{"msg":"result","id":…}` bez `error`. [serwer, kod: P:streamer/src/streamer.module.ts `initMethod`]
18. Przeglądarka łączy się z `/websocket` z dowolnego originu (Origin nie jest sprawdzany, CORS nie dotyczy WS). Na stronie https potrzebne jest `wss://` (mixed content). Kompresja `permessage-deflate` nie jest negocjowana. [serwer: headless Chrome z originu `http://localhost:8765`, curl]

---

## 1. Transport

### 1.1 Endpointy [kod: S:server/lib/realtime/websocket.ts, serwer]

| Ścieżka (pod prefiksem ścieżki z `ROOT_URL`) | Zachowanie |
|---|---|
| `GET /websocket` z `Upgrade: websocket` | sesja DDP, „surowe” ramki JSON (jedna wiadomość DDP na ramkę tekstową) |
| `/sockjs/websocket` | to samo co `/websocket` |
| `/sockjs/<server>/<session>/websocket` | DDP w kopercie SockJS: serwer wysyła `o`, potem `a["<json>"]`; klient wysyła `["<json>"]` |
| `/sockjs/info` | `{"websocket":true,"origins":["*:*"],"cookie_needed":false,"entropy":…}` [serwer] |
| `/sockjs/*/xhr` itp. | 404 (transporty xhr/polling usunięte w 9.1) [serwer] |
| `/websocket` bez upgrade | HTTP 400 [serwer] |

Zalecenie: klient Flutter używa `ws(s)://<host>/websocket`, bez SockJS. URL buduj z adresu serwera: `http→ws`, `https→wss`, plus ewentualny prefiks ścieżki. Ramki binarne są odrzucane, a gniazdo zamykane kodem 1007 [kod: P:ddp-server/src/codec.ts].

### 1.2 Handshake (fixture `handshake.json`) [serwer]

```
← (po otwarciu) {"msg":"server_id","server_id":"0"}
← (~20–30 ms)    {"msg":"ping"}                         // timer startowy 30 ms; NIE przychodzi, jeśli connect dotrze przed upływem 30 ms (każda ramka klienta odnawia timer) [serwer, weryfikacja]
→ {"msg":"connect","version":"1","support":["1","pre2","pre1"]}
← {"msg":"connected","session":"96b15320-fe48-11f1-8d77-836597c20f83"}
→ {"msg":"ping","id":"abc"}      ← {"msg":"pong","id":"abc"}
→ {"msg":"ping"}                 ← {"msg":"pong"}
```

- Serwer nie sprawdza `version` ani `support`. Komunikatu `failed` nie wysyła nigdy [kod: P:ddp-server/src/Session.ts].
- Drugi `connect` na tym samym gnieździe jest ignorowany (brak odpowiedzi) [serwer].
- Jeśli pierwsza ramka klienta nie jest `connect` (także `pong`), serwer zamyka gniazdo kodem `1002 CLOSE_PROTOCOL_ERROR` [serwer].
- Ramka, która nie jest JSON-em, kończy się zamknięciem `1007 UNSUPPORTED_DATA` [serwer].
- `method` bez `id` lub `method`, albo `sub` bez `id` lub `name`, kończy się zamknięciem `1002` [serwer, kod].
- `unsub` z nieznanym `id` jest ignorowany. `unsub` znanej subskrypcji dostaje `{"msg":"nosub","id":…}` [serwer].
- Kodowanie: serwer serializuje EJSON (`{"$date": <ms>}` dla dat, `{"$binary":…}` teoretycznie). Klient wysyłający datę do metody musi użyć `{"$date": ms}` [kod: P:ddp-server/src/codec.ts; M:app/lib/services/sdk.ts:206].

### 1.3 Odpowiedzi na metody i subskrypcje [serwer, kod: P:ddp-server/src/Server.ts, codec.ts]

```
→ {"msg":"method","id":"m3","method":"login","params":[…]}
← {"msg":"result","id":"m3","result":{…}}      // lub "error":{…}; BRAK "result", gdy wynik falsy
← {"msg":"updated","methods":["m3"]}           // zawsze po result
→ {"msg":"sub","id":"s1","name":"stream-room-messages","params":["<rid>",{"useCollection":false,"args":[]}]}
← {"msg":"ready","subs":["s1"]}                // albo:
← {"msg":"nosub","id":"s1","error":{…}}
```

Kształt błędu (wspólny dla metod i `nosub`):

```json
{"isClientSafe":true,"errorType":"Meteor.Error","error":404,"reason":"Method 'sendMessage' not found","message":"Method 'sendMessage' not found [404]"}
{"isClientSafe":true,"errorType":"Meteor.Error","error":"not-allowed","message":"[not-allowed]"}
{"isClientSafe":true,"errorType":"Meteor.Error","error":"too-many-requests","reason":"Error, too many requests. Please slow down. You must wait 10 seconds before trying again.","message":"…","details":{"timeToReset":9887}}
```

`error` bywa liczbą (404, 401, 403, 500) albo stringiem (`not-allowed`, `too-many-requests`, `error-…`). Model w Dart: `Object error` (int|String). Nieoczekiwany wyjątek serwera daje zawsze `500 Internal server error` [kod: Server.ts `handleInternalException`].

### 1.4 Keepalive i zamknięcia [serwer, kod: P:ddp-server/src/Session.ts, constants.ts]

| Sytuacja | Zachowanie serwera |
|---|---|
| Brak ramek od klienta przez 30 s | wysyła `{"msg":"ping"}` |
| Po tym pingu kolejne 30 s ciszy | zamyka gniazdo `4000 "TIMEOUT"` (zmierzone: ping po 29,8 s, zamknięcie po 59,8 s) |
| Klient odpowiada `pong` | timer od nowa. Klient z auto-pong przetrwał ≥ 60 s [serwer `t08`] |
| `logout` | `result`, `updated`, potem zamknięcie `1002` po 1 ms (celowo, jak Meteor) |
| `users.logout` (REST, wszystkie tokeny) / reset klucza E2E / force logout | gniazdo zamknięte **1005** (bez kodu), bez wcześniejszej ramki |
| Obecność nie znalazła połączenia (np. reaper usunął) | `ws.close()` bez kodu, czyli 1005 [kod: P:ddp-server/src/trackPresence.ts] |

Ramka DDP od klienta (dowolna) liczy się też jako „aktywność” dla obecności (throttle 30 s) [kod: Session.ts `reportActivity`]. Ramki kontrolne WS (opcode 0x9/0xA) nie są ramkami DDP i timera nie resetują [kod: `ws.on('message')` nie widzi ramek kontrolnych].

Referencyjny klient serwera (`@rocket.chat/ddp-client`, używany przez web) [kod: P:ddp-client/src/TimeoutControl.ts, DDPSDK.ts]:
- wysyła własny `ping` po 30 s bez żadnej ramki przychodzącej i uznaje połączenie za martwe po 60 s,
- reconnect z backoffem od 1 s, podwajanym do 30 s, z jitterem, bez limitu prób,
- metody w locie przy zerwaniu domyślnie odrzuca (`ConnectionLostError`), bo ponowne wysłanie mogłoby je wykonać 2×,
- po reconnect: `login {resume}`, potem ponowne subskrypcje. Na 401/403 przy resume wylogowuje.

### 1.5 Przeglądarka (Flutter web) [serwer]

Headless Chrome ze strony serwowanej z `http://localhost:8765` połączył się z `ws://<host>:3000/websocket`, dostał `server_id`, `connected` i `ready` dla `stream-notify-all`. Serwer nie sprawdza `Origin` (test node z `Origin: https://some-other-origin.example` też przeszedł). Uwagi:
- W przeglądarce nie da się ustawić nagłówków WS. Nie są potrzebne, bo uwierzytelnienie odbywa się ramką `login {resume}`.
- Strona po `https` nie otworzy `ws://` (mixed content). Serwer testowy działa po http. Do testów web użyj `http://localhost` (tunel SSH z `docker/rocketchat/README.md`).
- Throttling timerów w kartach w tle (Chrome) może opóźniać klientowy `ping`. Odpowiedź `pong` na ping serwera jest wywoływana zdarzeniem `onmessage` i działa. [niepotwierdzone na żywo dla karty w tle]

---

## 2. Logowanie i sesja przez DDP (fixture `login.json`)

### 2.1 `login` [serwer, kod: P:ddp-server/src/methods/accounts.ts, S:server/lib/realtime/sessionAccounts.ts]

Parametry (Meteor accounts):

```json
{"msg":"method","id":"1","method":"login","params":[{"resume":"<authToken>"}]}
{"msg":"method","id":"2","method":"login","params":[{"user":{"username":"alice"},"password":{"digest":"<sha256 hex hasła>","algorithm":"sha-256"}}]}
{"msg":"method","id":"3","method":"login","params":[{"user":{"username":"alice"},"password":"<hasło jawnie>"}]}   // też działa [serwer]
```

Wynik (`tokenExpires` = +90 dni):

```json
{"msg":"result","id":"m3","result":{"id":"HTvrmpuR8zmExoXdm","token":"<REDACTED>","tokenExpires":{"$date":1805748332331},"type":"password"}}
```

`type` ma wartość `"password"` albo `"resume"`. Zaraz po `result` i `updated` serwer wysyła dokument własnego użytkownika (bez `status`):

```json
{"msg":"added","collection":"users","id":"HTvrmpuR8zmExoXdm","fields":{"_id":"HTvrmpuR8zmExoXdm","services":{},"username":"r-ddp-u1","emails":[{"address":"r-ddp-u1@example.com","verified":true}],"name":"DDP u1","roles":["user"],"active":true,"_updatedAt":{"$date":1797972332328},"requirePasswordChange":false,"settings":{},"statusConnection":"offline"}}
```

- **Token REST = token DDP.** `authToken` z `POST /api/v1/login` działa w `login {resume}`, a token z DDP działa w nagłówkach REST (`GET /me` = 200) [serwer]. Zalecenie: logowanie przez REST (patrz 01-rest-i-logowanie.md, obsługa 2FA w body), a w DDP wyłącznie `resume`.
- Błędy: zły token i złe hasło dały **`401 "User not found"`** [serwer]. 2FA zwraca `totp-required` / `totp-invalid` z `details.method` [kod: M:app/lib/services/connect.ts loginTOTP; niepotwierdzone na żywo, bo 2FA jest wyłączone na serwerze].
- Limit: **5 wywołań `login` na 10 s na połączenie**. Szóste dostaje `too-many-requests`, `timeToReset≈10000`. Nowe połączenie zaczyna limit od zera [serwer]. Pętla reconnect musi mieć backoff.
- Ponowny `login` na tym samym połączeniu jako inny użytkownik się udaje [serwer]. Już założone subskrypcje zostają jednak przy starym kontekście. **Zasada: jedno gniazdo = jedno konto. Przy zmianie konta nowe gniazdo.**
- `logout` (DDP) usuwa token **tej sesji** i zamyka gniazdo (1002). Resume tym tokenem kończy się potem 401 [serwer]. Do wylogowania w aplikacji wystarczy REST `POST /api/v1/logout` (jeden token) i zamknięcie gniazda.

### 2.2 Unieważnienie tokenu z innego miejsca [serwer `t09`]

| Akcja | Co widzi żywe gniazdo | Resume potem |
|---|---|---|
| `POST users.logout` (REST, wszystkie tokeny użytkownika) | zamknięcie 1005 w ~0,3–2 s, bez ramki | 401 |
| `POST users.resetE2EKey` (własny, 2FA hasłem) emituje `user.forceLogout` | zamknięcie 1005, ramka `<uid>/force_logout` **nie dotarła** | 401, a REST z tym tokenem też 401 |
| EE: `sessions.logout` (device management) | `force_logout` z `sessionId` [kod: S:ee/server/api/sessions.ts:244] | [niepotwierdzone, brak licencji] |

Wniosek: każde nieoczekiwane zamknięcie to reconnect, a dopiero 401/403 przy `resume` oznacza wylogowanie. Ramkę `force_logout` obsłuż dodatkowo, jeśli przyjdzie.

---

## 3. Metody DDP w 9.1.2

### 3.1 Działające [serwer `t03`, kod]

| Metoda | Params | Wynik [serwer] | Do czego w kliencie |
|---|---|---|---|
| `login`, `logout` | §2 | §2 | sesja |
| `UserPresence:online` / `UserPresence:away` | `[]` | `true`/`false` (bez pola przy false) | ręczne away/online **dla tego połączenia** (bezczynność, tło) |
| `setUserStatus` | `[status, statusText]` (`online\|away\|busy\|offline`) | brak `result` | zmiana statusu. Limit **1/s** (drugie wywołanie po 0,8 s dało `too-many-requests`). REST odpowiednik: `POST users.setStatus {status,message}` |
| `stream-<nazwa>` (np. `stream-notify-room`) | `[eventName, ...args]` | brak `result` | zapis do strumienia (pisanie, §6) |
| `subscriptions/get` | `[]` lub `[{"$date":ms}]` | tablica albo `{update:[],remove:[]}` | jak REST `subscriptions.get?updatedSince=` |
| `rooms/get` | jw. | jw. | jak REST `rooms.get` |
| `permissions/get`, `public-settings/get`, `private-settings/get` | jw. | tablice (`private-…` puste dla zwykłego usera) | jak REST `permissions.listAll`, `settings.public` |
| `getRoomByTypeAndName` | `["c","nazwa"]` | dokument pokoju | REST `rooms.info?roomName=` |
| `rocketchatSearch.getProvider`, `rocketchatSearch.search` | | | wyszukiwanie providerem (web) |
| `checkRegistrationSecretURL`, `samlLogout`, admin: `sendSMTPTestEmail`, `restart_server`, `OEmbedCacheCleanup`, `resetIrcConnection`, `removeSlackBridgeChannelLinks` | | | nie dla klienta |
| Meteor accounts: `createUser`, `forgotPassword`, `changePassword`, `getNewToken`, `removeOtherTokens` | | istnieją | nie używać (REST: `users.register`, `users.forgotPassword`, `users.update`). **`removeOtherTokens` naprawdę wylogowuje inne sesje.** |

Pełna lista rejestracji: [kod: grep `Meteor.methods` → S:server/publications/{subscription,settings,room}/index.ts, S:server/meteor-methods/users/{userPresence,setUserStatus}.ts, S:server/meteor-methods/platform/search.ts, S:server/lib/authorization/streamer/permissions/index.ts i metody admina; `server.methods` → P:ddp-server/src/methods/*.ts].

### 3.2 Usunięte w 9.0 (404) i odpowiedniki REST [serwer: wszystkie z listy zwróciły 404; kod: S:CHANGELOG.md 9.0.0 #40656]

Na żywo potwierdzone 404: `sendMessage`, `loadHistory`, `loadNextMessages`, `loadSurroundingMessages`, `loadMissedMessages`, `readMessages`, `readThreads`, `getThreadMessages`, `getUsersOfRoom`, `spotlight`, `joinRoom`, `addUsersToRoom`, `saveRoomSettings`, `blockUser`, `unblockUser`, `getUserRoles`, `license:getModules`, `getAvatarSuggestion`, `setAvatarFromService`, `setUserPassword`, `sendConfirmationEmail`, `autoTranslate.*`, `jitsi:generateAccessToken`, `livechat:changeLivechatStatus`, `getRoomRoles`, `createDirectMessage`, `updateMessage`, `deleteMessage`, `setReaction`, `pinMessage`, `starMessage`, `followMessage`, `getSingleMessage`, `getChannelHistory`, `messageSearch`, `leaveRoom`, `hideRoom`, `toggleFavorite`, `openRoom`, `getRoomInfo`, `getUsernameSuggestion`, `getMessages`, `saveUserPreferences`, `saveUserProfile`, `e2e.fetchMyKeys`, `listCustomUserStatus`, `listEmojiCustom`, `getSetupWizardParameters`, `getStatistics`, `createChannel`, `createPrivateGroup`, `sendFileMessage`, `unreadMessages`, `getRoomIdByNameOrId`, `logoutOtherClients`.

Najważniejsze odpowiedniki dla klienta (z changelogu): `sendMessage` → `POST chat.sendMessage`; `updateMessage` → `POST chat.update`; `loadHistory`/`loadNextMessages`/`loadSurroundingMessages` → `GET rooms.history` (albo `channels|groups|im.history`); `loadMissedMessages` → `GET chat.syncMessages`; `readMessages` → `POST subscriptions.read`; `unreadMessages` → `POST subscriptions.unread`; `readThreads` → `POST chat.readThread`; `getThreadMessages` → `GET chat.getThreadMessages`; `spotlight` → `GET spotlight`; `joinRoom` → `POST rooms.join`; `createDirectMessage` → `POST im.create`; `pinMessage`/`starMessage` → `POST chat.pinMessage|starMessage`; `setReaction` → `POST chat.react` [serwer: działa]; `slashCommand` → `POST commands.run`; `getUsersOfRoom` → `GET channels|groups.members`; `blockUser`/`unblockUser` → `POST im.blockUser`; `saveUserPreferences` → `POST users.setPreferences`; `license:getModules` → `GET licenses.info`; `e2e.*` → `/v1/e2e.*`.

**Nieobecne w dokumencie nie znaczy, że działają.** Mobile 4.80 nadal wywołuje część z nich (`methodCallWrapper('getUsersOfRoom'…)` itd.) [kod: M:app/lib], ale na 9.x przechodzi na ścieżki REST przez `compareServerVersion`. Nie kopiuj wywołań DDP z mobile bez sprawdzenia.

### 3.3 `method.call` po REST [serwer]

`POST /api/v1/method.call/<m>` z body `{"message":"<EJSON {msg:'method',id,method,params}>"}` działa tylko dla metod Meteora (`UserPresence:away` → 200, `{"message":"{\"msg\":\"result\",\"id\":\"1\",\"result\":false}","success":true}`). **Strumienie (`stream-*`) nie są osiągalne** (400, 404 w środku), a usunięte metody dają 400. Nie używać w nowym kliencie [serwer, kod: S:CHANGELOG 9.1.0 #43281].

### 3.4 Wniosek architektoniczny

- **REST:** wszystkie operacje (wysyłka, edycja, historia, odczyt, członkostwo, profile, pliki) i dosynchronizowanie (`subscriptions.get`, `rooms.get`, `chat.syncMessages`).
- **DDP:** (a) subskrypcje strumieni, (b) `UserPresence:online|away` dla bezczynności i tła, (c) `stream-notify-room` `<rid>/user-activity` dla pisania, (d) opcjonalnie `setUserStatus` (lepiej REST `users.setStatus`, bo ma inne limity).
- Połączenie DDP jest potrzebne, żeby użytkownik był „online” (§5) i żeby desktop/web dostawał powiadomienia `notification`. Na mobile powiadomienia w tle idą przez push (inny temat).

---

## 4. Strumienie

### 4.1 Format ogólny [kod: P:streamer/src/streamer.module.ts, P:ddp-server/src/streams/StreamAdapter.ts; serwer]

Subskrypcja:

```json
{"msg":"sub","id":"s1","name":"stream-<nazwa>","params":["<eventName>",{"useCollection":false,"args":[]}]}
```

Drugi parametr może być też `false` [kod: `_publish` akceptuje boolean]. Przy `useCollection:true` serwer dosyła `added` `{eventName}` (zgodność wsteczna, niepotrzebne). Pusty `eventName` daje `nosub invalid-event-name` (poza `stream-user-presence`). Brak prawa odczytu daje `nosub not-allowed`.

Zdarzenie (identyczne dla wszystkich strumieni poza `stream-user-presence`):

```json
{"msg":"changed","collection":"stream-<nazwa>","id":"id","fields":{"eventName":"<eventName>","args":[…]}}
```

- **Zdarzenie nie zawiera id subskrypcji.** Routing robi się po (`collection`, `fields.eventName`). Dwie subskrypcje tego samego `eventName` oznaczają 2 kopie każdej ramki [serwer `t05`: 3 kopie = 2 suby + `__my_messages__`]. Po `unsub` jednej z nich kopie spadły do 1.
- `id` ma zawsze wartość `"id"` (poza `stream-user-presence`, gdzie `id` = uid).
- Zapis (tylko tam, gdzie jest `allowWrite`): `{"msg":"method","method":"stream-<nazwa>","params":["<eventName>", ...args]}`. Wynik zawsze bez `result` i bez błędu, nawet przy odmowie.
- Serwer nie odsyła zapisu na to samo połączenie (`retransmitToSelf=false`). Inne połączenia tego samego użytkownika zapis dostaną.
- Po wyrzuceniu z pokoju subskrypcja `stream-room-messages` dla tego pokoju jest po cichu usuwana na serwerze, bez `nosub` [serwer `t09`, kod: notifications.module.ts `_afterPublish`]. Klient powinien sam ją zdjąć po `subscriptions-changed removed`.

### 4.2 Tabela strumieni i zdarzeń

Kolumna „Uprawnienie odczytu” pochodzi z [kod: P:streamer/src/notifications.module.ts `configure()`]. „Status” określa, czy zdarzenie zaobserwowano na żywo.

| Strumień | eventName | Odczyt | args (kształt) | Status |
|---|---|---|---|---|
| `stream-room-messages` | `<rid>` | `canReadRoom` (publiczny kanał bez członkostwa: OK; prywatny bez członkostwa: `nosub`) | `[IMessage]` | [serwer] |
| | `__my_messages__` | zalogowany | `[IMessage, {roomParticipant:bool, roomType:"c"\|"p"\|"d"\|…, roomName?}]`; zdarzenie przychodzi dla każdego pokoju, do którego user **ma dostęp** | [serwer] |
| `stream-notify-room` | `<rid>/user-activity` | `canAccessRoom` | `[username, activities[], extras{}]`; activities: `user-typing`, `user-recording`, `user-uploading`, `user-playing` | [serwer] |
| | `<rid>/deleteMessage` | jw. | `[{_id}]` | [serwer] |
| | `<rid>/deleteMessageBulk` | jw. | `[{rid, excludePinned, ignoreDiscussion, ts:{$gt:{$date},$lt:{$date}}, users:[], ids?:[…], filesOnly?, replaceFileAttachmentsWith?, showDeletedStatus?}]`; **`ids` ma pierwszeństwo przed `ts`** | [serwer] |
| | `<rid>/messagesRead` | jw. | `[{until:{$date}, tmid?}]`; tylko przy `Message_Read_Receipt_Enabled` (funkcja EE) | [kod: S:ee/server/lib/message-read-receipt/ReadReceipt.ts]; nie wystąpiło [serwer] |
| | `<rid>/videoconf` | jw. | `[callId]` | [kod: listeners.module.ts] |
| | `<rid>/e2e.keyRequest` | jw. | `[data]` (prośba o klucz E2E pokoju) | [kod] |
| | `<rid>/messagesImported` | jw. | `[null]` | [kod] |
| | `<rid>/typing` | jw. | stary format `[username, bool]`; **serwer go już nie emituje i nie przyjmuje zapisu** | [serwer: zapis zignorowany] |
| `stream-notify-user` | `<uid>/…` | tylko własny `uid` (cudzy: `nosub not-allowed`) | | |
| | `/rooms-changed` | | `["inserted"\|"updated"\|"removed", IRoom]` | [serwer: inserted, updated] |
| | `/subscriptions-changed` | | `["inserted"\|"updated", ISubscription]` albo `["removed", {_id, rid, u, t, …}]` | [serwer: wszystkie trzy] |
| | `/notification` | | `[{title, text, duration?, payload:{_id, rid, tmid?, sender:{_id,username,name}, type, message:{msg, t?, content?}, name, audioNotificationValue?}}]` | [serwer] |
| | `/message` | | `[IMessage]` efemeryczna od `rocket.cat` (`private:true`, `_id` = UUID) | [serwer: `/invite` nieistniejącego usera] |
| | `/userData` | | `[{type:"updated", id, diff:{…}, unset:{…}}]`, `{type:"inserted", id, data}`, `{type:"removed", id}` | [serwer: zmiany statusu] |
| | `/force_logout` | | `[sessionId?]` | [kod]; nie dotarło przed zamknięciem [serwer] |
| | `/uiInteraction` | | `[UiKit.ServerInteraction]` (aplikacje, modale) | [kod] |
| | `/video-conference` | | `[{action, params:{callId, uid, rid}}]` | [kod] |
| | `/media-signal` | | `[ServerMediaSignal]` (VoIP 9.x) | [kod] |
| | `/calendar`, `/banners`, `/updateInvites`, `/call.hangup` (`[{roomId}]`), `/departmentAgentData` | | | [kod] |
| | `/e2ekeyRequest`, `/webrtc`, `/otr` | | **martwe**: nikt w 9.1.2 ich nie emituje (zostały tylko w typach i starej dokumentacji) | [kod: grep] |
| `stream-notify-logged` | `user-status` | zalogowany | `[[uid, username, statusCode, statusText, name, roles[], statusSource?, statusExpiresAt?]]` (kod 0..3, §5). **Dotyczy wszystkich userów serwera** | [serwer] |
| | `updateAvatar` | | `[{username, etag}]` albo `[{rid, etag}]` | [serwer] |
| | `roles-change` | | `[{type:"added"\|"removed"\|"changed", _id:<nazwa roli>, u:{_id,username,name}, scope?:<rid>}]`; uwaga: `u.name` bywał nazwą wykonującego zmianę | [serwer] |
| | `permissions-changed` | | `[clientAction, {_id, roles[], …}]` | [kod]; nie testowane (zmiana globalna) |
| | `updateEmojiCustom` / `deleteEmojiCustom` | | `[{emojiData:{_id?, name, aliases[], extension, etag?, newFile?}}]`; przy tworzeniu przychodzą **2** update | [serwer] |
| | `updateCustomUserStatus` / `deleteCustomUserStatus` | | `[{userStatusData:{_id, name, statusType}}]` | [serwer] |
| | `Users:Deleted` | | `[{userId, messageErasureType:"Delete"\|"Unlink", replaceByUser?}]` | [serwer] |
| | `Users:NameChanged` | | `[{_id, name, username}]`; **w 9.1.2 nic go nie emituje** (zmiana nazwy nie wysłała zdarzenia) | [serwer, kod: brak `broadcast('user.nameChanged')`] |
| | `private-settings-changed` | tylko z `view-privileged-setting` / `edit-privileged-setting` / `manage-selected-settings` | `[clientAction, ISetting]` | [serwer: zwykły user dostaje `nosub`] |
| | `banner-changed` (`new-banner` przestarzały), `omnichannel.priority-changed`, `deleteCustomUserStatus` | | | [kod] |
| `stream-notify-all` | `public-settings-changed` | **każdy, także niezalogowany** | `[clientAction, {_id, value, properties?, enterprise?, requiredOnWizard?, editor?}]` | [kod]; sub OK bez logowania [serwer] |
| | `public-info` | jw. | `[[nazwa, args]]` (agregat) | [kod] |
| | `license` | jw. | `[{preventedActions}]` lub `[]` | [kod] |
| | `updateCustomSound` / `deleteCustomSound` | jw. | `[{soundData}]` | [kod] |
| `stream-user-presence` | `""` + opcje `{added:[uid…], removed:[uid…]}` | zalogowany | specjalny format, §5.3 | [serwer] |
| `stream-roles` | `roles` | zalogowany | `[{type, ...IRole}]` | [kod]; nie wywołane |
| `stream-room-data` | `<rid>` | `canAccessRoom` | `[IRoom]` (pełny dokument przy każdej zmianie pokoju) | [serwer] |
| `stream-apps` | `apps` (i `app/added` itd.) | każdy | `[["app/added",[appId]]]` itd. | [kod] |
| `stream-video-conference` | `<callId>/updated` | członek rozmowy | `[]` | [kod] |
| `stream-notify-room-users` | (tylko zapis) `<rid>/video-conference`, `<rid>/userData` | odczyt: nikt | przekazuje do `notify-user` pozostałych członków | [kod] |
| omnichannel/admin: `stream-livechat-room`, `stream-livechat-inquiry-queue-observer`, `stream-canned-responses`, `stream-integrationHistory`, `stream-importers` | | uprawnienia livechat/admin | poza zakresem MVP | [kod] |

Przykład z serwera: nowa wiadomość, potem edycja i reakcja (fixture `stream-room-messages.json`):

```json
{"msg":"changed","collection":"stream-room-messages","id":"id","fields":{"eventName":"6b2ae13b…416","args":[{"_id":"8dBQSo8kRSLMYm4oz","rid":"6b2ae13b…416","msg":"hello from u2 …","ts":{"$date":1797972666947},"u":{"_id":"Rvpd7myyTobRNp26D","username":"r-ddp-u2","name":"DDP u2"},"_updatedAt":{"$date":1797972666951},"md":[{"type":"PARAGRAPH","value":[{"type":"PLAIN_TEXT","value":"hello from u2 …"}]}],"mentions":[],"channels":[],"urls":[]}]}}
… "msg":"edited …","editedAt":{"$date":1797972669188},"editedBy":{"_id":"Rvpd7myyTobRNp26D","username":"r-ddp-u2"} …
… "reactions":{":thumbsup:":{"usernames":["r-ddp-u2"]}} …
```

Kolejność dla odpowiedzi w wątku: najpierw rodzic z `tcount`, `replies[]`, `tlm`, potem odpowiedź z `tmid` (3 ms później) [serwer]. Wiadomości systemowe (`t`: `au`, `ru`, `room_changed_topic`, `subscription-role-added|removed`) przychodzą tym samym strumieniem [serwer].

Przykład `subscriptions-changed` po wzmiance (pole `unread` rośnie tylko przy wzmiankach lub w DM, §7.3):

```json
{"msg":"changed","collection":"stream-notify-user","id":"id","fields":{"eventName":"HTvrmpuR8zmExoXdm/subscriptions-changed","args":["updated",{"_id":"6b2ae13b…417","open":true,"alert":true,"unread":1,"userMentions":1,"groupMentions":0,"ts":{"$date":1797972283753},"rid":"6b2ae13b…416","name":"r-ddp-room","fname":"r-ddp-room","t":"c","u":{"_id":"HTvrmpuR8zmExoXdm","username":"r-ddp-u1","name":"DDP u1"},"ls":{"$date":1797972283753},"roles":["owner"],"_updatedAt":{"$date":1797972666954}}]}}
```

`rooms-changed` niesie pełny pokój z `lastMessage`, `lm`, `msgs`, `usersCount`, `topic`… DM zawiera dodatkowo `uids`, `usernames` i dziwne pole `_USERNAMES` [serwer]. Jedna akcja potrafi wygenerować 2 identyczne `rooms-changed` (np. zmiana tematu: aktualizacja pokoju + wiadomość systemowa) [serwer].

### 4.3 Minimalny zestaw subskrypcji dla klienta czatu (zalecenie)

Po każdym (re)loginie, w tej kolejności, łącznie około 12 `sub` na jedno połączenie, co mieści się w limitach:

1. `stream-notify-user`: `<uid>/subscriptions-changed`, `<uid>/rooms-changed`, `<uid>/notification`, `<uid>/message`, `<uid>/userData`, `<uid>/force_logout`, `<uid>/uiInteraction` (później: `video-conference`, `media-signal`, `calendar`, `banners`).
2. `stream-notify-logged`: `updateAvatar`, `roles-change`, `Users:Deleted`, `updateEmojiCustom`, `deleteEmojiCustom`, `updateCustomUserStatus`, `deleteCustomUserStatus`, `permissions-changed`. `user-status` subskrybuj tylko świadomie, bo przy dużym serwerze płynie strumień statusów wszystkich (§5.3).
3. `stream-notify-all`: `public-settings-changed` (można przed logowaniem).
4. `stream-user-presence` z listą uid widocznych na ekranie (DM + otwarty pokój), §5.3.
5. Dla **otwartego** pokoju (i ewentualnie ostatnich N, N ≤ 5): `stream-room-messages <rid>`, `stream-notify-room <rid>/user-activity`, `<rid>/deleteMessage`, `<rid>/deleteMessageBulk`, opcjonalnie `<rid>/messagesRead` i `<rid>/videoconf`. Po zamknięciu pokoju zrób `unsub`.
6. Alternatywa dla punktu 5 przy obserwacji wielu pokoi: jedna subskrypcja `stream-room-messages __my_messages__` z filtrem `roomParticipant==true`. Uwaga na koszt w dużych instancjach, bo przychodzą wszystkie publiczne kanały. Usunięć i tak nie obejmuje.

---

## 5. Obecność (presence)

### 5.1 Model [kod: EE:presence/src/Presence.ts, P:ddp-server/src/trackPresence.ts, S:ee/server/startup/presence.ts; serwer `t04b`, `t09`]

- Działa w monolicie niezależnie od licencji (`registerEEBroker` w trybie nie-mikroserwisowym ładuje `./presence`) [kod: S:ee/server/startup/index.ts:29].
- `login` przez DDP dodaje połączenie (`status: online`) do `usersSessions`. Rozłączenie albo `logout` je usuwa. Każda ramka od klienta odświeża `_updatedAt` połączenia (throttle 30 s). **Reaper** usuwa połączenia nieodświeżone od **5 min**. Jeśli serwer przy aktywności nie znajdzie połączenia, zamyka gniazdo (klient powinien się połączyć ponownie).
- Status wynikowy [serwer]: ≥1 połączenie `online` → `online` (1); wszystkie połączenia `away` → `away` (2); brak połączeń → `offline` (0). Status ręczny (`busy` (3), `away`, `offline`/niewidoczny) nadpisuje status z połączeń, ale **tylko gdy istnieje połączenie**. Bez połączenia zawsze 0.
- Zmierzona sekwencja (2 połączenia u3): login → `[u3,1]`; `UserPresence:away` na C1 → bez zmiany (nadal 1, REST `users.presence` = `online`); `away` na C2 → `[u3,2]`; zamknięcie C1 → bez zmiany; zamknięcie C2 → `[u3,0]` (~0,7 s po zamknięciu) [serwer].
- `setUserStatus('online','')` (i REST `users.setStatus online` bez tekstu) czyści stan ręczny i wraca do statusu z połączeń [kod: Presence.ts `setStatus`].
- Kody: `0 offline`, `1 online`, `2 away`, `3 busy` [kod: P:streamer/src/listeners.module.ts `STATUS_MAP`].

### 5.2 API

| Cel | Wywołanie | Uwagi |
|---|---|---|
| Ręczna zmiana statusu | REST `POST users.setStatus {"status":"busy","message":"focus"}` (opcjonalnie `expiresAt`) albo DDP `setUserStatus [status, text]` | DDP: limit 1/s |
| Bezczynność / tło (per połączenie) | DDP `UserPresence:away` / `UserPresence:online` | mobile: tło → away, powrót → online [kod: M:app/sagas/state.ts]; web: away po 60 s bez aktywności, debounce 1 s, po reconnect ponownie wysyła away, jeśli nadal bezczynny [kod: S:client/lib/userPresence.ts] |
| Odczyt statusów | REST `GET users.presence?ids=<uid1>,<uid2>` (mobile) lub `ids[]=…` [serwer: działa] | `{"users":[{"_id","username","name","status":"online","statusText":""}],"full":false,"success":true}`; brak usera w liście = offline |
| Jeden użytkownik | `GET users.getPresence?userId=` | `{"presence":"busy","success":true}` [serwer] |
| Zmiany na żywo | `stream-user-presence` (§5.3) | zalecane |
| Własny status | `stream-notify-user <uid>/userData` | `{"type":"updated","id":…,"diff":{"status":"busy","statusText":"focus","statusSource":"manual"},"unset":{"statusExpiresAt":1}}` [serwer] |

### 5.3 `stream-user-presence` [kod: P:streamer/src/StreamPresence.ts; serwer]

```json
→ {"msg":"sub","id":"p1","name":"stream-user-presence","params":["",{"added":["uidA","uidB"]}]}
← {"msg":"ready","subs":["p1"]}
→ {"msg":"sub","id":"p2","name":"stream-user-presence","params":["",{"added":["uidC"],"removed":["uidA"]}]}
← {"msg":"nosub","id":"p2"}          // [kod] kolejne suby tylko modyfikują listę „głównej” subskrypcji i od razu się kończą
← {"msg":"changed","collection":"stream-user-presence","id":"Rvpd7myyTobRNp26D","fields":{"uid":"Rvpd7myyTobRNp26D","args":[["r-ddp-u2",3,"focus","manual",null]],"eventName":"Rvpd7myyTobRNp26D"}}
```

- `args[0]` = `[username, statusCode, statusText, statusSource, statusExpiresAt]`.
- Zdarzenie przychodzi tylko przy zmianie. Stan początkowy pobierz przez `users.presence`, a **potem** dopisz uid do subskrypcji (tak robi mobile [kod: M:app/lib/methods/getUsersPresence.ts]). Kolejność odwrotna, czyli najpierw sub, potem REST, eliminuje okno wyścigu.
- Każda modyfikacja listy to nowy `sub`, który liczy się do limitu 40/40 s dla tej nazwy. Grupuj zmiany (mobile: batch co 2 s).
- Nie trzeba `unsub` dla „dodatkowych” subów. Lista żyje do zamknięcia gniazda, więc po reconnect trzeba ją założyć od nowa.
- EE „widoczność statusu” może ukrywać statusy (wysyła wtedy kod 0) [kod: StatusVisibilityGate.ts].
- Alternatywa `stream-notify-logged user-status` (komentarz w kodzie mówi, że żaden klient tego nie używa) przesyła statusy **wszystkich** użytkowników [serwer: widzieliśmy statusy innych agentów]. Nie używać.

### 5.4 Limit obecności w CE [kod: EE:presence/src/Presence.ts]

- `MAX_CONNECTIONS = 200` (suma połączeń wszystkich instancji, liczona przez `InstanceStatus` co ≤30 s). Bez licencji (`unlimited-presence` lub `scalability`) przekroczenie ustawia `Presence_broadcast_disabled=true` i przestaje rozgłaszać `presence.status`. Znikają wtedy `stream-user-presence`, `user-status` i statusowe `userData`.
- Klient: czytaj publiczne ustawienie `Presence_broadcast_disabled` (i jego zmiany przez `public-settings-changed`). Gdy `true`, ukryj kropki statusu (mobile wtedy nie odpytuje obecności) [kod: M:app/lib/methods/getUsersPresence.ts:58].
- [niepotwierdzone na żywo: test >200 połączeń mógłby zaszkodzić współdzielonemu serwerowi]

---

## 6. Wskaźnik pisania (typing) [serwer `t04b`, kod: notifications.module.ts, S:client/lib/UserAction.ts]

Wysyłanie (DDP, bo REST nie ma odpowiednika [kod: brak w S:server/api/v1]):

```json
→ {"msg":"method","id":"m28","method":"stream-notify-room","params":["<rid>/user-activity","<username>",["user-typing"],{}]}
← {"msg":"result","id":"m28"}
… stop:
→ {"msg":"method","id":"m29","method":"stream-notify-room","params":["<rid>/user-activity","<username>",[],{}]}
```

W wątku dodaj `extras = {"tmid": "<id wątku>"}` (web tak robi; odbiorca grupuje po `tmid || rid`).

Odbiór (subskrypcja `stream-notify-room` `<rid>/user-activity`):

```json
{"msg":"changed","collection":"stream-notify-room","id":"id","fields":{"eventName":"<rid>/user-activity","args":["r-ddp-u2",["user-typing"],{}]}}
{"msg":"changed","collection":"stream-notify-room","id":"id","fields":{"eventName":"<rid>/user-activity","args":["r-ddp-u2",[],{}]}}
```

Zasady i pułapki:
- Drugi parametr **musi** być równy `username` zalogowanego (albo `name`, gdy ustawienie `UI_Use_Real_Name=true`). Inaczej serwer po cichu odrzuca zapis [serwer: podszycie pod u1 zignorowane].
- Stary event `<rid>/typing` (`[username, true]`) jest ignorowany przy zapisie i nie jest emitowany [serwer].
- Każde zdarzenie przychodzi dokładnie raz na subskrypcję (bez duplikatu z `room.user-activity`) [serwer].
- Nadawca nie dostaje echa na tym samym połączeniu, ale **dostaje je na innych swoich urządzeniach**. Filtruj własny `username`.
- Algorytm jak w web: przy pisaniu `start` z debounce 500 ms; ponawiaj co 5 s, dopóki trwa pisanie; `stop` (lista pusta) po wysłaniu, wyczyszczeniu pola albo 15 s bezczynności. Odbiorca wygasza wskaźnik po **15 s** bez odświeżenia [kod: S:client/lib/UserAction.ts TIMEOUT=15000, RENEW=5000].
- Limit: zapisy `stream-notify-room` mają ten sam limit 40/40 s na połączenie co suby tej nazwy (41. zapis odrzucony) [serwer]. Ta sama wartość nie oznacza wspólnego licznika. Klucz reguły zawiera `type` (`method`/`subscription`), więc zapisy i suby liczą się osobno [kod: S:server/startup/rateLimiter.js `configConnectionByMethod`; serwer, weryfikacja: po 40 subach `stream-notify-room` (41. i 42. dały `too-many-requests`) zapisy `user-activity` na tym samym połączeniu dalej przechodziły]. Przy ponawianiu co 5 s nie ma ryzyka, ale nie wysyłaj na każde naciśnięcie klawisza.
- Pisanie liczy się też jako aktywność dla obecności.
- Po reconnect wyczyść wszystkie wskaźniki (mobile `clearUserTyping`) [kod: M:app/lib/methods/subscriptions/room.ts:103].

---

## 7. Kolejność, duplikaty, luki, dosynchronizowanie

### 7.1 Pomiary [serwer `t05`, `t06`]

- Wysyłka REST przez u1 z subskrypcją u1 na pokój: zdarzenie przyszło 0–3 ms **po** odpowiedzi HTTP w 12/12 próbach. Kolejność ramek za każdym razem: `subscriptions-changed` → (`rooms-changed` ↔ `stream-room-messages`, zmienna) → `__my_messages__`.
- 30 równoległych wysyłek: 30/30 dotarło, 10 inwersji względem `ts`.
- Podwójna subskrypcja tego samego pokoju daje 2 kopie. `__my_messages__` daje trzecią.
- Po zerwaniu i ponownym połączeniu: 0 ramek do czasu ponownej subskrypcji. Zmiany z luki (2 nowe, 1 edycja, 1 usunięcie) w całości zwrócił REST `chat.syncMessages`.

### 7.2 REST do dosynchronizowania [serwer `t06`, kod: S:server/api/v1/chat.ts:726, S:server/publications/messages.ts]

| Endpoint | Parametry | Odpowiedź |
|---|---|---|
| `GET subscriptions.get?updatedSince=<ISO>` | bez parametru: pełna lista | `{"update":[ISubscription],"remove":[{_id,_deletedAt,…}],"success":true}` |
| `GET rooms.get?updatedSince=<ISO>` | jw. | `{"update":[IRoom],"remove":[…],"success":true}` |
| `GET chat.syncMessages?roomId=&lastUpdate=<ISO>` | bez stronicowania (**brak limitu**) | `{"result":{"updated":[IMessage…],"deleted":[{"_id","_deletedAt":"ISO"}]},"success":true}` |
| `GET chat.syncMessages?roomId=&type=UPDATED&next=<ms>&count=N` | kursor: `next` lub `previous` = string z ms `_updatedAt`; `$gt` / `$lt` ostre | `{"result":{"updated":[…],"deleted":[],"cursor":{"next":null\|"ms","previous":"ms"}}}` |
| `GET chat.syncMessages?roomId=&type=DELETED&next=<ms>&count=N` | jw. po `_deletedAt` | `{"result":{"updated":[],"deleted":[…],"cursor":{…}}}` |
| brak `lastUpdate` i `type` | | 400 `error-param-required` |

Uwagi:
- `updated` przy `lastUpdate` jest posortowane po `ts` malejąco. Przy kursorze `UPDATED` rosnąco po `_updatedAt` [kod].
- `type=UPDATED` **bez** `next` zwraca puste listy (obserwacja w 01-rest-i-logowanie.md). Zawsze podawaj `next` (ms ostatnio znanego `_updatedAt`) [serwer: z `next` działa]. Przyczyna: bez kursora zapytanie trafia do `getChannelHistory`, a endpoint odrzuca jego wynik [kod: S:server/publications/messages.ts `getMessageHistory`].
- Kursor `next` to `$gt` po ms, więc wiadomości z identycznym `_updatedAt` na granicy strony mogą zginąć. Dawaj zakładkę (`next = watermark - 2000`) i deduplikuj po `_id`.
  - **POPRAWKA (weryfikacja):** zakładka na starcie nie wystarcza. `cursor.next` to `_updatedAt` **ostatniego zwróconego** rekordu, więc remis może wypaść na granicy **każdej** kolejnej strony.
  - Na żywo `type=UPDATED` po kursorach dał 124/130 (`count=3`), 128/130 (`count=7`) i 129/130 (`count=13`). `next = cursor.next - 1` z deduplikacją dał 130/130 [serwer].
- `deleted` pochodzi z kolekcji kosza. **`rooms.cleanHistory` jest w niej widoczne** (sprawdzone: 40 usuniętych dało 40 rekordów w `deleted` przy `lastUpdate`) [serwer, weryfikacja].
  - Wszystkie 40 dostały **identyczny `_deletedAt`**, więc `type=DELETED` z `count<40` zwraca tylko pierwszą stronę i staje w miejscu. `next-1` nie pomaga [serwer].
  - Zdarzenie `deleteMessageBulk` przyszło na żywo.
- Usunięcia, których `deleted` nie zobaczy [kod: S:server/lib/messages/deleteMessage.ts, Messages.findForUpdates]:
  - rodzic wątku (`tcount>0`) i każda wiadomość przy `Message_ShowDeletedStatus=true`: przychodzą w `updated` jako `t:"rm"` [serwer: rodzic wątku];
  - przy `Message_KeepHistory=true` (bez ShowDeletedStatus) wiadomość dostaje `_hidden:true` i znika z obu list. Usunięcie z czasu rozłączenia jest wtedy niewidoczne dla delty [kod, niepotwierdzone na żywo: ustawienie globalne].
- `updated` zawiera **odpowiedzi w wątkach i ukryte typy systemowe**. Filtruj po stronie klienta, zanim wstawisz je do osi czasu pokoju [kod].
- **Zalecenie po weryfikacji:** do zasypania luki po reconnect używaj `lastUpdate=<ISO(watermark-2s)>`. Ta ścieżka jest kompletna i odporna na remisy, ale nie ma limitu. Kursorów używaj tylko z `next-1`, deduplikacją i fallbackiem na `lastUpdate`, gdy strona nie wnosi nowych `_id`.
- **`subscriptions.get?updatedSince` nie zwraca subskrypcji, której dokument się nie zmienił.** Nowa zwykła wiadomość w kanale przy `alert:true` nie zmienia subskrypcji (`unread` liczy tylko wzmianki i DM przy domyślnym `Unread_Count`), więc brak zdarzenia i brak delty [serwer `t06b`]. Stan „nieprzeczytane” licz z `room.lm > subscription.ls` (lub `alert`). Licznik pokazuj z `unread`.
- Wszystkie znaczniki czasu porównuj w czasie **serwera**. Watermark = max `_updatedAt` z odebranych danych, nie zegar klienta. Serwer odrzuca `ts` klienta różniący się o >60 s (`error-message-ts-out-of-sync`) [kod: S:server/meteor-methods/messages/sendMessage.ts]. Zegar serwera daje `GET /_timesync`, który zwraca same ms jako tekst, np. `1797973474063` [serwer, kod: M:app/lib/services/getServerTimeSync.ts], albo nagłówek `Date`.

### 7.3 Co robi mobile (referencja) [kod: M:app/lib/methods/loadMissedMessages.ts, subscriptions/room.ts, sagas/rooms.ts, sagas/state.ts, services/socketHealth.ts]

- Lista pokoi: przy starcie i (re)connect `subscriptions.get` + `rooms.get` z `updatedSince = roomsUpdatedAt` (zapamiętane), potem strumień `notify-user` (debounce aktualizacji).
- Otwarty pokój: subskrypcje per pokój. Na `close` i `connected` wywołuje `loadMissedMessages` od `sub.lastOpen`: `chat.syncMessages type=UPDATED` i `type=DELETED` z `next`, `count=50`, rekurencyjnie po `cursor.next`; kursor przesuwa dopiero po przejściu wszystkich stron. Pokój bez kursora ładuje zwykłą historią. **Uwaga (weryfikacja):** ta metoda dziedziczy błąd remisów na granicy stron (§7.2), więc nie kopiuj jej 1:1.
- Powrót z tła: `recoverSocket()`. Jeśli gniazdo wygląda na połączone, sonda ping z timeoutem 2 s; brak pong → `reopenNow()`. Potem `UserPresence:online`. Przejście w tło: `UserPresence:away`. Gniazda nie zamyka.
- SDK reconnect co 5 s (20 s w trybie dev) [kod: M:app/lib/services/sdk.ts:45].

---

## 8. Limity [serwer `t07`, kod: S:server/startup/rateLimiter.js, S:server/settings/rate.ts]

| Reguła (ustawienie) | Domyślnie | Na serwerze testowym | Klucz |
|---|---|---|---|
| `DDP_Rate_Limit_IP_*` | 120000 / 60 s | wyłączone | IP (poza 127.0.0.1) |
| `DDP_Rate_Limit_User_*` | 1200 / 60 s | wyłączone | userId |
| `DDP_Rate_Limit_Connection_*` | 600 / 60 s | wyłączone | połączenie |
| `DDP_Rate_Limit_User_By_Method_*` | 20 / 10 s; dla `stream-*` ×4 = 80 / 40 s | **włączone** (21. wywołanie przez 3 połączenia odrzucone) | user + nazwa |
| `DDP_Rate_Limit_Connection_By_Method_*` | 10 / 10 s; dla `stream-*` ×4 = **40 / 40 s** | **włączone** (11. metoda, 41. sub, 41. zapis odrzucone) | połączenie + nazwa |
| `login` (Meteor accounts) | 5 / 10 s | 6. odrzucone | połączenie |
| `setUserStatus` | 1 / 1 s | potwierdzone | user |
| `followMessage`/`unfollowMessage` | 5 / 5 s | — | |

- Liczone są zarówno metody, jak i subskrypcje (`type` = `method` | `subscription`), osobno per nazwa. Nazwa dla subskrypcji to np. `stream-notify-room`, niezależnie od `eventName`. 40 subów `stream-notify-room` (np. 8 pokoi × 5 eventów) wyczerpuje limit na 40 s, a `stream-notify-user` nadal działa [serwer].
- Odmowa subskrypcji: `nosub` z `error:"too-many-requests"` i `details.timeToReset` (ms). Klient musi wtedy ponowić sub po `timeToReset`, bo inaczej po cichu traci zdarzenia.
- Opcjonalne spowolnienie `RATE_LIMITER_SLOWDOWN_RATE` opóźnia odpowiedź [kod].
- Twardego limitu liczby subskrypcji na połączenie nie ma. `Session.setMaxListeners(50)` daje tylko ostrzeżenie w logu serwera przy >50 subskrypcjach [kod: P:ddp-server/src/Session.ts, Publication.ts].
- Testy obsługi 429/too-many-requests dla limitów ogólnych: `RC_RATE_LIMITER=true` w `.env` (README serwera).

---

## 9. Platformy i tło

| Platforma | Zachowanie gniazda | Zalecenie |
|---|---|---|
| iOS | po kilku sekundach w tle aplikacja zostaje zawieszona i gniazdo zamarza (TCP wisi albo jest zamknięte przez system). Serwer po 30 s ciszy pinguje, po 60 s zamyka 4000, wtedy status przechodzi na offline (przy jedynym połączeniu) [kod Session.ts + Presence; zachowanie iOS: niepotwierdzone na urządzeniu] | w `paused`: `UserPresence:away`, potem zamknij gniazdo sam (np. po 5–10 s, w ramach background task). Powiadomienia przez push. W `resumed`: nowe połączenie, resume, pełna synchronizacja (§11). Nie ufaj stanowi `connected` po powrocie: sonda `ping` z id, timeout 2–3 s |
| Android | gniazdo może żyć dłużej, ale Doze/App Standby odcina sieć. Bez foreground service brak gwarancji [niepotwierdzone na urządzeniu] | jak iOS. Opcjonalnie trzymaj gniazdo do ~1 min w tle (krótkie przełączenia aplikacji), potem zamknij |
| Web | karta w tle: timery JS dławione (Chrome: ≥1 s, po 5 min nawet 1/min), WebSocket i `onmessage` działają [niepotwierdzone na żywo] | odpowiadaj na ping serwera (to wystarcza). Własny watchdog oprzyj na czasie ostatniej ramki, nie na interwale. `visibilitychange` → `UserPresence:away/online`. `online`/`offline` z `window` → natychmiastowy reconnect |
| Desktop (Win/Linux/macOS) | jak IO Dart. Uśpienie systemu zrywa TCP bez FIN | wykrywaj „skok czasu” (różnica zegara monotonicznego vs ściennego) i zmianę sieci (`connectivity_plus`) → sonda / reconnect |

Flutter: `web_socket_channel` (`WebSocketChannel.connect`) działa na wszystkich 6 platformach. `IOWebSocketChannel(pingInterval:)` nie zastąpi DDP ping/pong (§1.4), ale może szybciej wykryć martwy TCP na IO. Na web nagłówków ustawić się nie da i nie trzeba.

---

## 10. Automat stanów połączenia (propozycja)

```text
Stany: Disconnected, Connecting, Handshaking, Authenticating, Subscribing, Syncing, Live,
       Backoff(n), Suspended (tło mobile), LoggedOut (terminalny), Closed (świadome zamknięcie)

Disconnected --start/foreground/networkUp--> Connecting
Connecting   --ws.onOpen: send connect (natychmiast)--> Handshaking
Connecting   --błąd/timeout 10s--> Backoff
Handshaking  --"connected"--> Authenticating (send login{resume}); ping → pong dozwolony od teraz
Handshaking  --timeout 10s / close--> Backoff
Authenticating --result ok--> Subscribing
Authenticating --error 401/403--> LoggedOut (wyczyść token, pokaż login, zamknij gniazdo)
Authenticating --too-many-requests--> Backoff(min = timeToReset)
Authenticating --inny błąd/timeout 15s--> Backoff
Subscribing  --wszystkie ready lub nosub (not-allowed zaloguj, too-many-requests: zaplanuj retry)--> Syncing
Syncing      --REST delta ok--> Live (backoff.reset())
Syncing      --REST 401--> LoggedOut
Syncing      --REST inny błąd--> Live + retrySync za 5s (gniazdo działa, nie zrywaj)
Live         --brak jakiejkolwiek ramki 35s--> wyślij {"msg":"ping","id":X}; brak pong w 10s --> Backoff
Live         --close (dowolny kod, w tym 4000/1005/1002)--> Backoff
Live         --app paused (mobile)--> Suspended (UserPresence:away; timer zamknięcia 5-10s → Closed)
Suspended    --resumed--> jeśli gniazdo otwarte: sonda ping 2s → ok: UserPresence:online + Syncing; brak: Connecting
Backoff(n)   --po delay = min(30s, 1s·2^n)·rand(0.8..1.2)--> Connecting
Backoff(n)   --networkUp/foreground/użytkownik "ponów"--> Connecting (natychmiast)
*            --logout użytkownika--> Closed (REST logout, potem ws.close(1000))
```

Inwarianty:
- Jedno gniazdo na konto (serwer). Generacja połączenia (`connEpoch++`) przy każdym Connecting. Ramki i timery ze starej epoki są ignorowane.
- Rejestr subskrypcji to **pożądany stan** (`Set<(name, eventName, opts)>`) niezależny od gniazda. Przy Subscribing zakładany od nowa. Mapowanie zdarzeń po (`collection`, `eventName`), nie po id suba.
- Metody w locie przy zerwaniu: odrzuć (`ConnectionLost`). Nie ponawiaj automatycznie poza idempotentnymi (`UserPresence:*`, zapis typing nie ma sensu po reconnect).
- `ping` z serwera: odpowiedz `pong` (z tym samym `id`, jeśli był) **dopiero po `connected`**.
- Każda odebrana ramka aktualizuje `lastInboundAt`. Watchdog liczy na zegarze monotonicznym.

---

## 11. Algorytm synchronizacji (odporny na luki i duplikaty)

```dart
// Stan lokalny (per serwer + konto):
//   rooms[rid], subs[rid] z polem _updatedAt (czas serwera)
//   messages[_id] z polami ts, _updatedAt; tombstones[_id] = _deletedAt
//   wm.subs, wm.rooms : DateTime?        // watermark = max _updatedAt z danych serwera
//   wm.room[rid]      : int? (ms)        // ostatni _updatedAt wiadomości zsynchronizowany dla pokoju
const OVERLAP = Duration(seconds: 2);

Future<void> onLoggedIn() async {           // stan Subscribing -> Syncing
  buffering = true;                         // zdarzenia ze strumieni trafiają do bufora
  await subscribeAll(desired);              // NAJPIERW subskrypcje...
  await Future.wait([syncRoomList(), syncOpenRooms(), syncPresence()]);   // ...POTEM delta REST
  buffering = false; drain(buffer);         // zdarzenia nałożone idempotentnie po delcie
}

Future<void> syncRoomList() async {
  final since = wm.subs?.subtract(OVERLAP);
  final s = await rest.get('subscriptions.get', {if (since != null) 'updatedSince': since.toIso()});
  final r = await rest.get('rooms.get',         {if (since != null) 'updatedSince': since.toIso()});
  // POPRAWKA (weryfikacja): `s.remove` ma tylko {_id: <ID SUBSKRYPCJI>, _deletedAt}, bez `rid` [serwer].
  // Wcześniej było tu `deleteRoomLocal(x.rid ?? x._id)`, co podawało subId jako rid. Po wyrzuceniu
  // z pokoju (rooms.get nic wtedy nie zwraca) pokój zostawał na liście na zawsze.
  for (final x in s.update) { upsertSub(x); subIdToRid[x._id] = x.rid; }
  for (final x in s.remove) { final rid = subIdToRid.remove(x._id); if (rid != null) deleteRoomLocal(rid); }
  for (final x in r.update) upsertRoom(x); for (final x in r.remove) deleteRoomLocal(x._id);
  wm.subs = maxUpdatedAt([...s.update, ...r.update], fallback: wm.subs);   // nigdy zegar klienta
}

// POPRAWKA (weryfikacja): wcześniejsza wersja szła po cursor.next dla UPDATED i DELETED.
// Na żywo gubiła rekordy z identycznym _updatedAt na granicy KAŻDEJ strony (124/130 przy count=3),
// a po rooms.cleanHistory (identyczny _deletedAt dla całej partii) zwracała tylko pierwszą stronę usunięć.
// Ścieżka lastUpdate nie ma tych problemów (jedno zapytanie, $gt po _updatedAt i _deletedAt, bez limitu).
Future<void> syncRoomMessages(String rid) async {     // dla otwartych pokoi i pokoi z room.lm > lastKnownTs
  final from = wm.room[rid];
  if (from == null || serverNow - from > MAX_GAP) {   // brak cache albo luka za duża (np. > 7 dni)
    await resetRoomCache(rid); await loadLatestPage(rid); return;   // rooms.history, ustawia wm.room[rid]
  }
  final p = await rest.get('chat.syncMessages',
      {'roomId': rid, 'lastUpdate': iso(from - OVERLAP.inMilliseconds)});
  for (final m in p.updated) {
    if (m.tmid != null && m.tshow != true) { upsertThreadReply(m); continue; }   // updated zawiera odpowiedzi w wątkach
    if (isHiddenSystemType(m.t, room(rid))) continue;   // Hide_System_Messages / room.sysMes
    upsertMessage(m);                                   // t == 'rm' -> placeholder „usunięta” (rodzic wątku)
  }
  for (final d in p.deleted) tombstone(d._id, d._deletedAt);
  // wm.room jest przesuwany WYŁĄCZNIE tutaj, z danych tej odpowiedzi. Nie przesuwaj go zdarzeniami ze strumienia
  // (zwłaszcza __my_messages__, który nie niesie usunięć), bo usunięcie z luki wypadłoby przed watermark.
  wm.room[rid] = max(from, maxUpdatedAt(p.updated), maxDeletedAt(p.deleted));
}

// --- Zastosowanie zdarzeń (idempotentne, niezależne od kolejności i duplikatów) ---
void upsertMessage(Map m) {
  if (tombstones.containsKey(m['_id'])) return;              // usunięta: nie wskrzeszaj
  final old = messages[m['_id']];
  if (old != null && old.updatedAt.isAfter(m.updatedAt)) return;   // starsza wersja / duplikat
  messages[m['_id']] = m;                                    // widok sortuje po ts, nie po kolejności nadejścia
  if (m['tmid'] != null) markThreadDirty(m['tmid']);
}
void onEvent(String collection, String ev, List args) {
  if (buffering) { buffer.add((collection, ev, args)); return; }
  switch ((collection, ev)) {
    case ('stream-room-messages', '__my_messages__'):
      if (args.length > 1 && args[1]['roomParticipant'] != true) return;
      upsertMessage(args[0]);
    case ('stream-room-messages', _):           upsertMessage(args[0]);
    case ('stream-notify-room', final e) when e.endsWith('/deleteMessage'):  tombstone(args[0]['_id'], now);
    case ('stream-notify-room', final e) when e.endsWith('/deleteMessageBulk'): applyBulkDelete(args[0]); // ids albo ts+users+flags
    case ('stream-notify-user', final e) when e.endsWith('/subscriptions-changed'):
      args[0] == 'removed' ? deleteRoomLocal(args[1]['rid']) : upsertSub(args[1]);   // tu `rid` JEST w args[1] [serwer]
    case ('stream-notify-user', final e) when e.endsWith('/rooms-changed'):
      if (args[0] == 'removed') deleteRoomLocal(args[1]['_id']); else upsertRoom(args[1]);
    // … notification, message (efemeryczna: tylko w pamięci), userData (patch diff/unset na własnym userze)
  }
  advanceWatermarks(collection, args);        // tylko wm.subs (z subscriptions-changed/rooms-changed);
                                              // wm.room[rid] przesuwa wyłącznie syncRoomMessages (patrz wyżej)
}
```

Uwaga do `syncRoomMessages`: `lastUpdate` nie ma limitu odpowiedzi. W kodzie (`rc_rest` + `rc_data`) używamy stron
z kursorem cofniętym o 1 ms, z limitem liczby stron; po jego przekroczeniu albo gdy kursor nie robi postępu
(zmian o jednym czasie więcej niż mieści strona) pokój jest pobierany od nowa. Komplet zmian na żywym serwerze
sprawdza `packages/rc_rest/test/live_test.dart`.

Wysyłka z optymistycznym UI (spójna z §7.1):
1. Wygeneruj `_id` lokalnie (17 znaków, alfabet `23456789ABCDEFGHJKLMNPQRSTWXYZabcdefghijkmnopqrstuvwxyz`, jak Meteor `Random.id()`) i wstaw wiadomość jako `pending`.
2. `POST chat.sendMessage {"message":{"_id":…,"rid":…,"msg":…}}`.
3. Odpowiedź HTTP i zdarzenie strumienia mogą przyjść w dowolnej kolejności. Obie ścieżki robią `upsertMessage` po `_id` (zdejmują `pending`).
4. Timeout lub błąd sieci: `GET chat.getMessage?msgId=` przed ponowieniem (szczegóły w 01-rest-i-logowanie.md, pułapka 3).

Usuwanie: tombstone żyje co najmniej do końca następnej pełnej synchronizacji pokoju. Późne `changed` dla usuniętego `_id` jest wtedy ignorowane.

---

## 12. Rozbieżności z dokumentacją

- [dok: https://docs.rocket.chat/apidocs/notify-user-realtime.md] wymienia dla `stream-notify-user` eventy `message`, `otr`, `webrtc`, `notification`, `rooms-changed`, `subscriptions-changed` i przykład `params: ["user-id/webrtc", false]`. W 9.1.2 `otr` i `webrtc` nie są emitowane. Brakuje `userData`, `force_logout`, `uiInteraction`, `video-conference`, `media-signal` i innych [kod: listeners.module.ts].
- Strona `https://docs.rocket.chat/apidocs/realtime-api` zwraca 404, a `developer.rocket.chat/apidocs/*` przekierowuje 301 na `docs.rocket.chat` [dok, stan na 2026-12-22]. Opis metod DDP w sieci (`sendMessage`, `loadHistory`, `readMessages`…) jest nieaktualny wobec 9.0 [kod: CHANGELOG 9.0.0].
- Stare przykłady pisania używają `<rid>/typing` z `[username, true]`. W 9.x działa tylko `user-activity`.
- `stream-notify-logged` `Users:NameChanged` i `user-status` są opisywane jako żywe. Pierwszy jest martwy, drugi oznaczono w kodzie jako przestarzały (zastąpiony przez `stream-user-presence` od 4.1).

---

## 13. Niepotwierdzone / do sprawdzenia przy implementacji

- Zachowanie gniazda na prawdziwych urządzeniach iOS/Android w tle (czasy zawieszenia). Uzasadnione kodem serwera i mobile, bez testu na urządzeniu.
- `messagesRead`, `videoconf`, `e2e.keyRequest`, `uiInteraction`, `video-conference`, `media-signal`, `calendar`, `banners`, `force_logout` (ramka), `permissions-changed`, `public-settings-changed`, `stream-roles`: tylko z kodu. Wymagają EE, aplikacji, konfiguracji wideo albo zmian globalnych, których na współdzielonym serwerze nie robiłem.
- 2FA przy DDP `login` (`totp-required`) sprawdzone tylko w kodzie mobile.
- Wyłączenie rozgłaszania obecności przy >200 połączeniach: tylko z kodu.
- ~~Czy `chat.syncMessages DELETED` widzi wiadomości usunięte przez `rooms.cleanHistory`.~~ Rozstrzygnięte w weryfikacji: widzi przez `lastUpdate`. Kursor `DELETED` zatrzymuje się na pierwszej stronie, bo cała partia ma identyczny `_deletedAt` (§7.2).
- Usunięcia przy `Message_KeepHistory=true` (`_hidden`) są niewidoczne dla `chat.syncMessages` [kod]. Nie sprawdzone na żywo, bo to ustawienie globalne.
- Czy w trybie mikroserwisów (ddp-streamer) zachowanie jest identyczne. Według dokumentacji serwera tak, ale lista użytkownika wysyłana po loginie różni się polami [kod: docs/proposals/finish-moving-http-and-ddp-off-meteor.md].

---

## 14. Proponowany podział zadań dla agentów (realtime)

| ID | Zadanie | Wejście / kryterium akceptacji | Zależy od |
|---|---|---|---|
| RT-1 | `DdpCodec`: EJSON (`$date`↔`DateTime` UTC, `$binary`), modele ramek (connect/connected/ping/pong/method/result/updated/sub/ready/nosub/changed/added/removed), `DdpError` (error int\|String, reason, details.timeToReset) | testy jednostkowe na `test/fixtures/ddp/handshake.json`, `errors-and-limits.json`, `login.json`; brak `result` = null | — |
| RT-2 | `DdpTransport` na `web_socket_channel`: URL z `http(s)`→`ws(s)` + `/websocket`, `connect` w `onOpen`, pong po `connected`, watchdog 35 s + sonda 10 s, epoka połączenia | test z fałszywym serwerem: ping przed connected nie wywołuje pong; zamknięcie 4000 → stan Backoff | RT-1 |
| RT-3 | Automat stanów §10 + backoff z jitterem + wyzwalacze (network, lifecycle, ręczne) | testy przejść, w tym 401 → LoggedOut, too-many-requests → opóźnienie | RT-2 |
| RT-4 | `SubscriptionRegistry`: stan pożądany, odtwarzanie po reconnect, router po (collection, eventName), dedup kopii, ponawianie po `too-many-requests`, unsub przy zamknięciu pokoju | fixtures `stream-*.json`; po reconnect zestaw subów identyczny | RT-3 |
| RT-5 | Parsery zdarzeń → typowane eventy domenowe (`MessageUpserted`, `MessageDeleted`, `BulkDelete`, `SubscriptionChanged`, `RoomChanged`, `Notification`, `EphemeralMessage`, `UserDataPatch`, `PresenceChanged`, `TypingChanged`, `AvatarChanged`, `RoleChanged`, `EmojiChanged`, `CustomStatusChanged`, `UserDeleted`) | testy na każdej ramce z fixtures | RT-1 |
| RT-6 | Synchronizacja §11 (bufor podczas delty, watermarki z czasu serwera, `chat.syncMessages?lastUpdate` (nie kursory, §7.2), mapa subId→rid dla `subscriptions.get.remove`, `t:"rm"`, filtr `tmid`/ukrytych typów, tombstony, reset cache przy dużej luce) | test integracyjny na żywym serwerze: rozłącz, wyślij/edytuj/usuń (także rodzica wątku i `rooms.cleanHistory` > count), wyrzuć z pokoju, połącz, stan = REST | RT-4, RT-5, klient REST |
| RT-7 | Obecność: `users.presence` + `stream-user-presence` (batch 2 s), `UserPresence:away/online` z lifecycle i bezczynności (60 s), obsługa `Presence_broadcast_disabled` | test: dwie sesje, kody 0..3 zgodne z `stream-user-presence.json` | RT-4 |
| RT-8 | Pisanie: debounce 500 ms, renew 5 s, stop, wygaszanie 15 s, filtr własnego usera, `tmid` | test na żywo: dwie sesje widzą start/stop | RT-4 |
| RT-9 | Lifecycle platform: iOS/Android zamknięcie w tle i sonda po powrocie, web `visibilitychange`/`online`, desktop wykrywanie uśpienia | ręczny scenariusz na urządzeniach + log stanów | RT-3 |
| RT-10 | Testy kontraktowe na żywym serwerze (opcjonalny tag `live`): handshake, limity (11. metoda, 41. sub), timeout 4000 (65 s) | przechodzą na serwerze z docker/rocketchat | RT-2…RT-8 |

---

## 15. Fixture `test/fixtures/ddp/`

| Plik | Zawartość |
|---|---|
| `handshake.json` | pełna wymiana z czasami (server_id, ping po ~20 ms, connect/connected, ping/pong z id i bez), zamknięcia 1002/1007, ramki SockJS, 404 metody i suba, `not-allowed` przed loginem |
| `login.json` | login hasłem i resume, `added users` po loginie, 401 dla złego hasła i tokenu, logout zamykający 1002, resume po logout = 401 |
| `stream-room-messages.json` | nowa, wzmianka, edycja, reakcja, rodzic wątku + odpowiedź, system msg, `__my_messages__` (z `roomParticipant` true/false), wiadomości systemowe au/ru |
| `stream-notify-room.json` | `user-activity` start/stop + ramka zapisu, `deleteMessage`, `deleteMessageBulk` |
| `stream-notify-user.json` | `subscriptions-changed` (inserted/updated/removed, read/unread), `rooms-changed` (updated/inserted), `notification` (kanał, wzmianka, DM), `message` efemeryczna, `userData` |
| `stream-notify-logged.json` | `user-status`, `roles-change`, `updateAvatar`, `update/deleteCustomUserStatus`, `update/deleteEmojiCustom`, `Users:Deleted` |
| `stream-user-presence.json` | format suba, zdarzenia away/online/busy, sekwencja 2 połączeń do offline |
| `errors-and-limits.json` | `too-many-requests` (metoda, sub), `not-allowed`, `method.call` dla strumienia, liczniki limitów |
| `sync-and-session.json` | odpowiedzi `chat.syncMessages` (lastUpdate, kursory), `subscriptions.get`/`rooms.get` z `updatedSince`, timeout 4000, zamknięcia po `users.logout` i force logout, wyrzucenie z pokoju przy aktywnej subskrypcji |

Skrypty testowe (do powtórzenia): `ddp/` (`setup.mjs` tworzy `r-ddp-*`, `t01…t09`, `t10_final_cleanup.mjs` sprząta, `gen_fixtures.py` generuje fixture). Hasło kont testowych było losowe i trzymane tylko poza repo.

---

## Weryfikacja (niezależna, 2026-12-22)

Weryfikator użył własnego klienta node (wbudowany `WebSocket`), kont `r-ver-u1..u3` i pokoi `r-ver-*`. Skrypty leżą w `v0102/` (`dt1…dt6.mjs`, `t04.py`, `t11.py`, `t13.py`). Legenda: ✔ potwierdzone, ✘ obalone i poprawione w tekście, ~ doprecyzowane.

### Poprawione w tekście
| # | Twierdzenie | Wynik | Podstawa |
|---|---|---|---|
| 1 | Pseudokod §11: `s.remove` → `deleteRoomLocal(x.rid ?? x._id)` | ✘ **Gubił wyrzucenie z pokoju.** `remove` ma tylko `{_id:<subId>,_deletedAt}`, a `rooms.get` przy kicku nic nie zwraca, więc pokój zostawał na liście na zawsze. Poprawione na mapę subId→rid | [serwer: t11] |
| 2 | §7.2/§11: `chat.syncMessages` z kursorami i zakładką 2 s tylko na starcie | ✘ **Gubi wiadomości.** Remisy `_updatedAt` na granicy każdej strony: 124/130 (`count=3`), 128/130 (7), 129/130 (13). Partia z `rooms.cleanHistory` ma identyczny `_deletedAt` (40/40), więc kursor `DELETED` staje po pierwszej stronie. Pseudokod przepisany na `lastUpdate` | [serwer: t04, t13; kod: publications/messages.ts `mountNextCursor`] |
| 3 | §0.11: usunięcie wiadomości przychodzi tylko jako `notify-room deleteMessage` | ✘ Usunięcie rodzica wątku (`tcount>0`) daje **`stream-room-messages` z `t:"rm"`, `msg:""`**, bez `deleteMessage`, a w `syncMessages` pojawia się w `updated`. To samo dzieje się z każdym usunięciem przy `Message_ShowDeletedStatus=true` | [serwer: dt5; kod: deleteMessage.ts] |
| 4 | §11: `advanceWatermarks` przesuwa `wm.room[rid]` zdarzeniami | ✘ Przy `__my_messages__` (bez usunięć) watermark przeskakuje usunięcia z luki. Teraz przesuwa go tylko `syncRoomMessages` | [analiza + serwer: brak usunięć w `__my_messages__`] |
| 5 | `updated` w `syncMessages` = wiadomości osi pokoju | ~ Zawiera też odpowiedzi w wątkach i typy ukryte przez `Hide_System_Messages`. Przy `KeepHistory` usunięcia (`_hidden`) są niewidoczne dla delty | [kod: Messages.findForUpdates, deleteMessage.ts] |
| 6 | Ping serwera „zawsze” przed `connect` | ~ Ping idzie 30 ms po otwarciu tylko wtedy, gdy klient nic nie wysłał. Z `connect` w `onOpen` nie przyszedł wcale. Reguła „pong dopiero po connected” zostaje | [serwer: dt1, dt4; kod: Session.ts:56,76] |
| 7 | Zapisy i suby `stream-notify-room` mają „ten sam limit” | ~ Te same wartości, ale osobne liczniki: po wyczerpaniu 40 subów zapisy dalej przechodziły | [serwer: dt7; kod: rateLimiter.js] |
| 8 | §13: czy `DELETED` widzi `rooms.cleanHistory` | rozstrzygnięte: tak, przez `lastUpdate`, ale kursor staje (pkt 2) | [serwer: t13] |

### Potwierdzone (✔)
1. Handshake [serwer]:
   - `server_id` przychodzi zaraz po otwarciu, a cichy klient dostaje `ping` po ~21 ms;
   - `pong` jako pierwsza ramka daje zamknięcie **1002 `CLOSE_PROTOCOL_ERROR`**;
   - drugi `connect` jest ignorowany;
   - `ping` z `id` daje `pong` z tym samym `id`.
2. Bezczynność: `ping` w 30,0 s i zamknięcie **4000 `TIMEOUT`** w 60,0 s. Timer odnawia tylko zdarzenie `message` (ramki kontrolne WS się nie liczą) [serwer: dt4, kod: Session.ts:76,147-160].
3. Ramki protokołu [serwer]: `method` bez `id` daje zamknięcie 1002, nie-JSON daje 1007 `UNSUPPORTED_DATA`.
4. Sesja: każde połączenie dostaje nowe `session`, a pole `session` w `connect` jest ignorowane (brak gałęzi CONNECT w `process`) [kod: Session.ts].
5. Sub przed loginem [serwer]:
   - `stream-notify-user` daje `nosub not-allowed` i nie jest odtwarzany po loginie (brak `ready`);
   - `stream-notify-all public-settings-changed` daje `ready` bez logowania.
6. Login DDP [serwer]:
   - resume tokenem z REST działa, wynik `{id,token,tokenExpires:{$date},type:"resume"}`, a potem `added users`;
   - złe hasło i zły resume dają **401 „User not found”**;
   - hasło jawnie działa (`type:"password"`).
7. Metody 404: `sendMessage, loadHistory, readMessages, spotlight, joinRoom, getUsersOfRoom, loadMissedMessages`. Działają: `subscriptions/get` i `rooms/get` (tablice), `permissions/get` (993) i `public-settings/get` (370) [serwer].
8. Limit metody: `rooms/get` przechodzi 10 razy, 11. daje `too-many-requests` z `details.timeToReset≈9700`. Kod potwierdza wartości 10/10 s na połączenie, 20/10 s na użytkownika i ×4 (liczba i okno) dla `stream-*` [serwer: dt1, kod: rateLimiter.js, settings/rate.ts].
9. `__my_messages__` [serwer: dt2]:
   - wiadomość z publicznego kanału bez członkostwa przychodzi z `{"roomParticipant":false,"roomType":"c","roomName":…}`;
   - z własnego pokoju z `roomParticipant:true`.
10. Duplikaty: 2 suby tego samego `rid` plus `__my_messages__` dają **3 kopie** tej samej wiadomości [serwer].
11. Zwykłe usunięcie daje tylko `stream-notify-room <rid>/deleteMessage [{_id}]`, bez ramki w `stream-room-messages` [serwer].
12. Uprawnienia odczytu: sub na prywatny pokój bez członkostwa (`room-messages`, `notify-room`, `room-data`) daje `nosub not-allowed`. Cudze `notify-user` też daje `not-allowed` [serwer].
13. Wyrzucenie z pokoju [serwer: dt3]:
    - przychodzi tylko `subscriptions-changed ["removed",{…,rid,…}]`, bez `rooms-changed`;
    - subskrypcja `stream-room-messages` po cichu milknie (0 ramek po kicku).
14. Pisanie [serwer: dt2, dt6]:
    - podszycie pod innego użytkownika jest po cichu odrzucane;
    - legacy `<rid>/typing` jest ignorowane;
    - wynik zapisu to `{"msg":"result","id":…}` bez `result` i bez `error`;
    - zapis nie wraca na to samo połączenie, ale drugie połączenie tego samego użytkownika go dostaje.
15. Obecność [serwer: dt3]:
    - `stream-user-presence`: pierwszy sub daje `ready`, kolejny od razu `nosub` (bez błędu);
    - `UserPresence:away` daje `[username,2,null,null,null]`, a `users.setStatus busy` daje `[…,3,"ver","manual",null]`;
    - zamknięcie jedynego połączenia daje `0`, mimo ręcznego busy;
    - REST `users.presence` zwraca wtedy `offline`.
16. `users.logout` (REST, własne konto) zamyka żywe gniazdo kodem **1005** po ~120 ms, bez ramki `force_logout` [serwer].
17. Ponowny login na tym samym gnieździe jako inny użytkownik się udaje, a stary sub `notify-user` dalej dostarcza zdarzenia starego konta [serwer: dt6].
18. Serwer nie sprawdza `Origin` (`https://evil.example` się połączył) [serwer].
19. HTTP [serwer]: `/sockjs/info` daje `{"websocket":true,…}`, `/websocket` bez upgrade 400, `/sockjs/*/xhr` 404, a `/_timesync` zwraca `text/plain` z ms.
20. `subscriptions.get?updatedSince` nie zwraca subskrypcji po drugiej zwykłej wiadomości (alert już true). `rooms.get` delta niesie nowe `lm` [serwer: t12].
21. Kod [kod]: brak `result` przy wyniku falsy (`codec.ts:37`), sekwencyjna kolejka metod i subów na sesję (`Session.ts enqueue`), `MAX_CONNECTIONS = 200` (`Presence.ts:17`).
22. `chat.syncMessages?lastUpdate`: bez limitu, `updated` posortowane `ts` malejąco, `deleted` z kosza. Ścieżka kursorów sortuje rosnąco po `_updatedAt` z limitem `count+1` [kod: publications/messages.ts].

### Niesprawdzone przez weryfikatora
- Zachowanie w tle na iOS/Android/web i wykrywanie uśpienia desktopu (§9).
- Zdarzenia EE, wideo, aplikacji: `messagesRead`, `videoconf`, `uiInteraction`, `media-signal`, `calendar`, `banners`, `permissions-changed`, `public-settings-changed`, `stream-roles`.
- Wyłączenie obecności >200 połączeń na żywo. Reaper 5 min potwierdzony w kodzie (`Presence.ts:62 staleThresholdMs: 5*60*1000`). Na żywo potwierdzone w dt7: 41. sub `stream-notify-room` odrzucony, `stream-notify-user` dalej działa, drugi `setUserStatus` w ciągu 1 s dał `too-many-requests`.
- `deleteMessageBulk` z `ids` przed `ts`, podwójne `rooms-changed`, `user-status` w `notify-logged`, tryb mikroserwisów.
- Test web w headless Chrome autora.
- Usunięcie przy `Message_KeepHistory=true` na żywo (ustawienie globalne).

### Sekrety w repo
`test/fixtures/ddp/*.json` i ten dokument przeskanowane jak w 01 (hasła z `.env`, tokeny i hasła kont testowych, wzorce tokenów): **brak trafień**.
