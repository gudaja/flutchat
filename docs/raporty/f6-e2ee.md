# f6-e2ee: szyfrowanie end-to-end, logika bez wyglądu

Gałąź `pc2/f6-e2ee`. Funkcje: E2E-01…E2E-05. Nowy pakiet `packages/rc_e2ee` (czysty Dart,
zależy od `rc_core` i `webcrypto`). Do `rc_core` doszły tylko nowe pliki z modelami i kontraktem
E2EE, do `rc_rest` blok metod E2EE na końcu `DioRestApi`.

## Co zrobione

| Funkcja | Stan | Gdzie |
|---|---|---|
| E2E-01 klucze użytkownika | gotowe | `client.dart` (`start`, `enterPassword`, `confirmPasswordSaved`, `changePassword`, `resetKeys`, `stop`), `keychain.dart`, `passphrase.dart`, `key_store.dart` |
| E2E-02 klucze pokoju | gotowe | `room.dart` (`E2eRoomSession`), `client.dart` (sugestie, rozdawanie, `onKeyRequest`, `resetRoomKey`) |
| E2E-03 wiadomości | gotowe | `messages.dart`, `client.dart` (`decryptMessage`, `prepareText`, `sendText`, `editText`), `quotes.dart` |
| E2E-04 pliki | gotowe | `files.dart` (`E2eFiles`, `decryptFileStream`, `decryptFileBytes`) |
| E2E-05 włącz/wyłącz | gotowe | `client.dart` (`setRoomEncrypted`) |

Zgodność sprawdzona: wszystkie wektory z załącznika A w obie strony (VM, Chrome dart2js, Chrome
dart2wasm); na żywo dwóch i trzech użytkowników klientem Dart; na żywo klient Dart i
**oryginalny klient web 9.1.2** w headless Chrome (wiadomość, plik, wejście hasłem, w obie strony).

## Klasy (API pakietu `package:rc_e2ee/rc_e2ee.dart`)

- **`E2eClient`**: klient E2EE jednego konta. Stan `E2eState` (`notStarted`, `disabled`,
  `loadingKeys`, `enterPassword`, `savePassword`, `ready`, `error`, jak `E2EEState` web),
  strumienie `states`, `roomStates`, `undecryptable`, `retries`. Wejście danych:
  `updateRoom(E2eRoomInfo)`, `updateSubscription(E2eSubscriptionKeys)`, `removeRoom(rid)`,
  `onKeyRequest(rid, keyId)`. Wiadomości: `decryptMessage(Json)` (nigdy nie rzuca),
  `decryptMessages`, `prepareText` (decyzja `E2eSendPlain` / `E2eSendEncrypted` /
  `E2eSendBlocked`), `sendText`, `editText`, `encryptContent`, `decryptContent`. Pokoje:
  `resetRoomKey`, `setRoomEncrypted`, `distributeKeys` (sam co 10 s, gdy gotowy), `roomState`,
  `roomKeyId`. `idle()` czeka na zadania w tle.
- **`E2eRoomState`**: stany klucza pokoju jak `E2ERoomState` web, z tą samą tabelą dozwolonych
  przejść.
- **`E2eDecryption`** (sealed): `E2eNotEncrypted`, `E2eDecrypted` (gotowe do `Message.fromJson`,
  `e2e: "done"`, bez `md` i `content`), `E2eUndecryptable` (pusty `msg`, powód
  `E2eFailureReason`: `notReady`, `waitingForKey`, `unknownKey`, `corrupted`, `unsupported`;
  `retryable`). `E2eUndecryptableEvent` i `E2eRetryEvent` (lista id do ponownego odszyfrowania
  po otrzymaniu klucza).
- **`E2eFiles`**: `prepare` i `send` (dwa przejścia po pliku: skrót, potem szyfrowanie
  strumieniowe w trakcie wysyłki), `decryptFileRecord` (metadane z `groups.files`).
  **`E2eFileSecret.fromJson(attachment)`**, **`decryptFileStream`** (skrót sprawdzany na końcu
  strumienia), **`decryptFileBytes`** (sprawdza przed zwróceniem).
- **`attachQuotes`**: dokleja cytaty-załączniki do odszyfrowanej wiadomości (linki `?msg=`).
- **`E2eKeyStore`** (interfejs, implementuje aplikacja), `E2eLocalKeys`, `MemoryE2eKeyStore`.
- Błędy: `E2eException` (sealed): `E2eWrongPasswordException`, `E2eInvalidPasswordException`,
  `E2eNotReadyException`, `E2eBlockedException` (`E2eBlockReason`), `E2eFileIntegrityException`,
  `E2eFormatException`. Komunikaty bez danych.
- Pomocnicze: `parseMentions`, `generatePassphrase`, `encryptPrivateKey`, `decryptPrivateKey`,
  `checkE2ePassword`, `fileExtension`.
- Wewnętrzne (`src/`): `crypto.dart` (jedyna warstwa nad `webcrypto`: PBKDF2, AES-GCM/CBC/CTR,
  RSA-OAEP-256, SHA-256, CSPRNG; `RoomKey`, `UserKeyPair`, `FileKey`), `codec.dart` (Latin-1,
  base64, `PrefixedBase64`, treść v1/v2), `platform*.dart` (`isSecureContext`).

`rc_core` (nowe pliki `models/e2e.dart`, `contracts/e2e.dart`): `RcE2eApi` (osobny kontrakt, żeby
atrapy `RcRestApi` w `rc_data` i `lib/` się nie zmieniły), `E2eUserKeys`, `E2eRoomInfo`,
`E2eWaitingUser`, `E2eSubscriptionKeys`, `E2eOldRoomKey`, `E2eUserPublicKey`,
`E2eSuggestedGroupKey`, `E2eEncryptedContent`, `E2eMentions`, `E2eSettings`, `E2eErrorCodes`.
`rc_rest`: `DioRestApi implements RcRestApi, RcE2eApi`; blok „Szyfrowanie end-to-end” na końcu
klasy (endpointy `e2e.*`, `users.resetE2EKey`, `rooms.info`/`subscriptions.getOne` z polami E2EE,
`chat.sendMessage`/`chat.update` z `content`, `rooms.media`/`rooms.mediaConfirm` z `content` i
`fileContent`, `rooms.saveRoomSettings {encrypted}`, surowe `chat.getMessage`).

## Wyniki testów

- `tool/check.sh --live` (zwykłe live na :3000, `RC_E2E_*` na :3100): **wszystkie kroki OK**
  (format, analyze, testy 7 pakietów; rc_e2ee 26 s razem z live-e2e). `tool/check.sh` bez
  `--live`: OK dwa razy z rzędu po poprawce niżej.
- `rc_e2ee`: 73 testy jednostkowe + benchmark + 2 testy live-e2e. Bez `--live` testy live-e2e są
  pomijane (tag w `check.sh` i `dart_test.yaml`, a bez `RC_E2E_URL` same się pomijają).
- Te same 73 testy w Chrome: `dart test -p chrome --exclude-tags live-e2e` (dart2js) OK;
  wektory także pod `--compiler dart2wasm` OK.
- `rc_rest/test/e2e_api_test.dart`: 8 testów kształtu żądań OK.
- **Czasy (VM, BoringSSL):** odszyfrowanie 1000 wiadomości E2EE: **13 ms** (równolegle),
  **10 ms** (po kolei); 1000 zwykłych wiadomości przez `decryptMessage`: **1,3 ms** (szybka
  ścieżka bez kryptografii: `t != "e2e"` wraca od razu). Zwykłe pokoje nie zwalniają.
- Live Dart↔Dart (`live_e2e_test.dart`, ok. 24 s): klucze, pokój `extraData.encrypted`, klucz
  przez kolejkę serwera (`E2E_Enable=true`), wiadomości w obie strony, wzmianka (serwer policzył
  `mentions` z `e2eMentions`), wątek, cytat, edycja, pliki w obie strony z pobraniem i skrótem,
  trzecia osoba wchodzi i dostaje klucz, rotacja (stara historia czytelna), wyrzucenie członka +
  rotacja (nie czyta nowych), nowe urządzenie z hasłem, zmiana hasła, wyłączenie i włączenie
  szyfrowania. **86 przechwyconych żądań HTTP** (adapter dio zapisuje bajty ciała, także
  multipart) bez żadnej treści jawnej, hasła E2E, hasła konta ani części klucza prywatnego.
- Live Dart↔oryginalny web (`live_e2e_web_test.dart` + `tool/web_interop.mjs`): web tworzy
  swoje klucze (losowe hasło), zapis hasła przez okno web, klucz pokoju od Darta przyjęty przez
  web, wiadomość Dart→web widoczna w DOM, wiadomość z kompozytora web odszyfrowana w Dart, plik
  z okna wysyłania web odszyfrowany w Dart (skrót zgodny), plik z Darta odszyfrowany kodem web
  (`decryptMessage` + algorytm `enc.js`, skrót zgodny), web wchodzi hasłem utworzonym przez Darta
  (baner i okno „Enter your E2E password”), Dart wchodzi hasłem utworzonym przez web.

Uruchomienie testów live-e2e (wartości z pliku serwera, nie wypisywać):
```sh
set -a; . ~/flutchat-agents/serwer-e2e/.env; set +a
RC_E2E_URL=$ROOT_URL RC_E2E_ADMIN_USER=$RC_ADMIN_USER RC_E2E_ADMIN_PASSWORD=$RC_ADMIN_PASSWORD \
RC_E2E_NODE=~/.nvm/versions/node/v25.8.0/bin/node \
  dart test --tags live-e2e      # w packages/rc_e2ee
```
Testy zakładają własne konta `e2e-<czas>-*` i pokoje, a na końcu je usuwają.

## Platformy (`webcrypto` 0.6.4 + `boring` 0.6.0)

- **VM (dart test):** działa; hook `boring` pobiera prebuilt BoringSSL (sprawdzany skrótem).
- **Pułapka w bramce (naprawiona w `tool/check.sh`):** wszystkie `dart test` pakietów workspace
  dzielą jeden plik `.dart_tool/native_assets.yaml` (mapowanie bibliotek z hooków, wskazujące
  katalog tymczasowy procesu). Równoległy test `rc_data` (hook `sqlite3`) nadpisywał mapowanie
  `boring` z `rc_e2ee`: każda operacja kryptograficzna zawodziła albo test wisiał. Testy
  dartowe w `check.sh` idą teraz po kolei przez `flock` (testy Fluttera dalej równolegle).
  Aplikacji to nie dotyczy (Flutter pakuje biblioteki osobno).
- **Linux (Flutter desktop):** aplikacja próbna poza repo (`flutter build linux --release`)
  dołącza `lib/libbssl_dart.so`; na własnym Xvfb policzyła PBKDF2 i AES-GCM z wektorów, RSA-OAEP
  i AES-CTR poprawnie.
- **Przeglądarka:** Chrome headless na `localhost` (secure context), dart2js i dart2wasm: wektory
  i wszystkie testy jednostkowe OK. Bez secure context `E2eClient` przechodzi w `disabled`
  (jak klient web).
- **Android, iOS, macOS, Windows:** niesprawdzone (nie da się tu zbudować). Wiadomo z
  dokumentacji: `boring` dostarcza prebuilt dla Androida (arm, arm64, x64), iOS, macOS i
  Windows przez Dart hooks; wymaga Fluttera z obsługą natywnych zasobów (3.50 ma). Na Linuksie
  prebuilt wymaga glibc ≥ 2.34. Do sprawdzenia w CI albo na urządzeniach (INF-10).

## Decyzje (podjęte samodzielnie)

1. **Osobny kontrakt `RcE2eApi`** zamiast metod w `RcRestApi`: `rc_data` i `lib/` mają atrapy
   `implements RcRestApi`, których nie wolno było ruszać. `DioRestApi` implementuje oba; do
   `RcE2eApi` trafiły też operacje „wokół” E2EE (wysyłka z `content`, pola E2EE pokoju i
   subskrypcji, `users.resetE2EKey`, przełącznik `encrypted`), bo modele `Room`, `Subscription`
   i `Message` ich nie mają.
2. **Hasło E2E jako Latin-1** (jak klient web); znaki > 0xFF (np. „ą”, „ł”) odrzucane przy
   zmianie hasła (`E2eInvalidPasswordException`), bo nie zadziałałyby w kliencie web. Mobile
   oryginału koduje UTF-8: dla znaków 0x80–0xFF jesteśmy zgodni z web, nie z mobile.
3. **Nigdy jawnie w pokoju szyfrowanym:** bez klucza `prepareText` daje `E2eSendBlocked`
   (web wysłałby jawnie i serwer by odrzucił). Pokój nieznany klientowi też blokuje. Wyjątek jak
   w web: komendy `/`.
4. **Bez pętli sugestii:** ta sama sugestia nie jest przetwarzana drugi raz; najwyżej 2
   odrzucenia na pokój w sesji, potem sugestia zostaje bez odpowiedzi; brak własnych kluczy nie
   powoduje odrzucenia; sugestia z id innym niż `e2eKeyId` pokoju jest odrzucana (web by ją
   przyjął i szyfrował złym kluczem).
5. **Odszyfrowana treść jest filtrowana:** do wiadomości trafiają tylko `msg` (albo `text` v1),
   `attachments`, `files`, `file` złych typów pomijane; `u`, `_id`, `rid` z treści ignorowane
   (web robi `Object.assign`). Jawne `msg` przy `t: "e2e"` nigdy nie jest pokazywane; brak
   `content` i pustego/niedeszyfrowalnego `msg` to `corrupted`. `e2e: "done"` z serwera jest
   ignorowane (zawsze odszyfrowujemy).
6. Jak w web: przy nieznanym `kid` próba bieżącym kluczem (tag GCM potwierdza autentyczność);
   błąd wtedy daje `unknownKey` (do ponowienia, gdy przyjdą `oldRoomKeys`).
7. **Rotacja i reset przez kogoś innego:** stary klucz zostaje w pamięci do starej historii
   (web go gubi do czasu `oldRoomKeys`); stare klucze dekodowane przy każdym przejściu w `ready`
   (web tylko raz na instancję).
8. **Lokalne klucze nieaktualne** (klucz publiczny na serwerze inny niż lokalny, czyli reset na
   innym urządzeniu): usuwane i prośba o hasło (web używałby starych).
9. **Wyścig zapisu kluczy przez dwa urządzenia** (`error-keys-already-set`): bierzemy klucze z
   serwera i prosimy o hasło.
10. `changePassword` w stanie `savePassword` kończy go (`ready`): użytkownik zna nowe hasło.
11. Wyszukiwanie linków cytatów prostym wzorcem bez zagnieżdżonych kwantyfikatorów (wzorzec web
   jest podatny na ReDoS); cytaty tylko z tego samego hosta i portu co serwer.
12. Pliki: skrót SHA-256 sprawdzany zawsze, gdy jest w metadanych (web go nie sprawdza);
   `decryptFileStream` oddaje bajty przed sprawdzeniem (CTR), więc do pokazywania pliku
   dokumentacja każe czekać na koniec strumienia albo użyć `decryptFileBytes`. Nazwa wysyłana na
   serwer to SHA-256 nazwy, typ `application/octet-stream`. Pliki przy
   `E2E_Enable_Encrypt_Files=false` są blokowane (`filesDisabled`), nie wysyłane jawnie.
13. RSA i PBKDF2 liczone w bieżącym izolacie (bez `Isolate.run`): jednorazowe operacje,
   natywnie dziesiątki milisekund; mniej ruchomych części przy natywnych zasobach. Jeśli UI
   będzie się przycinać przy pierwszym uruchomieniu E2EE, aplikacja może wywołać `start()` z
   izolatu albo pokazać wskaźnik postępu.
14. Testy na żywo zakładają własne konta przez admina (`users.create`) zamiast alice/bob/carol:
   każde uruchomienie jest niezależne (reset kluczy wylogowuje i zmienia stan kont).
15. `md` usuwane z odszyfrowanej wiadomości: serwer nie zna treści, więc drzewo `md` nie
   pasuje. Aplikacja pokazuje zwykły tekst albo parsuje lokalnie (`rc_core` ma parser `md`).

## Plan podłączenia (dla zadań rc_data, rc_realtime, lib/)

**Składanie (lib/):** po zalogowaniu `E2eClient(api: restApi /* DioRestApi */, store:
<flutter_secure_storage per konto; na web localStorage>, settings:
E2eSettings.fromValues(serverSettings.values), requestRoomKey: realtime.e2eKeyRequest)`, potem
`start()`. Wylogowanie: `stop()` (usuwa klucze z urządzenia), zamknięcie: `dispose()`. Na web
`secureContext` liczy się sam.

**rc_realtime (potrzebne zdarzenia DDP):**
- wysyłka prośby o klucz: metoda `stream-notify-room-users` z argumentami
  `['<rid>/e2ekeyRequest', rid, keyId]`;
- odbiór: subskrypcja `stream-notify-user` z nazwą `<moje id>/e2ekeyRequest`, argumenty
  `[rid, keyId]` → `client.onKeyRequest(rid, keyId)`;
- `rooms-changed` i `subscriptions-changed` muszą przekazywać pola `encrypted`, `e2eKeyId`,
  `usersWaitingForE2EKeys` (pokój) oraz `E2EKey`, `E2ESuggestedKey`, `oldRoomKeys`,
  `suggestedOldRoomKeys` (subskrypcja), najlepiej jako surowy JSON.

**rc_data (synchronizacja i baza):**
- po każdej zmianie pokoju/subskrypcji: `client.updateRoom(E2eRoomInfo.fromRoomJson(raw))`,
  `client.updateSubscription(E2eSubscriptionKeys.fromSubscriptionJson(raw))`; usunięcie →
  `removeRoom`. Trzeba to robić dla wszystkich pokoi (inaczej wysyłka jest blokowana jako
  `unknownRoom`).
- wiadomości z REST i DDP z `t == "e2e"` albo `message_pinned_e2e`: **przed**
  `Message.fromJson` przepuścić surowy JSON przez `client.decryptMessage`; zapisać wynik.
  Dla `E2eUndecryptable` zapisać pusty tekst i flagę „nie można odszyfrować” z powodem,
  zachować szyfrogram (`content`) do ponowienia.
- `client.retries`: dla `messageIds` (i pustej listy = cały pokój) ponownie odszyfrować zapisane
  szyfrogramy.
- **zmiany w bazie (migracja drift):** kolumny pokoju `e2e_key_id`,
  `users_waiting_for_e2e_keys` (JSON); subskrypcji `e2e_key`, `e2e_suggested_key`,
  `old_room_keys`, `suggested_old_room_keys` (JSON); wiadomości `e2e_content` (JSON
  szyfrogramu), `e2e_state` (`done`/`pending`/powód), `e2e_mentions`. Klucz prywatny nigdy w
  bazie, tylko w `E2eKeyStore`.
- wysyłka: `client.sendText` (null → zwykła ścieżka; `E2eBlockedException` → komunikat);
  wysyłka z własnym `_id` i sprawdzeniem po błędzie sieci jest w `sendEncryptedMessage`.
  Edycja: `client.editText(original: odszyfrowana wiadomość)`. Pliki: `E2eFiles.send`, a
  pobranie: `RcMediaClient.open(url)` → `decryptFileStream`/`decryptFileBytes` z
  `E2eFileSecret.fromJson(attachment)`.
- `lastMessage` subskrypcji w liście pokoi też przez `decryptMessage`.
- wyszukiwanie po serwerze nie widzi treści E2EE (SRCH-06: lokalny indeks).

**Ekrany (lib/, rc_ui):** baner i okno „Zapisz hasło E2E” (`savePassword`, `passwordToSave`,
`confirmPasswordSaved`), „Podaj hasło E2E” (`enterPassword`, błąd złego hasła), zmiana hasła
(walidacja Latin-1), reset kluczy (wymaga `TwoFactorCode.password`, ostrzeżenie o wylogowaniu
wszędzie i utracie historii), w pokoju: ikona kłódki, stan „czekam na klucz” (`roomStates`),
blokada kompozytora przy `E2eSendBlocked`, przełącznik szyfrowania w ustawieniach pokoju
(`setRoomEncrypted`, błąd `error-encrypted-private-rooms-enforced`), akcja „Resetuj klucz
pokoju” (`resetRoomKey`, uprawnienie `toggle-room-e2e-encryption`), wiadomość „nie można
odszyfrować” z powodem.

**Napisy pl/en (propozycja kluczy ARB):**

| klucz | pl | en |
|---|---|---|
| e2eSavePasswordTitle | Zapisz hasło szyfrowania | Save your encryption password |
| e2eSavePasswordBody | To hasło jest potrzebne na każdym nowym urządzeniu. Zapisz je w bezpiecznym miejscu. | You need this password on every new device. Keep it somewhere safe. |
| e2eSavedPassword | Zapisałem hasło | I saved my password |
| e2eEnterPasswordTitle | Podaj hasło szyfrowania | Enter your encryption password |
| e2eWrongPassword | Nieprawidłowe hasło szyfrowania | Incorrect encryption password |
| e2ePasswordLatin1 | Hasło może zawierać tylko znaki z alfabetu łacińskiego bez polskich liter | The password may only contain Latin-1 characters |
| e2eChangePassword | Zmień hasło szyfrowania | Change encryption password |
| e2eResetKeys | Resetuj klucze szyfrowania | Reset encryption keys |
| e2eResetKeysWarning | Zostaniesz wylogowany na wszystkich urządzeniach, a zaszyfrowana historia może zostać utracona. | You will be logged out everywhere and encrypted history may be lost. |
| e2eWaitingForKey | Czekam na klucz szyfrowania od innych członków | Waiting for the encryption key from other members |
| e2eUndecryptable | Nie można odszyfrować tej wiadomości | This message can't be decrypted |
| e2eSendBlocked | Nie można jeszcze wysyłać: brak klucza szyfrowania | You can't send yet: no encryption key |
| e2eRoomEncrypted | Szyfrowanie end-to-end | End-to-end encryption |
| e2eResetRoomKey | Resetuj klucz pokoju | Reset room key |
| e2eFileCorrupted | Plik jest uszkodzony albo został zmieniony | The file is corrupted or was modified |
| e2eUnavailableInsecure | Szyfrowanie wymaga połączenia HTTPS | Encryption requires a secure (HTTPS) connection |

## Czego nie zrobiono / nie sprawdzono

- Android, iOS, macOS, Windows: brak budowania i uruchomienia `webcrypto` (tylko dokumentacja).
- Firefox i Safari: nie sprawdzone (Firefox ma znany błąd zawijania licznika AES-CTR, istotny
  tylko przy przepełnieniu dolnych 64 bitów).
- Zdarzenia DDP `e2ekeyRequest`: logika jest i ma test na atrapie; na żywo klucze szły kolejką
  serwera (`fetchUsersWaitingForGroupKey`), bo `rc_realtime` nie było w zakresie.
- Interakcja z oryginalnym klientem **mobile**: nie sprawdzona.
- Wiadomości z usuniętym plikiem (`removed` w załącznikach koperty) nie są scalane jak w web:
  pokazujemy załącznik z treści szyfrowanej.
- Push z treścią E2EE (odszyfrowanie w natywnym handlerze): poza zakresem (koniec backlogu).
- `image_dimensions` przy wysyłce obrazu: aplikacja musi je podać (pakiet nie dekoduje obrazów).
- Rotacja na żywo wymaga odczekania 10 s od poprzedniej (blokada serwera), stąd czas testu.
- `tool/web_interop.mjs` wymaga Node ≥ 22 i `playwright-core` spoza repo (domyślnie z
  `~/.claude/skills/run-web`); w CI test web jest pomijany bez `RC_E2E_*`.
