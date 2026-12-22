# 05. E2EE, rozmowy, push, CI/wydania, HTTPS, agenci pc-test

Badanie dla klienta Flutter (Android, iOS, web, Windows, Linux, macOS) do Rocket.Chat 9.1.2.
Stan na 2026-12-22. Oznaczenia podstaw:
- **[serwer]**: sprawdzone na żywym serwerze testowym (RC 9.1.2, `docker/rocketchat`),
- **[kod: ścieżka]**: odczytane ze źródeł (`server/` to monorepo Rocket.Chat 9.1.2, `mobile/` to Rocket.Chat.ReactNative, `desktop/` to Electron),
- **[dok: url]**: dokumentacja,
- **[niepotwierdzone]**: wniosek bez weryfikacji.

Ścieżki `server/...` są względne do korzenia monorepo RC (`apps/meteor/...` w środku).

---

## 0. Najważniejsze ustalenia i decyzje

1. **E2EE na serwerze testowym jest wyłączone** (`E2E_Enable=false`) [serwer]. Protokół da się jednak przećwiczyć niemal w całości, bo większość
   endpointów `e2e.*` nie sprawdza tego ustawienia. Udało się na żywo: klucze RSA użytkownika, pokój szyfrowany, `setRoomKeyID`, przekazanie klucza,
   akceptacja, wysłanie i odszyfrowanie wiadomości v2, plik E2E (AES-CTR), reset klucza pokoju i reset własnych kluczy [serwer].
   Dwa endpointy przy `E2E_Enable=false` udają sukces i nic nie robią: `e2e.provideUsersSuggestedGroupKeys` i `e2e.fetchUsersWaitingForGroupKey`.
   Serwer nie blokuje też jawnych wiadomości w pokoju szyfrowanym [kod: server/api/v1/e2e.ts, meteor-methods/messages/sendMessage.ts].
   **Decyzja dla koordynatora:** do testów integracyjnych E2EE włączyć `E2E_Enable=true` (np. `OVERWRITE_SETTING_E2E_Enable=true` w compose).
   To zmiana globalna, więc nie zrobiłem jej sam.
2. **Kryptografia w Dart: pakiet `webcrypto` 0.6.4** (google.dev). Działa na 6 platformach, ma RSA-OAEP-SHA256 z JWK, AES-GCM/CBC/CTR (z parametrem `length`)
   i PBKDF2. Sam `webcrypto` 0.6.4 deklaruje `sdk: ^3.10.0`, ale zależy od `boring ^0.6.0`, który wymaga `sdk: ^3.13.3`. W efekcie potrzebny jest Dart ≥ 3.13.3, czyli wersja projektu [dok: pub.dev API `/api/packages/webcrypto`, `/api/packages/boring`; poprawka weryfikatora]. Na web wymaga secure context,
   tak samo jak oficjalny klient web, który bez HTTPS rzuca wyjątek [kod: client/lib/e2ee/rocketchat.e2e.ts `startClient`].
3. **Push:** oficjalna bramka `gateway.rocket.chat` doręcza tylko do oficjalnych aplikacji RC (ich projekt FCM i certyfikaty APNs). Do tego wymaga
   zarejestrowanego workspace'u i zgody na warunki [kod: server/configuration/pushNotification.ts; dok: https://docs.rocket.chat/docs/push].
   Własna aplikacja potrzebuje **własnego FCM** (konto Google, darmowe) i **własnego APNs** (płatne Apple Developer Program).
   Serwer nie obsługuje Web Push ani UnifiedPush [kod: brak `vapid`/`pushManager` w server/]. Desktop i web: tylko połączenie na żywo.
4. **Rozmowy:** w niezarejestrowanym CE nie ma dostawcy wideokonferencji (`no-videoconf-provider-app`) [serwer]. Aplikacji Jitsi z Marketplace nie da się
   zainstalować bez rejestracji [kod: ee/server/api/apps/rest.ts], a aplikacji prywatnych nie da się wgrać (`privateApps max 0`) [serwer].
   Wewnętrzne rozmowy głosowe (`media-calls`) w oficjalnym kliencie są ukryte za modułem licencji `teams-voip` [kod: client/providers/MediaCallProvider.tsx].
   **W CE realne jest tylko:** obsługa wiadomości `videoconf` z innych serwerów i link do zewnętrznego Jitsi. Rozmowy przesunąć na koniec backlogu.
5. **Workspace niezarejestrowany** [serwer: `licenses.info`]: `activeUsers` bez limitu (-1), `marketplaceApps` max 5 (ale instalacja wymaga rejestracji),
   `privateApps` max 0, brak modułów enterprise. **Pułapka:** mechanizm „air-gapped restriction” blokuje wysyłanie wiadomości (`restricted-workspace`),
   jeśli serwer przez ponad 10 dni nie wyśle statystyk do `collector.rocket.chat`. Jeśli serwer **nigdy** nie dostał `statsToken` (np. świeża instalacja bez internetu albo z `RC_DISABLE_STATISTICS_REPORTING=true` od początku), blokada działa **od razu** [kod: `server/cron/usageReport.ts:9-13` „If no token is passed, the workspace will be instantly restricted”; poprawka weryfikatora]. Teraz zostało 10 dni, czyli raport wychodzi codziennie
   [serwer: `Cloud_Workspace_AirGapped_Restrictions_Remaining_Days=10`; kod: ee/packages/license/src/AirGappedRestriction.ts].
   Serwer testowy musi mieć dostęp do internetu.
6. **CI (prywatne repo `gudaja/flutchat`, PRIVATE [serwer: `gh repo view`]):** od 2026 GitHub nie liczy minut z mnożnikami, tylko odejmuje
   dolary z puli: Free 12 USD/mies., Pro 18 USD/mies. Stawki: Linux 0,006, Windows 0,010, macOS 0,062 USD/min. Free starcza więc na ok. 2000 min Linux,
   ok. 1200 min Windows albo ok. 193 min macOS [dok: https://docs.github.com/en/billing/concepts/product-billing/github-actions].
   Self-hosted runnery są darmowe; planowana opłata 0,002 USD/min została odłożona [dok: docs + doniesienia, patrz §5].
   **Rekomendacja:** Linux, Android i web na ubuntu-latest przy każdym PR; Windows przy PR do master; macOS i iOS tylko ręcznie lub przy tagu.
   Testy integracyjne z serwerem RC wyłącznie na pc-test.
7. **HTTPS dla web:** najprostsze i sprawdzone jest `flutter run -d chrome` na `http://localhost`. Taka strona jest secure context
   (`crypto.subtle`, service worker, mediaDevices dostępne) i może wołać `http://pc-test…:3000` bez blokady mixed content [serwer: test headless Chrome 159].
   `tailscale serve` z HTTPS wymaga włączenia certyfikatów HTTPS w panelu tailnetu: teraz `CertDomains=None` [serwer: pc-test].

---

## 1. A) E2EE w RC 9.1.2

### 1.1 Model

- Każdy użytkownik ma parę **RSA-OAEP 2048, SHA-256, e=65537**. Klucz publiczny leży na serwerze jawnie, a klucz prywatny jest na serwerze
  zaszyfrowany kluczem wyprowadzonym z **hasła E2E** (PBKDF2) [kod: client/lib/e2ee/crypto/rsa.ts, keychain.ts].
- Każdy pokój szyfrowany (tylko typy `p` i `d`) ma **klucz pokoju** (AES). Dla każdego członka jest on zaszyfrowany jego kluczem publicznym RSA
  i zapisany w jego subskrypcji (`subscription.E2EKey`) [kod: rocketchat.e2e.room.ts].
- Wiadomość jest szyfrowana kluczem pokoju (nowe wersje AES-256-GCM, stare AES-128-CBC). Serwer zna tylko szyfrogram i metadane.
- Serwer nie odszyfrowuje niczego. Jest skrzynką na klucze i kolejką „kto czeka na klucz”.
- Stany klienta (web): `NOT_STARTED | DISABLED | LOADING_KEYS | READY | SAVE_PASSWORD | ENTER_PASSWORD | ERROR`.
  Pokój: `NOT_STARTED | DISABLED | ESTABLISHING | CREATING_KEYS | WAITING_KEYS | KEYS_RECEIVED | READY | ERROR` [kod: E2EEState.ts, E2ERoomState.ts].

### 1.2 Wersje algorytmów

| Element | v1 (stary, trzeba umieć ODCZYTAĆ) | v2 (obecny, używać do ZAPISU) | Podstawa |
|---|---|---|---|
| Klucz prywatny na serwerze | `{"$binary": base64(iv[16] ‖ AES-256-CBC(PKCS7))}`, PBKDF2-SHA256, sól = `userId`, **1000** iteracji | `{"iv": b64(12B), "ciphertext": b64(ct‖tag16), "salt": "v2:<userId>:<uuid>", "iterations": 100000}`, AES-256-GCM | kod: keychain.ts |
| Klucz pokoju (JWK) | `{"alg":"A128CBC","k":…16B,"kty":"oct","ext":true,"key_ops":["encrypt","decrypt"]}` | `{"alg":"A256GCM","k":…32B,…}` | kod: crypto/aes.ts |
| keyID pokoju | 12 znaków: `sha256(jwkString).slice(0,12)` (hex, RC ≥ 7.0) lub `base64(jwkString).slice(0,12)` (starsze) | `crypto.randomUUID()` (36 znaków) | kod: mobile/app/lib/encryption/room.ts:291-293; rocketchat.e2e.room.ts `createNewGroupKey` |
| Wiadomość | `content: {algorithm:"rc.v1.aes-sha2", ciphertext: kid[12] + base64(iv[16] ‖ ct)}` albo (najstarsze) `msg = kid[12] + base64(...)` bez `content` | `content: {algorithm:"rc.v2.aes-sha2", kid, iv: b64(12B), ciphertext: b64(ct‖tag)}` | kod: content.ts |
| Plik | AES-256-CTR, counter 16 B, `length: 64` (bez zmian) | to samo | kod: rocketchat.e2e.room.ts `encryptFile`, public/enc.js |

- Algorytm deszyfrowania klucza prywatnego wybiera się **po długości IV**: 16 B to AES-CBC, 12 B to AES-GCM [kod: keychain.ts `decryptKey`].
- Algorytm deszyfrowania wiadomości wynika z `alg` w JWK klucza pokoju (`A256GCM` daje GCM, `A128CBC` daje CBC), a nie z pola `algorithm` [kod: crypto/aes.ts].
- Mobile przy serwerze ≥ 7.13.0 tworzy już tylko v2, a dla starszych v1 [kod: mobile/app/lib/encryption/encryption.ts:226-245, room.ts:248-293].
  Nasz klient dla 9.x tworzy tylko v2, ale czyta oba formaty (historia, stare pokoje).
- `PrefixedBase64` (zaszyfrowany klucz pokoju w `E2EKey`, `E2ESuggestedKey`, `oldRoomKeys[].E2EKey`) = `prefiks(kid) + base64(256 B szyfrogramu RSA)`.
  Base64 ma zawsze **344 znaki**, więc kid = wszystko przed ostatnimi 344 znakami [kod: prefixed.ts]. Dla v2 łączna długość to 36 + 344 = 380 znaków [serwer].

### 1.3 Hasło E2E i KDF

- Przy pierwszym uruchomieniu (brak kluczy na serwerze) klient generuje parę RSA i **losowe hasło**: 12 słów z listy **BIP-39 English (2048 słów)**,
  losowanych bez obciążenia przez rejection sampling na uint32 [kod: helper.ts `generatePassphrase`, wordList.ts].
  Hasło pokazuje się użytkownikowi do zapisania (stan `SAVE_PASSWORD`). Web trzyma je w localStorage, dopóki użytkownik nie potwierdzi zapisania.
- Przy kolejnym urządzeniu: `e2e.fetchMyKeys` zwraca `private_key`, użytkownik wpisuje hasło i klient odszyfrowuje. Złe hasło daje błąd AES-GCM
  (`OperationError`), bo nie ma osobnej weryfikacji hasła [serwer: test].
- Zmiana hasła: ponowne zaszyfrowanie tego samego klucza prywatnego i `e2e.setUserPublicAndPrivateKeys` z `force: true` [kod: rocketchat.e2e.ts `changePassword`].
- **PUŁAPKA (kodowanie hasła):** web zamienia hasło na bajty jako „binary string” (Latin-1, `charCodeAt`) i rzuca `RangeError` dla znaków > 0xFF
  [kod: binary.ts, keychain.ts]. Mobile używa UTF-8 [kod: mobile/app/lib/encryption/encryption.ts `generateMasterKey`].
  Dla ASCII wynik jest identyczny. **Zalecenie:** dopuszczać tylko ASCII w haśle E2E albo kodować UTF-8 i ostrzegać, że polskie znaki
  nie zadziałają w kliencie web. Klucz prywatny JWK i sól to zawsze ASCII.
- PBKDF2: `PBKDF2(HMAC-SHA256, password, salt (bajty), iterations, 32 B)`. Wynik to klucz AES-256 (GCM dla v2, CBC do odczytu v1).
- Wektory testowe: załącznik A, `privateKeyV1` i `privateKeyV2` (z pośrednim `derivedKeyHex`).

### 1.4 Format kluczy użytkownika (z serwera)

`GET /api/v1/e2e.fetchMyKeys` [serwer]:
```json
// bez kluczy:
{"success": true}
// z kluczami (wartości to STRINGI z JSON-em w środku):
{"public_key": "{\"key_ops\":[\"encrypt\"],\"ext\":true,\"alg\":\"RSA-OAEP-256\",\"kty\":\"RSA\",\"n\":\"…\",\"e\":\"AQAB\"}",
 "private_key": "{\"iv\":\"iMoJWXZhPYVA1xzJ\",\"ciphertext\":\"+vchq/…(ok. 2300 zn.)\",\"salt\":\"v2:<userId>:<uuid>\",\"iterations\":100000}",
 "success": true}
```
- Odszyfrowany klucz prywatny to string JWK: `{"kty":"RSA","alg":"RSA-OAEP-256","e":"AQAB","n","d","p","q","dp","dq","qi","ext":true,"key_ops":["decrypt"]}`.
  Importować jako RSA-OAEP z hash SHA-256 [kod: crypto/rsa.ts].
- Klucz publiczny innych osób przychodzi jako string JWK (`e2e.getUsersOfRoomWithoutKey` → `users[].e2e.public_key`;
  `e2e.fetchUsersWaitingForGroupKey` → `public_key`).

### 1.5 Endpointy `e2e.*` (wszystkie wymagają `X-Auth-Token` i `X-User-Id`)

| Endpoint | Ciało/zapytanie | Odpowiedź / błędy | Uwagi |
|---|---|---|---|
| `GET e2e.fetchMyKeys` | – | `{public_key?, private_key?}` | [serwer] |
| `POST e2e.setUserPublicAndPrivateKeys` | `{public_key: string, private_key: string, force?: bool}` | 200 `{success:true}`; 400 `error-keys-already-set` (bez `force`, gdy klucze istnieją) [serwer] | Dodaje użytkownika do `usersWaitingForE2EKeys` wszystkich jego zaszyfrowanych pokoi bez klucza [kod: setUserPublicAndPrivateKeys.ts] |
| `POST e2e.requestSubscriptionKeys` | – (puste) | `{success:true}` [serwer] | Rozgłasza `notify.e2e.keyRequest` dla pokoi z `e2eKeyId`, w których użytkownik nie ma klucza |
| `POST e2e.setRoomKeyID` | `{rid, keyID}` | 400 `error-room-e2e-key-already-exists`, gdy pokój ma już keyID (wyścig: ktoś inny utworzył klucz) [serwer]; `error-invalid-room` | Atomowe „kto pierwszy, ten tworzy klucz” |
| `POST e2e.updateGroupKey` | `{rid, uid, key}` | `{success:true}` | `uid == ja`: zapis do `E2EKey` i zdjęcie z kolejki. `uid != ja`: zapis `E2ESuggestedKey` u `uid`. Działa przy `E2E_Enable=false` [serwer] |
| `GET e2e.getUsersOfRoomWithoutKey?rid=` | – | `{users:[{_id, e2e:{public_key}}]}` [serwer] | Członkowie z kluczem publicznym, bez `E2EKey` |
| `GET e2e.fetchUsersWaitingForGroupKey?roomIds[]=…` | max sensownie 10 pokoi | `{usersWaitingForE2EKeys:{[rid]:[{_id, public_key}]}}` | **Przy `E2E_Enable=false` zawsze `{}`** [serwer, kod] |
| `POST e2e.provideUsersSuggestedGroupKeys` | `{usersSuggestedGroupKeys:{[rid]:[{_id, key, oldKeys?:[{e2eKeyId, ts, E2EKey}]}]}}` | `{success:true}` | **Przy `E2E_Enable=false` nic nie robi, choć zwraca sukces** [serwer, kod] |
| `POST e2e.acceptSuggestedGroupKey` | `{rid}` | 400 `error-no-suggested-key-available`, `error-subscription-not-found` | Przenosi `E2ESuggestedKey` do `E2EKey` (i `suggestedOldRoomKeys` do `oldRoomKeys`, jeśli ich nie było) [serwer] |
| `POST e2e.rejectSuggestedGroupKey` | `{rid}` | jw. | Usuwa sugestię i dopisuje użytkownika z powrotem do kolejki oczekujących |
| `POST e2e.resetRoomKey` | `{rid, e2eKey, e2eKeyId}` | 403 bez uprawnienia `toggle-room-e2e-encryption`; `error-e2e-key-reset-in-progress` (blokada 10 s); `error-e2e-key-reset-failed` | Stare klucze trafiają do `oldRoomKeys` (max 10, od najnowszego), pozostali członkowie wracają do kolejki [serwer, kod: resetRoomKey.ts] |
| `POST users.resetE2EKey` | `{}` (własny) lub `{userId\|username}` (admin, `edit-other-user-e2ee`) | `{success:true}`, potem **wszystkie tokeny użytkownika są unieważniane** (następne żądanie zwraca 401) [serwer] | ✎ `twoFactorRequired` z `disableRememberMe`. Przy `Accounts_TwoFactorAuthentication_Enforce_Password_Fallback=true` (tak jest na serwerze testowym) **każdy** użytkownik z hasłem musi podać `x-2fa-code: <sha256 hex hasła>` i `x-2fa-method: password` (albo TOTP), inaczej dostaje 400 `totp-required`. Na serwerze testowym przeszło bez 2FA tylko dlatego, że konto było młodsze niż `Accounts_TwoFactorAuthentication_RememberFor=1800` s i nie miało TOTP ani e-mail 2FA [kod: `server/lib/2fa/code/index.ts:81-130,196-245`; serwer: ustawienia]. Klient musi więc poprosić o hasło |

Szyfrowanie pokoju:
- przy tworzeniu: `groups.create {name, members, extraData:{encrypted:true}}` → `group.encrypted=true` [serwer];
- przełączenie: `rooms.saveRoomSettings {rid, encrypted:true|false}` (uprawnienie `toggle-room-e2e-encryption`). Zadziałało także przy `E2E_Enable=false` [serwer];
- przy `E2E_Enable=true` ustawienia `E2E_Enabled_Default_DirectRooms`, `E2E_Enabled_Default_PrivateRooms` i `E2E_Force_Encryption_For_Private_Rooms`
  włączają szyfrowanie domyślnie. Wymuszenie przy próbie `encrypted:false` daje błąd `error-encrypted-private-rooms-enforced` [kod: server/lib/e2e/beforeCreateRoom.ts].

Pola stanu [serwer, kod]:
- **pokój:** `encrypted: bool`, `e2eKeyId: string`, `usersWaitingForE2EKeys: [{userId, ts}]` (max 50 przy resecie);
- **subskrypcja:** `E2EKey`, `E2ESuggestedKey`, `oldRoomKeys: [{e2eKeyId, ts, E2EKey}]`, `suggestedOldRoomKeys`.
  **Subskrypcja NIE ma pola `encrypted`** [serwer]. Web scala subskrypcję z pokojem, więc flagę trzeba brać z pokoju.

Ustawienia publiczne do odczytu przez klienta (wszystkie `public: true`) [kod: server/settings/e2e.ts]: `E2E_Enable` (domyślnie false),
`E2E_Allow_Unencrypted_Messages` (false), `E2E_Enabled_Default_DirectRooms`, `E2E_Enabled_Default_PrivateRooms`, `E2E_Force_Encryption_For_Private_Rooms`,
`E2E_Enable_Encrypt_Files` (true), `E2E_Enabled_Mentions` (true). Na serwerze testowym: `E2E_Enable=false`, `E2E_Enable_Encrypt_Files=true` [serwer].

### 1.6 Przepływy (jak robi to web 9.1.2)

**Start klienta** [kod: rocketchat.e2e.ts `startClient`]:
1. Na web: jeśli `!isSecureContext`, rzuca wyjątek (brak E2EE).
2. Lokalne klucze (secure storage), potem `e2e.fetchMyKeys`.
3. Serwer ma `private_key`, a lokalnie go nie ma: stan `ENTER_PASSWORD`, prośba o hasło, odszyfrowanie i import.
4. Serwer nie ma kluczy: generacja RSA, `e2e.requestSubscriptionKeys`, losowe hasło, `e2e.setUserPublicAndPrivateKeys` i stan `SAVE_PASSWORD`.
5. Stan `READY`: handshake pokoi, obsługa `E2ESuggestedKey` (accept/reject), odszyfrowanie `lastMessage` subskrypcji
   i co **10 s** dystrybucja kluczy (niżej).

**Handshake pokoju** [kod: rocketchat.e2e.room.ts `handshake`]:
- `sub.E2EKey` istnieje: unwrap RSA i import JWK, stan `READY`.
- Brak `room.e2eKeyId` (nowy pokój): `createGroupKey` = nowy A256GCM i UUID, `e2e.setRoomKeyID`. Przy `error-room-e2e-key-already-exists`
  klucz lokalny odrzucić i przejść do `WAITING_KEYS`. W przeciwnym razie `e2e.updateGroupKey` dla siebie, potem
  `e2e.getUsersOfRoomWithoutKey` i `e2e.provideUsersSuggestedGroupKeys` (dla każdego klucz zaszyfrowany jego RSA i ewentualnie `oldKeys`).
- `e2eKeyId` istnieje, a ja nie mam klucza: `WAITING_KEYS` i wysłanie żądania przez DDP `stream-notify-room-users` z eventem
  `${rid}/e2ekeyRequest` i argumentami `[rid, e2eKeyId]` (web: `sdk.publish('notify-room-users', …)`; mobile:
  `methodCall('stream-notify-room-users', `${rid}/e2ekeyRequest`, rid, e2eKeyId)` [kod: mobile/app/lib/services/restApi.ts:95]).
  Serwer dostarcza to innym członkom jako `stream-notify-user` `${uid}/e2ekeyRequest` z argumentami `[rid, keyId]`
  [kod: packages/ddp-client/src/types/streams.ts:168]. Mobile w odpowiedzi woła `provideRoomKeyToUser` [kod: mobile/app/lib/methods/subscriptions/rooms.ts:429].
  W 9.1.2 web na ten event nie reaguje i polega na dystrybucji okresowej [kod: brak subskrybenta w client/].
- Zmiana `room.e2eKeyId` (ktoś zresetował klucz): stan `WAITING_KEYS` i czyszczenie klucza [kod: `onRoomKeyReset`].

**Dystrybucja okresowa** (co 10 s, web i mobile) [kod: rocketchat.e2e.ts `initiateKeyDistribution`; mobile constants.ts `KEY_DISTRIBUTION_INTERVAL=10000`]:
z pokoi, w których `room.usersWaitingForE2EKeys` jest niepuste (i nie ma mnie w kolejce), losuje do 10 pokoi, w których sam mam klucz.
Potem `e2e.fetchUsersWaitingForGroupKey`, szyfrowanie klucza (i starych kluczy) dla każdego oczekującego i `e2e.provideUsersSuggestedGroupKeys`.
Odbiorca dostaje `E2ESuggestedKey` w subskrypcji (zmiana przez `subscriptions-changed`), próbuje ją zaimportować
i woła `acceptSuggestedGroupKey` albo `rejectSuggestedGroupKey`.

### 1.7 Format wiadomości

Wysyłanie (REST, sprawdzone) [serwer]:
```json
POST /api/v1/chat.sendMessage
{"message": {"_id": "<własne id>", "rid": "<rid>", "msg": "", "t": "e2e", "e2e": "pending",
  "content": {"algorithm": "rc.v2.aes-sha2", "kid": "5338dd75-5d38-43ad-929d-2449b8479c52",
              "iv": "feLkjGpJEhjL0dHX", "ciphertext": "ouf4v1bvoHA7/Ww4sEmuHlUkVw3xZMQVgpj2Od6JmAsZVEwjM8mLiNYIwSY09Rvj"},
  "e2eMentions": {"e2eUserMentions": ["@bob"], "e2eChannelMentions": ["#general"]}}}
```
- Tekst jawny przed szyfrowaniem: `EJSON.stringify({msg, attachments})` jako UTF-8. Na żywo `{"msg":"Tajna wiadomość 🔐"}`
  (pole `attachments: undefined` znika) [kod: rocketchat.e2e.room.ts `encryptMessageContent`; serwer].
  Mobile szyfruje `{"msg": "..."}` [kod: mobile room.ts `encrypt`].
- Przy odczycie obsłużyć 3 kształty [kod: `decrypt`]: `{msg, ...}` (nowy), `{text, ...}` bez `msg` (stary v1: `{_id, text, userId, ts:{$date}}`, `text` przechodzi
  do `msg`) oraz dowolny obiekt (np. pliki: `{attachments, files, file, msg}`). Daty w EJSON mają postać `{"$date": ms}`.
- Serwer zostawia `e2e: "pending"` na zawsze. `"done"` ustawia wyłącznie klient lokalnie po odszyfrowaniu [serwer: historia pokazuje `pending`].
- `e2eMentions` są jawne (serwer liczy z nich powiadomienia), gdy `E2E_Enabled_Mentions=true` [kod: client/views/root/hooks/loggedIn/useE2EEncryption.ts].
- Wiadomości zaczynające się od `/` (komendy) nie są szyfrowane [kod: `shouldConvertSentMessages`].
- Edycja: `chat.update {roomId, msgId, content, e2eMentions?}`. Schemat ma wariant „encrypted” z dyskryminatorem `algorithm` [kod: packages/rest-typings/src/v1/chat.ts:446-553].
- Przypięta wiadomość E2E: `t: "message_pinned_e2e"`, `attachments[0].content` = zaszyfrowana treść [kod: core-typings IMessage.ts:383].
- Cytaty: link do wiadomości w tekście. Klient pobiera `chat.getMessage?msgId=`, odszyfrowuje ją i dokleja jako attachment-cytat [kod: rocketchat.e2e.ts `parseQuoteAttachment`].
- Brak klucza dla `kid`: szuka w `oldRoomKeys` po `e2eKeyId == kid`, a jeśli nie znajdzie, pokazuje „E2E_indecipherable” [kod: `retrieveDecryptionKey`].
- Jawne wiadomości w zaszyfrowanym pokoju: przy `E2E_Enable=true` i `E2E_Allow_Unencrypted_Messages=false` serwer odrzuca je błędem
  `error-not-allowed` [kod: meteor-methods/messages/sendMessage.ts:93-103]. Na serwerze testowym (E2E wyłączone) przechodzą [serwer].
- Serwer nie przeszukuje treści E2E. Desktop ma osobny moduł `e2eeSearch` (lokalne wyszukiwanie) [kod: desktop/src/e2eeSearch].
- Powiadomienia e-mail mają treść „Encrypted_message_preview_unavailable” [kod: server/lib/notifications/message/email.js:54].

### 1.8 Pliki E2E (sprawdzone end-to-end) [serwer; kod: client/lib/chats/flows/uploadFiles.ts, processMessageUploads.ts, uploads.ts]

1. Klucz pliku: `AES-CTR 256` (JWK `{"alg":"A256CTR","kty":"oct","k":…,"ext":true,"key_ops":["encrypt","decrypt"]}`), losowy `iv` (counter) **16 B**,
   `length: 64`. Szyfrogram ma tę samą długość co plik (600 → 600 B) [serwer].
2. `sha256` z **jawnego** pliku (hex). Nazwa wysyłanego pliku = `sha256hex(nazwa_oryginalna)`, typ nieistotny: serwer zapisał `application/octet-stream` [serwer].
3. `POST /api/v1/rooms.media/{rid}` (multipart): `file` (szyfrogram) i `content` = JSON-string zaszyfrowanego (v2) obiektu
   `{type, typeGroup, name, encryption:{key: <JWK>, iv: <b64>}, hashes:{sha256}}`. Odpowiedź: `{"file":{"_id","url":"/file-upload/<id>/<hash>"}}` [serwer].
4. `POST /api/v1/rooms.mediaConfirm/{rid}/{fileId}` z ciałem `{msg:"", t:"e2e", content: <v2 z {attachments, files, file, msg}>, fileContent: <to samo co w kroku 3>}`.
   Attachment (wewnątrz szyfrogramu): `{title, type:"file", title_link: url, title_link_download:true, encryption:{key, iv}, hashes:{sha256}, fileId,`
   plus `image_url|audio_url|video_url`, `*_type`, `*_size`, `image_dimensions` lub `size` i `format`}.
5. Serwer dokłada jawne `file`, `files` i `attachments` z nazwą-hashem (dla klientów bez E2E). Klient bierze dane z odszyfrowanego `content` [serwer].
6. Pobranie: `GET {ROOT_URL}/file-upload/<id>/<hash>` z nagłówkami `X-Auth-Token`/`X-User-Id` (bez nich 403), potem AES-CTR decrypt
   i porównanie sha256 [serwer: zgodność potwierdzona].
   Web robi to w service workerze `enc.js` (URL z `/file-decrypt/` i parametrem `?key=base64(JSON{key,iv,name,type})`) [kod: public/enc.js].
   Klient Flutter odszyfrowuje w pamięci lub strumieniowo (`AesCtrSecretKey.decryptStream`).
7. `groups.files` zwraca `content` (zaszyfrowane metadane: prawdziwa nazwa i typ) [serwer].

**Pułapka AES-CTR:** WebCrypto z `length: 64` inkrementuje tylko prawe 64 bity licznika (zawija się w nich). „Zwykłe” CTR/SIC (np. pointycastle)
inkrementuje 128 bitów. Wyniki różnią się tylko przy przepełnieniu dolnych 64 bitów (pomijalnie rzadkie, ale możliwe). `webcrypto` w Dart ma parametr
`length`, więc zachowuje się identycznie [dok: https://pub.dev/documentation/webcrypto/latest/webcrypto/AesCtrSecretKey-class.html].
Firefox ma błąd przy zawijaniu licznika AES-CTR [dok: pub.dev/packages/webcrypto].

### 1.9 Reset

- **Klucz pokoju** (`e2e.resetRoomKey`): klient tworzy nowy klucz i UUID, szyfruje go swoim RSA i wysyła `{rid, e2eKey, e2eKeyId}`.
  Na żywo: nowy `e2eKeyId`, `usersWaitingForE2EKeys` zawiera pozostałych, u nich `E2EKey` zniknął, a `oldRoomKeys=[{e2eKeyId:<stary>, ts, E2EKey(380 zn.)}]` [serwer].
  Pozostali dostają nowy klucz przez dystrybucję okresową. Stare wiadomości odszyfrowują z `oldRoomKeys`.
- **Klucze użytkownika** (`users.resetE2EKey`): kasuje `e2e` użytkownika, jego `E2EKey` we wszystkich subskrypcjach i miejsca w kolejkach,
  **wylogowuje wszystkie sesje** i opcjonalnie wysyła e-mail [kod: server/lib/resetUserE2EKey.ts; serwer: następne żądanie 401].
  Po ponownym logowaniu klient tworzy nowe klucze. Stara historia jest stracona, jeśli nikt nie przekaże starych kluczy przez `oldKeys`.
  Testować tylko na własnych użytkownikach (`r-<temat>-…`).

### 1.10 Push i E2E

Dla `t: "e2e"` payload pusha zawiera `msg` i `content` (szyfrogram) [kod: server/lib/notifications/message/mobile.js:55].
Tekst powiadomienia to „Encrypted_message” [kod: server/lib/notifications/message/index.ts:26]. Mobile odszyfrowuje treść w natywnym handlerze
(klucze w pamięci urządzenia). U nas ta funkcja jest na koniec backlogu.

### 1.11 Pakiety Dart

| Pakiet | Platformy | RSA-OAEP-256 + JWK | AES-GCM/CBC/CTR(length) | PBKDF2 | Uwagi |
|---|---|---|---|---|---|
| **`webcrypto` 0.6.4** (google.dev, opublikowany 2026-12-10) | Android, iOS, Linux, macOS, Windows, Web | tak (`RsaOaepPrivateKey.importJsonWebKey(jwk, Hash.sha256)`, `exportJsonWebKey`) | tak, CTR z `counter` i `length` | tak (`Pbkdf2SecretKey.deriveBits`) | Natywnie BoringSSL przez `package:boring` (Dart hooks / native assets). Prebuilt pobierany przy budowaniu, na Linuksie wymaga glibc ≥ 2.34 (pc-test ma 2.43) [serwer]. Wymaga Dart ≥ 3.13.3 przez zależność `boring ^0.6.0` (sam pakiet deklaruje `^3.10.0`) [dok: pub.dev API]. Na web wymaga secure context (`fillRandomBytes` działa bez niego). Operacje natywne idą na głównym wątku: RSA keygen robić w `Isolate.run` [dok: pub.dev/packages/webcrypto] |
| `cryptography` 2.9.0 (+ `cryptography_flutter`) | 6 | **brak RSA-OAEP** (RSA tylko do podpisów) | tak | tak | Nie pokrywa RSA-OAEP, więc odpada jako jedyny pakiet [dok: pub.dev/packages/cryptography] |
| `pointycastle` 4.0.0 | 6, czysty Dart | OAEP jest (SHA-256 przez `OAEPEncoding.withSHA256` [niepotwierdzone]), JWK ręcznie | tak (CTR = SIC 128-bit, patrz pułapka) | tak | Fallback bez secure context. Wolny RSA keygen (sekundy, a w JS jeszcze więcej) [niepotwierdzone] |

**Rekomendacja:** `webcrypto` jako jedyna implementacja i cienka warstwa `E2eCrypto` (interfejs) nad nim. Pozwala to na testy
z wektorami (załącznik A) i ewentualną podmianę. Na web bez secure context E2EE jest wyłączone (jak w oficjalnym kliencie).
Klucz prywatny i hasło trzymać w `flutter_secure_storage` (na web localStorage, jak oficjalny klient web [kod: client/lib/sdk/storage]).

### 1.12 Wektory testowe

Załącznik A zawiera deterministyczne wektory wygenerowane implementacją wierną klientowi web (WebCrypto w Node 25, te same wywołania co
`client/lib/e2ee`). Załącznik B zawiera tę referencyjną implementację. Wektory:
1. `privateKeyV2`: hasło, userId i sól, z których wychodzi `derivedKeyHex` i `stored` (iv/ciphertext). Test: decrypt i porównanie z `plaintext`.
2. `privateKeyV1`: format `$binary`, 1000 iteracji, AES-CBC.
3. `messageV2`: JWK A256GCM, kid, IV, z których wychodzi `content`. Test w obie strony (szyfrowanie z podanym IV musi dać identyczny `ciphertext`).
4. `messageV1`: JWK A128CBC, stary format `kid[12]+base64(iv16‖ct)` i stary JSON `{_id,text,userId,ts}`.
5. `fileCtr`: AES-CTR z counterem 16 B, `length 64` i sha256.
6. `rsaWrap`: klucz prywatny JWK i `wrappedRoomKey` (PrefixedBase64). RSA-OAEP jest losowe, więc wektor służy tylko do deszyfrowania.
   Test: unwrap, porównanie z `expectedPlaintext` i `kid`.

Test interoperacyjności na żywo: ten sam przepływ co skrypt `e2elive.mjs` (załącznik B opisuje kroki). Dwóch użytkowników `r-…`: klucze,
pokój `extraData.encrypted`, `setRoomKeyID`, `updateGroupKey` (dla siebie i dla drugiego, bo `provideUsersSuggestedGroupKeys` przy wyłączonym E2E nic nie robi),
`acceptSuggestedGroupKey`, wysłanie i odczyt. Gdy klient Flutter będzie gotowy, podstawić go za jedną ze stron.

### 1.13 Pułapki E2EE (zebrane)

- `provideUsersSuggestedGroupKeys` i `fetchUsersWaitingForGroupKey` przy `E2E_Enable=false` udają sukces [serwer].
- `subscription` nie ma `encrypted`, więc flagę brać z pokoju [serwer].
- `public_key` i `private_key` to stringi z JSON-em w środku, nie obiekty [serwer].
- Hasło spoza Latin-1 psuje zgodność z web (patrz 1.3).
- `kid` v1 ma 12 znaków (przy parsowaniu v1 obciąć 12 znaków), a v2 to UUID w osobnym polu.
- `E2EKey` może mieć dowolny prefiks. Dzielić od końca (ostatnie 344 znaki), nie od początku.
- `chat.sendMessage` dla e2e: `msg: ""`. Treść nigdy w `msg`, z wyjątkiem najstarszego formatu v1 przy odczycie.
- `e2e:"pending"` w historii nie oznacza błędu.
- Wyścig tworzenia klucza: dwóch członków jednocześnie, wygrywa `setRoomKeyID`, a przegrany czeka (`error-room-e2e-key-already-exists`).
- Mobile przy błędzie importu odrzuca sugerowany klucz (`reject`), co wrzuca użytkownika z powrotem do kolejki. Nie robić pętli.
- `users.resetE2EKey` wylogowuje wszędzie. Nie wolno go wołać na alice, bob ani carol.

---

## 2. B) Rozmowy (wideo i głos)

### 2.1 Wideokonferencje (`video-conference.*`)

- Architektura: serwer zarządza rozmową (`VideoConference` w bazie, wiadomość `t: "videoconf"`, dzwonienie), a mediami zajmuje się **aplikacja-dostawca**
  (Apps-Engine: Jitsi, Pexip, BigBlueButton…) [kod: server/api/v1/videoConference.ts; dok: https://developer.rocket.chat/docs/video-conferencing-apps].
- Na serwerze testowym [serwer]:
  - `GET video-conference.providers` → `{"data":[]}`;
  - `GET video-conference.capabilities` → 400 `no-videoconf-provider-app`;
  - `POST video-conference.start {roomId, allowRinging}` → 400 `no-videoconf-provider-app`;
  - `GET video-conference.list?roomId=` → `{"data":[],"offset":0,"count":0,"total":0}`;
  - `VideoConf_Default_Provider=""`, `VideoConf_Mobile_Ringing=false`.
- Endpointy (OpenAPI): `start`, `join`, `cancel`, `info`, `list`, `providers`, `capabilities`, `decline`, `leave`, `heartbeat`, `ring`, `rename`,
  `add-participants`, `share-chat`, `joinable`, `jitsi.update-timeout` [kod: openapi/*.yaml].
  `start` ma limit 3 żądania na 60 s i wymaga uprawnienia `call-management` oraz prawa pisania w pokoju. `join` (2/5 s) zwraca URL do otwarcia
  (przeglądarka lub WebView) [kod: videoConference.ts:178-260].
- Zdarzenia: `stream-notify-user` `${uid}/video-conference` z argumentami `{action, params:{callId, uid, rid}}` [kod: ddp-client/src/types/streams.ts]
  i `notify-room` `${rid}/videoconf`.
- **Jitsi w CE:** aplikację instaluje się z Marketplace, a pobranie paczki wymaga tokenu workspace'u ze scope `marketplace:download`, czyli rejestracji
  [kod: ee/server/api/apps/rest.ts:300-305]. Wgranie paczki prywatnej blokuje limit `privateApps max 0` [serwer: licenses.info].
  **Na serwerze testowym wideokonferencji nie da się uruchomić** bez rejestracji (decyzja właściciela).
- Stare wbudowane WebRTC (`WebRTC_Enable_*`) i stare ustawienia Jitsi (`Jitsi_Enabled`) **nie istnieją w 9.1.2** (settings/... → 400) [serwer].
- Realne dla klienta: (1) wyświetlanie wiadomości `videoconf` (blok UI-Kit) i przycisk „Dołącz” (`video-conference.join` → URL); (2) przycisk
  „Rozmowa” tylko, gdy `video-conference.capabilities` zwraca 200; (3) awaryjnie wysłanie linku `https://meet.jit.si/<losowe>` jako zwykłej wiadomości
  (poza integracją RC).

### 2.2 Wewnętrzne rozmowy głosowe (media-calls, „VoIP TeamCollab”)

- Pakiety `packages/media-signaling` (protokół klienta) i `ee/packages/media-calls` (serwer). Sygnalizacja idzie przez DDP: klient zapisuje do
  `stream-notify-user` `${uid}/media-calls` (string JSON `ClientMediaSignal`), a serwer odpowiada przez `stream-notify-user` `${uid}/media-signal`
  (`ServerMediaSignal`) [kod: packages/ui-voip (writeStream/notifyUserStream), packages/streamer/src/notifications.module.ts:346].
  Media to WebRTC peer-to-peer. ICE: `VoIP_TeamCollab_Ice_Servers` i `VoIP_TeamCollab_TURN_Servers`.
- REST: `media-calls.answer`, `media-calls.state` (na serwerze `{"calls":[]}`), `media-calls.stateSignals`, `media-calls.info` (404 dla złego id),
  `call-history.list` (`{"items":[]}`) [serwer].
- Uprawnienia `allow-internal-voice-calls`, `allow-external-voice-calls` i `allow-screen-share-voice-calls` mają role `admin` i `user` [serwer].
- **Licencja:** wszystkie ustawienia `VoIP_TeamCollab_*` są rejestrowane dopiero przy ważnej licencji z modułem `teams-voip` (na serwerze → 400) [kod: ee/server/settings/voip.ts,
  ee/server/configuration/voip.ts; serwer]. Oficjalny klient web włącza UI tylko przy `useHasLicenseModule('teams-voip')`
  [kod: client/providers/MediaCallProvider.tsx]. Serwis `MediaCallService` startuje zawsze, a obsługa sygnałów sprawdza tylko uprawnienia, nie licencję
  [kod: server/services/startup.ts:63, services/media-call/service.ts]. Technicznie więc sygnalizacja mogłaby działać bez licencji [niepotwierdzone].
  **Nie budować na tym:** to obejście ograniczenia licencyjnego, bez ICE/TURN z ustawień, i może zniknąć w kolejnej wersji.
- Rekomendacja: w backlogu „Rozmowy głosowe 1:1 (media-calls)” jako funkcja **tylko dla serwerów z licencją** (wykrywanie przez `licenses.info` →
  `activeModules` zawiera `teams-voip`). Pakiet `flutter_webrtc` [niepotwierdzone: wsparcie Linux/Windows w aktualnej wersji sprawdzić przed startem].

---

## 3. C) Push

### 3.1 Rejestracja tokenu [serwer; kod: server/api/v1/push.ts]

```
POST /api/v1/push.token
{"id": "<stały id urządzenia, opcjonalny>", "type": "gcm" | "apn", "value": "<token FCM/APNs>", "appName": "<bundle id / package name>", "voipToken": "<opcjonalny>"}
→ 200 {"result":{"_id":"r-adv-device-1","tokenType":"apn","tokenValue":"…","appName":"pl.example.flutchat","userId":"…","enabled":true,"createdAt":"…","_updatedAt":"…"},"success":true}
```
- `type` dopuszcza tylko `gcm` i `apn`. `fcm` i `voip` dają 400 `error-invalid-params` „must be equal to one of the allowed values” [serwer].
- (weryfikacja) `id` jest kluczem dokumentu: drugie `push.token` z tym samym `id` **nadpisuje** poprzedni wpis, także innego typu (`gcm` → `apn`, ten sam `_id`, `createdAt` bez zmian) [serwer]. Jedno urządzenie = jeden token.
- Token jest wiązany z hashem bieżącego `X-Auth-Token`. Wylogowanie (usunięcie loginToken) usuwa go [kod: push.ts]. Mobile podaje `id` = unikalny id urządzenia (RC ≥ 8.0) [kod: mobile restApi.ts:1195-1201].
- `DELETE /api/v1/push.token {"token": "<wartość>"}` → 200, a drugi raz 404 „Resource not found” [serwer].
- `GET /api/v1/push.info` → `{"pushGatewayEnabled":true,"defaultPushGateway":true}` [serwer]. Pole `pushGatewayEnabled` oznacza tylko `Push_enable`, a nie to, czy bramka faktycznie działa.

### 3.2 Jak serwer wysyła [kod: server/lib/notifications/push/push.ts, fcm.ts, apn.ts; configuration/pushNotification.ts]

- **Bramka** jest używana tylko, gdy `Push_enable_gateway && Register_Server && Cloud_Service_Agree_PrivacyTerms`. Wtedy
  `POST {Push_gateway}/push/{gcm|apn}/send` z `{token, options: <notification>}` i `Authorization: Bearer <token workspace'u z chmury>`.
  Na serwerze testowym `Register_Server=false` i `Cloud_Service_Agree_PrivacyTerms=false`, więc **bramka nie jest używana** [serwer]. Wtedy serwer sam przechodzi na wysyłkę natywną, niezależnie od `Push_enable_gateway` [kod: `configuration/pushNotification.ts:11-13`, `push.ts:438-449`].
  Uwaga (weryfikacja): konfiguracja APNs jest wczytywana tylko w `settings.watch('Push_enable')`, czyli przy starcie albo przełączeniu `Push_enable`. Po wgraniu certyfikatu trzeba przełączyć `Push_enable` albo zrestartować serwer. FCM czyta `Push_google_api_credentials` przy każdej wysyłce [kod: `pushNotification.ts:6-60`, `push.ts:242`].
- **Natywnie** (bez bramki):
  - FCM HTTP v1: ustawienie `Push_google_api_credentials` = JSON konta serwisowego Firebase (`client_email`, `project_id`, `private_key_id`, `private_key`).
    Serwer pobiera OAuth token (scope `firebase.messaging`) i wysyła `https://fcm.googleapis.com/v1/projects/{project_id}/messages:send`.
    Kody 403 (SENDER_ID_MISMATCH) i 404 usuwają token; 429 i 5xx są ponawiane.
  - APNs: `Push_apn_cert`, `Push_apn_key` i `Push_apn_passphrase` (PEM, certyfikat **.p12**, nie klucz .p8). Przy `Push_production=false` używa wariantów `*_dev_*`.
    `topic` = `appName` z `push.token` (dla `voip`: `appName + ".voip"`), więc **appName musi równać się bundle id**.
- **Dlaczego oficjalna bramka nie doręczy pushy do naszej aplikacji:** bramka wysyła przez projekt FCM i certyfikaty APNs Rocket.Chat.
  Token FCM wystawiony dla naszego projektu Firebase da `SENDER_ID_MISMATCH`, a APNs odrzuci `topic` innego bundle id (certyfikat RC jest wydany dla bundle id RC).
  Dokumentacja: „The official mobile apps only work with the Rocket.Chat gateway”. Aplikacje white-label używają własnych poświadczeń APN i FCM
  [dok: https://docs.rocket.chat/docs/push]. Do tego bramka wymaga rejestracji i ma limit **10 000 pushy/mies.** dla community. Limit dotyczy pushy przez bramkę („Push notifications sent through the Rocket.Chat gateway count toward your workspace's monthly limit”), a wysyłka natywna (własne FCM/APNs) idzie z serwera bezpośrednio [dok: https://docs.rocket.chat/docs/push-notifications; kod: `push.ts:438-449`].

### 3.3 Payload [serwer: `push.get`; kod: PushNotification.ts, message/mobile.js, fcm.ts]

FCM (natywnie):
```json
{"message": {"token": "…",
  "notification": {"title": "r-adv-e2e-a", "body": "Test push @r-adv-push"},
  "data": {"ejson": "<EJSON.stringify(payload)>", "msgcnt": "1", "soundname": "default", "notId": "636720173", "style": "inbox", "image": "<favicon URL>"},
  "android": {"priority": "HIGH"}}}
```
`payload` (po zdekodowaniu `data.ejson`):
```json
{"host": "http://<host-z-ROOT_URL>:3000/", "messageId": "xjq5JH3tMFf6AbYT6", "notificationType": "message",
 "rid": "…", "sender": {"_id","username","name"}, "senderName": "r-adv-e2e-a", "type": "d", "name": "<nazwa pokoju lub ''>",
 "messageType": "<t wiadomości>", "tmid": "<id wątku>", "msg": "<tylko t=e2e>", "content": "<tylko t=e2e>"}
```
- `notId` = 32-bitowy hash `uniqueID|rid` (stały dla pokoju). Służy do grupowania i zastępowania powiadomień.
- `title`: nazwa pokoju z `#` dla grup (`roomName`) albo nazwa nadawcy dla DM. `text`: `"nadawca: treść"` w grupach.
- `apn.category`: `MESSAGE` (z akcją „Odpowiedz”) lub `MESSAGE_NOREPLY` (pokój tylko do odczytu albo wyciszony).
- Wiadomość tylko z ID (`notificationType: "message-id-only"`, bez `rid` i treści, tytuł pusty, tekst „You have a new message”) jest wysyłana, gdy
  `Push_request_content_from_server=true`. To ustawienie **enterprise** (`invalidValue: false`, moduł `push-privacy`), więc w CE efektywnie jest false,
  mimo że `settings/Push_request_content_from_server` zwraca `true` [kod: server/settings/push.ts; serwer].
  Klient po takim pushu woła `GET /api/v1/push.get?id=<messageId>` [kod: mobile android/.../LoadNotification.java:127].
- `GET push.get?id=` [serwer]: 200 `{"data":{"message":{…pełna wiadomość z md…},"notification":{…jak wyżej…}}}`; 403 `error-not-allowed`
  (brak dostępu do pokoju); 400 `error-message-not-found`. **Pułapka:** `notification.userId` w odpowiedzi to id **nadawcy**, nie odbiorcy [serwer].
- Kiedy serwer wysyła push: preferencja `mobilePushNotifications` (`all|mentions|nothing`, domyślnie konto `pushNotifications:"all"` [serwer: /me]).
  Kolejka opóźnia push o **120 s dla `online`**, a dla `away`/`offline` wysyła od razu. Przeczytanie (subskrypcja) czyści kolejkę
  [kod: server/lib/notifications/queue/NotificationQueue.ts: NOTIFICATIONS_SCHEDULE_DELAY_ONLINE=120]. Pushe są tylko do mobile.
  Desktop i web dostają `stream-notify-user` `${uid}/notification` (`INotificationDesktop`: `title`, `text`, `payload{_id, rid, tmid, sender, type, name, message:{msg}}`)
  wyłącznie przy aktywnym połączeniu DDP [kod: core-typings INotification.ts:52; client/views/root/hooks/loggedIn/useNotifyUser.ts].

### 3.4 Web push, UnifiedPush, desktop

- **Web Push (VAPID)**: brak w serwerze RC 9.1.2 (żadnych `vapid`, `pushManager` ani `web-push`) [kod]. Na web powiadomienia działają tylko przy otwartej karcie
  (DDP i `Notification` API, które wymaga secure context i zgody).
- **UnifiedPush**: brak w serwerze [kod]. Możliwe obejścia (wszystkie [niepotwierdzone], żadne nie jest gotowe):
  (a) własny mikroserwis udający bramkę (`/push/gcm/send`), który przekłada na ntfy/UnifiedPush. Wymaga `Register_Server=true` i `Cloud_Service_Agree_PrivacyTerms=true`
  (`shouldUseGateway`), co na niezarejestrowanym serwerze jest hackiem; (b) bot z uprawnieniami, który słucha strumieni i publikuje do ntfy (prywatność, skalowanie).
  Na razie nie robić.
- **Desktop (Windows, Linux, macOS)**: oficjalny Electron nie ma pusha i powiadamia z web-klienta przez żywe połączenie [kod: desktop/src/notifications].
  W Flutterze: utrzymywać DDP w tle (tray, autostart) i lokalne powiadomienia (`flutter_local_notifications` lub odpowiednik) [niepotwierdzone: wybór pakietu].
- **Android bez Google**: opcjonalny foreground service z utrzymywanym WebSocketem (koszt baterii, ostra polityka Androida 14+ co do typów FGS) [niepotwierdzone].

### 3.5 Co działa bez kont Apple i Google

| Platforma | Bez konta | Z kontem |
|---|---|---|
| Android | APK podpisany własnym keystore, sideload; powiadomienia tylko przy aktywnym połączeniu | Firebase (konto Google, darmowe): FCM i `Push_google_api_credentials` na serwerze (zmiana ustawienia globalnego: decyzja właściciela). Play Store: jednorazowe 25 USD [niepotwierdzone: kwota] |
| iOS | nic na urządzeniu bez Maca. Z Makiem i darmowym Apple ID: instalacja deweloperska na 7 dni, bez pusha i bez działania w tle | Apple Developer Program (99 USD/rok [niepotwierdzone: kwota]): APNs certyfikat .p12 → PEM na serwer, TestFlight, App Store |
| macOS | build niepodpisany lub ad-hoc (Gatekeeper ostrzega) | notaryzacja wymaga płatnego konta |
| Windows | build, zip lub msix z certyfikatem self-signed (trzeba zaufać certyfikatowi) | certyfikat do podpisu kodu (płatny) lub Microsoft Store |
| Linux | wszystko (deb, AppImage, flatpak, snap) | Snap Store, Flathub (darmowe konta) |
| Web | build i hosting HTTPS | – |

---

## 4. D) Workspace niezarejestrowany CE 9.1.2

[serwer: `licenses.info`, `cloud.registrationStatus`, `settings/*`]
```json
"license": {"activeModules": [], "preventedActions": {"activeUsers": false, "guestUsers": false, "roomsPerGuest": false, "privateApps": true,
  "marketplaceApps": false, "monthlyActiveContacts": false},
  "limits": {"activeUsers": {"max": -1}, "guestUsers": {"max": -1}, "privateApps": {"max": 0}, "marketplaceApps": {"max": 5}, "monthlyActiveContacts": {"max": -1}},
  "hasValidLicense": false}
"registrationStatus": {"workspaceRegistered": false, "workspaceId": "", "uniqueId": "eb149ce7-…", "token": "", "email": "rcadmin@example.com"}
```
- Użytkownicy: bez limitu (`max -1`). Domyślne limity bez licencji to tylko `privateApps: 0` i `marketplaceApps: 5` (`prevent_action`)
  [kod: ee/packages/license/src/validation/validateDefaultLimits.ts]. `licenses.info` dla zwykłego użytkownika zwraca puste `limits` [serwer].
- Aplikacje: prywatnych 0, z Marketplace do 5, ale instalacja wymaga rejestracji (patrz 2.1). ✎ Poprawka weryfikatora: `GET /api/apps/installed` (bez `/v1`) zwraca **200 `{"apps":[],"success":true}`** zarówno dla admina, jak i dla zwykłego użytkownika; 404 daje `GET /api/apps` [serwer].
- Push: bez rejestracji nie ma bramki, tylko natywny FCM lub APNs z własnymi poświadczeniami (patrz 3.2).
- Moduły enterprise wyłączone: `teams-voip` (rozmowy), `push-privacy` (push tylko z ID), czytane potwierdzenia itd.
  Klient powinien wykrywać funkcje przez `licenses.info.license.activeModules` i ustawienia, a nie przez wersję.
- **Air-gapped restriction** [kod: ee/packages/license/src/AirGappedRestriction.ts, server/cron/usageReport.ts, ee/server/patches/airGappedRestrictionsWrapper.ts]:
  bez licencji serwer codziennie wysyła statystyki do `https://collector.rocket.chat/` i zapisuje `statsToken`. Po 3 dniach + 7 dniach ostrzeżeń od ostatniego tokenu,
  a przy braku jakiegokolwiek zapisanego tokenu natychmiast, REST `chat.sendMessage`, `chat.postMessage`, `chat.update`, `rooms.mediaConfirm` i `rooms.createDiscussion` rzucają `restricted-workspace`
  [kod: `ee/packages/license/src/AirGappedRestriction.ts:7-8,47-49,63-66`; `server/api/v1/chat.ts:383,846,969`, `rooms.ts:364,617`; weryfikacja].
  Teraz `Cloud_Workspace_AirGapped_Restrictions_Remaining_Days=10` (pełny zapas) [serwer]. Wnioski:
  (1) serwer testowy wymaga dostępu do internetu; (2) zmienna `RC_DISABLE_STATISTICS_REPORTING=true` wyłącza wysyłkę i **doprowadzi do blokady**.
  Compose ustawia `OVERWRITE_SETTING_Statistics_reporting=false`, ale to nie zatrzymuje raportu, który decyduje o blokadzie [kod: sendUsageReport.ts];
  (3) klient powinien obsłużyć błąd `restricted-workspace` czytelnym komunikatem.
- Wersje wspierane: `/api/info.supportedVersions.signed` (JWT) zawiera listę wersji z datą wygaśnięcia. Dla 9.1.2 to `2027-06-30T23:59:59.999Z`,
  a `minimumClientVersions: {"desktop":"3.9.6","mobile":"4.39.0"}` [serwer]. Oficjalne klienty blokują serwery po wygaśnięciu.
  Nasz klient może co najwyżej ostrzegać. Nie blokować (decyzja właściciela).

---

## 5. E) CI i wydania

### 5.1 Koszty GitHub Actions dla prywatnego repo (stan 2026)

- Pula w dolarach zamiast minut z mnożnikami: Free **12 USD/mies.**, Pro **18 USD/mies.**
  [dok: https://docs.github.com/en/billing/concepts/product-billing/github-actions].
- Stawki za minutę (zaokrąglane w górę do pełnej minuty na job) [dok: https://docs.github.com/en/billing/reference/actions-runner-pricing]:
  Linux 2-core x64 **0,006**, Linux arm64 0,005, Windows 2-core **0,010**, Windows arm64 0,010, macOS (M1 3-core lub Intel 4-core) **0,062 USD**.
- Ekwiwalent na Free: ok. 2000 min Linux, ok. 1200 min Windows albo **ok. 193 min macOS** (wyliczenie własne).
- Bez metody płatności po wyczerpaniu puli joby są blokowane [dok: jw.]. Artefakty: 500 MB (Free) albo 1 GB (Pro), cache 10 GB na repo.
- Self-hosted: według dokumentacji „remains free”. Zapowiedziana na 1.03.2026 opłata **0,002 USD/min za self-hosted** została **odłożona** po krytyce
  [dok: https://www.theregister.com/2025/12/17/github_charge_dev_own_hardware/; https://www.techzine.eu/news/devops/137396/github-bends-to-criticism-and-delays-paid-self-hosting-of-runners/].
  Możliwy powrót opłaty, więc sprawdzać przed planowaniem budżetu.
- Etykiety (prywatne repo) [dok: https://docs.github.com/en/actions/reference/runners/github-hosted-runners]: `ubuntu-latest`/`ubuntu-24.04`/`ubuntu-26.04` (2 CPU, 8 GB),
  `ubuntu-24.04-arm`, `windows-latest`/`windows-2025`, `windows-11-arm`, `macos-latest` (= macOS 26 arm64, 3 CPU, 7 GB), `macos-15`, `macos-15-intel`, `macos-26-intel`.
- Repo `gudaja/flutchat`: `visibility: PRIVATE`, Actions włączone (`allowed_actions: all`) [serwer: gh].

### 5.2 Macierz budowania (propozycja)

| Job | Runner | Kiedy | Polecenia | Szac. czas [niepotwierdzone] |
|---|---|---|---|---|
| analyze + unit test | ubuntu-latest | każdy push/PR | `flutter pub get`, `dart format --set-exit-if-changed`, `flutter analyze`, `flutter test` | 3-5 min |
| linux | ubuntu-latest | PR | `apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev`, `flutter build linux --release` | 5-8 min |
| web | ubuntu-latest | PR | `flutter build web --release` (opcjonalnie `--wasm`) | 3-5 min |
| android | ubuntu-latest | PR | Java 17, `flutter build apk --release` (podpis z sekretu lub debug) | 8-12 min |
| windows | windows-latest | PR do master | `flutter build windows --release`, opcjonalnie `dart run msix:create` | 10-15 min (×0,010) |
| macos | macos-latest | ręcznie lub tag | `flutter build macos --release`, dmg (`hdiutil`/`create-dmg`) | 10-15 min (×0,062) |
| ios | macos-latest | ręcznie lub tag | `flutter build ios --release --no-codesign` (bez konta) albo `flutter build ipa` (z kontem) | 15-20 min (×0,062) |
| integracja z serwerem RC | **self-hosted pc-test** | ręcznie lub nocny | testy z `http://127.0.0.1:3000` | – |

- Cross-kompilacji nie ma: Windows buduje się tylko na Windows, a macOS i iOS tylko na macOS (Xcode) [dok: docs.flutter.dev, niebezpośrednio; niepotwierdzone wprost].
  Linux, Android i web można budować na pc-test (Flutter 3.47.4, Android SDK z NDK, clang, cmake, ninja i Chrome są zainstalowane [serwer: pc-test]).
- `webcrypto` pobiera przy budowaniu prebuilt BoringSSL (sieć). Na runnerach z glibc < 2.34 trzeba budować ze źródeł (`buildMode: checkout`) [dok: pub.dev].
  ubuntu-24.04 i 26.04 są OK.
- Cache: `subosito/flutter-action` z `cache: true` oraz cache pub i gradle [niepotwierdzone: aktualna wersja akcji].

### 5.3 Podpisywanie i pakowanie

- **Android:** keystore (`keytool`), base64 w sekrecie `ANDROID_KEYSTORE_B64` i hasła w sekretach, `key.properties` generowane w jobie.
  APK do sideloadu, AAB dla Play. Bez konta Play: dystrybucja APK (np. GitHub Releases).
- **iOS:** bez konta Apple nie ma ipa instalowalnej. `--no-codesign` daje `.app` (do archiwum). Z kontem: certyfikat dystrybucyjny i profil w sekretach,
  `flutter build ipa --export-options-plist`, upload przez `xcrun altool`/`notarytool` lub fastlane [niepotwierdzone: szczegóły].
- **macOS:** `.app` w `.dmg` (`hdiutil create`). Bez konta: niepodpisany, użytkownik musi otworzyć przez „Otwórz” lub usunąć kwarantannę. Z kontem: Developer ID i `notarytool`.
- **Windows:** `msix` (pakiet pub `msix`). Do testów certyfikat self-signed (trzeba go zainstalować w zaufanych), alternatywnie zip lub Inno Setup.
- **Linux:** oficjalnie udokumentowany jest tylko **snap** (`snapcraft`, rozszerzenie `gnome`). Do deb, AppImage, rpm i pacman dokumentacja odsyła do **fastforge**,
  a do flatpaka do **flatpak-flutter** (offline build pod Flathub) [dok: https://docs.flutter.dev/deployment/linux].
- **Web:** `flutter build web`, hosting wyłącznie HTTPS (E2EE, service worker, powiadomienia). CORS na serwerze RC (`API_Enable_CORS`, `API_CORS_Origin`)
  jest już włączony w compose.

### 5.4 Własny runner

Usunięte: opis prywatnego środowiska, bez znaczenia dla aplikacji.

### 5.5 Maszyna wirtualna z Windows

Usunięte: opis prywatnego środowiska, bez znaczenia dla aplikacji.

---

## 6. F) HTTPS dla testów web (secure context)

Funkcje wymagające secure context: `crypto.subtle` (E2EE), service worker, `getUserMedia` (mikrofon i kamera), `Notification` (zgoda), schowek async.

| Opcja | Jak | Status |
|---|---|---|
| **localhost** | `flutter run -d chrome` (strona `http://localhost:<port>`) | Sprawdzone: `isSecureContext=true`, `crypto.subtle`, `serviceWorker` i `mediaDevices` dostępne, a `fetch('http://<host-z-ROOT_URL>:3000/api/info')` → 200, bez blokady mixed content [serwer: headless Chrome 159]. Strona z adresu LAN (`http://192.0.2.10`) ma `isSecureContext=false` i nie ma `crypto.subtle` [serwer]. |
| tunel ssh | `ssh -N -L 3000:127.0.0.1:3000 pc-test` i serwer pod `http://localhost:3000` | Wzorzec z README. Przydaje się, gdy przeglądarka blokuje dostęp do adresów prywatnych (Local Network Access) [niepotwierdzone: w Chrome 159 dostęp z localhost do 100.x działał] |
| `tailscale serve` | `tailscale serve --bg --https=443 http://127.0.0.1:3000` daje `https://<host-z-ROOT_URL>/` | Wymaga **włączenia HTTPS Certificates w panelu tailnetu** (teraz `CertDomains: None`, `tailscale serve status`: „No serve config”) [serwer]. Nazwa hosta trafi do publicznych logów Certificate Transparency. Trzeba też zmienić `ROOT_URL` na https (restart kontenera, decyzja koordynatora). Konfiguracji nie zmieniałem |
| Flutter web po HTTPS | `flutter run -d web-server --web-tls-cert-path … --web-tls-cert-key-path …` z certyfikatem `mkcert` [niepotwierdzone: nazwy flag] | Potrzebne, gdy testujemy z telefonu lub innej maszyny |
| Telefon Android | Chrome na telefonie i `adb reverse tcp:<port> tcp:<port>`, strona jako `http://localhost:<port>` | localhost jest secure context także na telefonie [niepotwierdzone na urządzeniu] |

**Rekomendacja:** dla agentów i testów automatycznych wystarczy `localhost` (Chrome headless, skill `run-web`). `tailscale serve` z HTTPS zostawić
jako decyzję właściciela (zmiana konfiguracji tailnetu i ROOT_URL).

WebSocket DDP `ws://pc-test…:3000/websocket` działa (`connected`) [serwer: Node]. W headless Chrome z `--virtual-time-budget` test WS dał timeout,
co jest artefaktem trybu testu [niepotwierdzone], więc sprawdzić w normalnym przebiegu.

---

## 7. Agenci na drugim komputerze

Usunięte: opis prywatnego środowiska, bez znaczenia dla aplikacji.

## 8. Propozycja zadań i backlogu (od podstaw do zaawansowanych)

Kolejność zakłada, że inne dokumenty pokrywają rdzeń (logowanie, pokoje, wiadomości, DDP). Tu tylko obszary z tego badania.

**Infrastruktura (wcześnie):**
- [ ] INF-1 CI: workflow `ci.yml` (analyze, test, build linux i web) na ubuntu-latest; `android.yml` (apk debug) przy PR.
- [ ] INF-2 CI: `windows.yml` przy PR do master; `apple.yml` (macOS, iOS `--no-codesign`) tylko `workflow_dispatch` i tagi.
- [ ] INF-3 Skrypt `tool/check.sh --zakres` i harness testów integracyjnych (env z `.env` poza repo, prefiksy pokoi i użytkowników, sprzątanie).
- [ ] INF-6 Obsługa błędów serwera: `restricted-workspace`, `no-videoconf-provider-app`, `error-not-allowed` (E2E), komunikaty po polsku.
- [ ] INF-7 Wykrywanie możliwości serwera: `/api/info`, `licenses.info.activeModules`, ustawienia publiczne (`E2E_Enable`, `Push_enable`…).

**Powiadomienia:**
- [ ] PUSH-1 Powiadomienia lokalne z DDP `${uid}/notification` na wszystkich platformach (web: `Notification` API po zgodzie).
- [ ] PUSH-2 Desktop: praca w tle, tray i autostart, licznik nieprzeczytanych.
- [ ] PUSH-3 Android FCM: własny projekt Firebase, `push.token {type:'gcm', appName:<package>, id:<device id>}`, obsługa `data.ejson`, grupowanie po `notId`,
      akcja „Odpowiedz” (`category`), usuwanie tokenu przy wylogowaniu (`DELETE push.token`). Wymaga konta Google i ustawienia `Push_google_api_credentials` na serwerze.
- [ ] PUSH-4 iOS APNs: wymaga Apple Developer i certyfikatu na serwerze. `type:'apn'`, `appName` = bundle id.
- [ ] PUSH-5 Obsługa `message-id-only` (`push.get`) dla serwerów z licencją.
- [ ] PUSH-6 (eksperyment) UnifiedPush przez własną bramkę.

**E2EE:**
- [ ] E2E-1 Warstwa krypto (`webcrypto`) i testy na wektorach z załącznika A (wszystkie 6 platform; web w Chrome headless na localhost).
- [ ] E2E-2 Klucze użytkownika: fetch, utworzenie, hasło BIP-39, zapis (secure storage), wpisanie hasła, zmiana hasła (`force:true`).
- [ ] E2E-3 Odczyt: unwrap `E2EKey`, `oldRoomKeys`, deszyfrowanie v2 i v1 (oba kształty), `lastMessage` subskrypcji, wiadomości przypięte.
- [ ] E2E-4 Zapis: wysyłanie v2 z `e2eMentions`, edycja (`chat.update` z `content`), pomijanie komend `/`.
- [ ] E2E-5 Klucze pokoju: tworzenie (wyścig `setRoomKeyID`), sugestie accept/reject, dystrybucja okresowa (10 s), żądanie `e2ekeyRequest` i odpowiedź na nie.
- [ ] E2E-6 Pliki E2E (AES-CTR, `rooms.media` i `mediaConfirm`, pobieranie i odszyfrowanie, miniatury lokalnie).
- [ ] E2E-7 Włącz/wyłącz szyfrowanie pokoju, reset klucza pokoju, reset własnych kluczy (z ostrzeżeniem o wylogowaniu).
- [ ] E2E-8 Cytaty E2E, lokalne wyszukiwanie w E2E, odszyfrowanie treści w pushu (Android).
- Warunek wstępny testów integracyjnych E2E-5: `E2E_Enable=true` na serwerze testowym (decyzja koordynatora).

**Rozmowy (koniec backlogu):**
- [ ] CALL-1 Renderowanie wiadomości `videoconf` i „Dołącz” (`video-conference.join` → URL). Testowalne tylko z dostawcą (rejestracja i aplikacja Jitsi).
- [ ] CALL-2 Start rozmowy, gdy `video-conference.capabilities` = 200; dzwonienie (`${uid}/video-conference`).
- [ ] CALL-3 Rozmowy głosowe media-calls (WebRTC) tylko przy module `teams-voip` (serwer z licencją).

**Wydania:**
- [ ] REL-1 Android: keystore w sekretach, APK w Releases. REL-2 Linux: AppImage i deb (fastforge), potem flatpak. REL-3 Windows: msix (self-signed) lub zip.
- [ ] REL-4 macOS: dmg niepodpisany. REL-5 iOS i Mac podpisane (wymaga konta Apple). REL-6 Web: hosting HTTPS.

---

## 9. Rozbieżności z dokumentacją

- Dokumentacja E2EE (specyfikacja) podaje tylko AES-GCM 256 i PBKDF2 100 000 [dok: https://docs.rocket.chat/docs/end-to-end-encryption-specifications, z wyszukiwarki].
  Kod 9.1.2 nadal **czyta** v1 (AES-CBC, 1000 iteracji, sól = userId; klucze pokoju A128CBC) [kod]. Starsze materiały (np. slajdy BHAS26) opisują v1 jako bieżący.
- `https://docs.rocket.chat/apidocs/e2ee-api` nie zawiera listy endpointów (jest tylko opis). Lista pochodzi z OpenAPI (`openapi/*.yaml`) i kodu.
  OpenAPI nie zawiera `media-calls.answer`, `media-calls.stateSignals` ani `call-history.*` (są w kodzie).
- Dokumentacja push nie wspomina, że `Push_request_content_from_server` jest enterprise. W kodzie ma `enterprise: true` i `invalidValue: false`.
  Endpoint `settings/` zwraca zapisane `true`, mylące [kod, serwer].
- Zmienna `OVERWRITE_SETTING_Statistics_reporting` w compose nie wyłącza raportu, który decyduje o blokadzie air-gapped.
  Wyłącza go tylko `RC_DISABLE_STATISTICS_REPORTING`, a to z kolei powoduje blokadę (§4).
- Dokumentacja Jitsi opisuje instalację z Marketplace bez wzmianki o rejestracji. Kod wymaga tokenu chmury [kod].
- Limit pushy community: 10 000/mies. według FAQ i forum. Starsze wpisy forum podają 5000 [dok].

---

## 10. Ślady na serwerze testowym (do wiadomości)

Utworzone przez to badanie (prefiks `r-adv-`), dane seed nietknięte:
- użytkownicy: `r-adv-e2e-a`, `r-adv-e2e-b` (klucze E2E zresetowane), `r-adv-push`, `r-adv-call-a`, `r-adv-call-b` (hasło = `RC_TEST_PASSWORD`, e-mail `@example.com`);
- pokoje prywatne szyfrowane `r-adv-e2e-room-*` (2 szt., wiadomości E2E i jawne), `r-adv-e2e-file-*` (plik E2E 600 B);
  DM-y `r-adv-e2e-a ↔ r-adv-push`, `r-adv-call-a ↔ r-adv-call-b`;
- tokeny push usunięte. Wszystkie sesje wylogowane (`POST /api/v1/logout` zwraca 200 z **pustym ciałem**, bez JSON, więc parser klienta musi to znieść [serwer]).
- Skrypty badania (Node/WebCrypto, Python) leżą poza repo, w katalogu tymczasowym sesji. Referencyjna implementacja krypto jest w załączniku B.

---

## Załącznik A. Wektory testowe E2EE (deterministyczne, RC 9.1.2 web-compatible)

Wygenerowane WebCrypto (Node 25) z tymi samymi parametrami co `client/lib/e2ee`. Niezależnie zweryfikowane w Pythonie (`cryptography` 46):
wszystkie 6 wektorów się zgadza [serwer: lokalny test]. Hasła i klucze są fikcyjne, wyłącznie testowe.
Kodowania: `b64` = Base64 standardowy z paddingiem; `k`, `n` i inne pola JWK = base64url bez paddingu; `derivedKeyHex` = hex.
Hasło i sól zamieniane na bajty jako Latin-1 (tu: ASCII). `plaintextJson` szyfrowany jako UTF-8.

```json
{
 "privateKeyV2": {
  "userId": "TestUserId12345",
  "password": "correct horse battery staple",
  "plaintext": "{\"kty\":\"RSA\",\"n\":\"dummy\"}",
  "derivedKeyHex": "b2e5cf327e3c959b9ce22f4dc0ed1c3bdb12e9ccebd7d57d1feaf0b1459f108d",
  "stored": {
   "iv": "AQIDBAUGBwgJCgsM",
   "ciphertext": "hfm9zmuYHUqbgeM6dGp/7UH0ZgFulzL/jcJOLBI2taE20yp2hsQsqEs=",
   "salt": "v2:TestUserId12345:00000000-0000-4000-8000-000000000000",
   "iterations": 100000
  }
 },
 "privateKeyV1": {
  "userId": "TestUserId12345",
  "password": "correct horse battery staple",
  "plaintext": "{\"kty\":\"RSA\",\"n\":\"dummy\"}",
  "derivedKeyHex": "514b074ac4ecd103ce9d5a35ef2bd8483b5e4ab3ad464ddec5550bd8b32dc693",
  "stored": {
   "$binary": "EBESExQVFhcYGRobHB0eH/jcg+eGRVXH+35trrtJxX3GASn/hcdHiNXUJIGK43fY"
  }
 },
 "messageV2": {
  "roomKeyJwk": {
   "alg": "A256GCM",
   "ext": true,
   "k": "ICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8",
   "key_ops": [
    "encrypt",
    "decrypt"
   ],
   "kty": "oct"
  },
  "roomKeyJwkString": "{\"alg\":\"A256GCM\",\"ext\":true,\"k\":\"ICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8\",\"key_ops\":[\"encrypt\",\"decrypt\"],\"kty\":\"oct\"}",
  "kid": "11111111-2222-4333-8444-555555555555",
  "plaintextJson": "{\"msg\":\"Zażółć gęślą jaźń 🔐\"}",
  "content": {
   "algorithm": "rc.v2.aes-sha2",
   "kid": "11111111-2222-4333-8444-555555555555",
   "iv": "MDEyMzQ1Njc4OTo7",
   "ciphertext": "ITkdCHfi6wQ0yKfhNG7cn891Fit3egGtTpOHlmwAFiwemVAm+8Ft7kNNXzeGQgs3I+ZBfpFmRe0l"
  }
 },
 "messageV1": {
  "roomKeyJwk": {
   "alg": "A128CBC",
   "ext": true,
   "k": "QEFCQ0RFRkdISUpLTE1OTw",
   "key_ops": [
    "encrypt",
    "decrypt"
   ],
   "kty": "oct"
  },
  "kid": "abcdefghijkl",
  "plaintextJson": "{\"_id\":\"msgid0001\",\"text\":\"Stara wiadomość v1\",\"userId\":\"TestUserId12345\",\"ts\":{\"$date\":1700000000000}}",
  "legacyMsgField": "abcdefghijklUFFSU1RVVldYWVpbXF1eX55OcNeBfbvZfVzhnQFs+TXJ9MQ82VMFSHeZdPqprqO4IHd/iBgUBGibNOcfMqUEPnTjAxvOYDWlQHQAqvAs+3iKzjZMZtIvCLaheq+m6zDv40i++fuaaTHfuMTAo+ob267/D0P5MRx2u9F3CSTbl1A=",
  "asContent": {
   "algorithm": "rc.v1.aes-sha2",
   "ciphertext": "abcdefghijklUFFSU1RVVldYWVpbXF1eX55OcNeBfbvZfVzhnQFs+TXJ9MQ82VMFSHeZdPqprqO4IHd/iBgUBGibNOcfMqUEPnTjAxvOYDWlQHQAqvAs+3iKzjZMZtIvCLaheq+m6zDv40i++fuaaTHfuMTAo+ob267/D0P5MRx2u9F3CSTbl1A="
  }
 },
 "fileCtr": {
  "keyJwk": {
   "alg": "A256CTR",
   "ext": true,
   "k": "YGFiY2RlZmdoaWprbG1ub3BxcnN0dXZ3eHl6e3x9fn8",
   "key_ops": [
    "encrypt",
    "decrypt"
   ],
   "kty": "oct"
  },
  "ivBase64": "cHFyc3R1dnd4eXp7fH1+fw==",
  "plaintextUtf8": "plik testowy E2E 0123456789plik testowy E2E 0123456789plik testowy E2E 0123456789",
  "ciphertextBase64": "4DPaES3DTYg6mO8/jFEQ29Phm/KiUg35Kg9R+dUtGkZCfLpHslncH+wjW607wBZW+EH/biq3iMY0ROyJNxOcOHtPv+rEeLNBGjm4loQ2PwLa",
  "sha256Hex": "ee88700b8bc0c6eca93294805f3711e08827e10828b0ad5e64e7164d36477f7f"
 },
 "rsaWrap": {
  "publicJwk": {
   "key_ops": [
    "encrypt"
   ],
   "ext": true,
   "alg": "RSA-OAEP-256",
   "kty": "RSA",
   "n": "12bKnsTTfSDfD9kRyTZu3TBf4VSxj0G_8nslNoNZ3bHxOBAmpomAnDuuXR38QUKqLWBR-kERb6XznzvfhRfY61JsxDXRQQbjFr9LQ1nqBTiqZjHk5Wmt4-nPGAVNG8rAFUO7PeZ9ite5l7u68_RvSzzBWF9IY5Pu5k9etSTTkaHZYhMRpazGIBBer1RAgHUBc6nBeVOVvdAiYKC8qdT6WSM5f484BzsKwZq09k83RYF03WE8xnkiJoDgou_MeOdYRX7kb3ZnfCgoHqXGT1nWpY6f-cRhndAzT33T7K3nXiqDmsfPRNd05MKXflJWyGAjS21Ea9aozAqwFPYYNhbWRw",
   "e": "AQAB"
  },
  "privateJwk": {
   "key_ops": [
    "decrypt"
   ],
   "ext": true,
   "alg": "RSA-OAEP-256",
   "kty": "RSA",
   "n": "12bKnsTTfSDfD9kRyTZu3TBf4VSxj0G_8nslNoNZ3bHxOBAmpomAnDuuXR38QUKqLWBR-kERb6XznzvfhRfY61JsxDXRQQbjFr9LQ1nqBTiqZjHk5Wmt4-nPGAVNG8rAFUO7PeZ9ite5l7u68_RvSzzBWF9IY5Pu5k9etSTTkaHZYhMRpazGIBBer1RAgHUBc6nBeVOVvdAiYKC8qdT6WSM5f484BzsKwZq09k83RYF03WE8xnkiJoDgou_MeOdYRX7kb3ZnfCgoHqXGT1nWpY6f-cRhndAzT33T7K3nXiqDmsfPRNd05MKXflJWyGAjS21Ea9aozAqwFPYYNhbWRw",
   "e": "AQAB",
   "d": "O36XSXoY5g9NvS1aFcb0oSBq4yyG7IgfEcUEtsVZ7XtoInGHk2kYPk7Xrr2I_qeApI7dpa8SN1HRc_JQHw1Cq2C1TQ6GUR0rXQ2SJrSviCiqHBb834ascm6SdlKEhUAfhOAT2BmRJGfIScoe7aHemZva1WNf9a0XB8L1aDgXPbpB8sWNIxIqOgTu0vMxv8mENM4DgHpt8wHc-ji0U68u73cu1UrWGMRMKI_meiiY4DPUCWEU7KtHQU4LzwVJGoQqpBNLMtcqNVy8heq-XQqWVMoasg95JP03RPhnZsx0q1geoNetcu__awoXmxlw5hFT88BR2uaSFGnrqD8-ZkL1wQ",
   "p": "-yOAt6NUfMG-5gCPtrdTU-q0FpzMeHhb-S9ep3_yBqnVHsbB5Ovqh-E_aAEr1GXaIruFNrXYFIiQkApUFukrECYlpC0tuzC9fT6B3PY64cc_CylLdl4DJnFG59E_IZkIj3YfhTKpiNhe36RpZda9DJ6nl95RGf9P7Svpr2ftxcE",
   "q": "25IyNlx_tivDgvAI9OpI6o_zMfqPcC61TvVtAu9_yk1CvmZw4kidRURFu5fjhoBaBZGs3k6R_hZbjjwzMdAfUbqVnUIH_7FAFguIXl2yW7bXEtB77asJy6z3zmXlFPTjPxBApi-3eUu7yANq3G4b3XI9XDwOFuvXzUut8yH97gc",
   "dp": "nPeJwj3B1uA58wQyzx8yY-b0fJWwbzO7OLpUzRh5K5UG8d-E3RJfWmJ9AQKKZIzslHzkPFfYIK1ivcTW3iMKmWNeb4kVZkSGizuAa50zHF8ulklPM0J7cZGnocj1ToiaAyDvfo81y6SBWAMpJU_chYC8e32m7zrWuASUYN_yi4E",
   "dq": "D8bYbsmEr61DVhQzQI3ZAWmoes3bIp9ojaza0VwuHXYhtpabw9ad3k1CiXEnexGb5kyKVErm-I_YskanEww2Q-QZPfxxoLC2vx7DBKzM1QQ1PffW_8PLZ2QdRipSJIhYD772Njq1fzSu4HdGZWJQBEBiIk96X7FAh1LJw--MVF8",
   "qi": "I4ZTQS9EqtzQZOc0lIxi915ik4F044dzsdpGk0vD7sm3A8OXyzQ34T6-RRY8JVT2zS4Qsx3qnD5hUhu4sKqnI8lc2zCLMjMI2PjPdRiAZrz5tgwTxPshzY14EE5M9IJWvtoORsbBl648aLVasnKGcGDvNJkcoT5t_yXBYCE9x2g"
  },
  "wrappedRoomKey": "11111111-2222-4333-8444-555555555555bxSCnp32LbQGoot6Cqnau44JBXfjMiVAOrRZSBlsRgJ1Tkdjh83mfuXf6LTIHT28RdHLQ8ufFxjpohLrY6KZrp36a6avpYqjhWnAed96fyzoODi2vn4cxRTjfQWkBh9DvsOD/j63yJOrVr01TqC1UKvX9Ps/xVu/Q/asvog5XwFI/md2d94O2Zkc6o8aAMribaaBap3ETCDZpX63+USLmY2G19z29fV9QtwLN77bw5l/GYQct8HYQOZhy40jMWFEWoWiFqovWdyW4LwfCmUPEpucnZMqmqhiD+Jr91rLJe4CDT5HmCAKlrJLEQe3FObU5g0BNG2gVNNKN+wFtjs1rA==",
  "expectedKid": "11111111-2222-4333-8444-555555555555",
  "expectedPlaintext": "{\"alg\":\"A256GCM\",\"ext\":true,\"k\":\"ICEiIyQlJicoKSorLC0uLzAxMjM0NTY3ODk6Ozw9Pj8\",\"key_ops\":[\"encrypt\",\"decrypt\"],\"kty\":\"oct\"}"
 }
}
```

Jak używać:
- `privateKeyV2`: `PBKDF2-SHA256(password, salt, iterations, 32)` == `derivedKeyHex`, a `AES-GCM-decrypt(derived, iv, ciphertext)` == `plaintext`.
  Szyfrowanie z tym IV musi dać identyczny `ciphertext`.
- `privateKeyV1`: `$binary` → iv = pierwsze 16 B, reszta to AES-256-CBC (PKCS7); PBKDF2 z solą `userId` i 1000 iteracjami.
- `messageV2`: import `roomKeyJwk` (AES-GCM), `decrypt(iv, ciphertext)` == `plaintextJson`. `encrypt` z tym IV daje identyczny `content.ciphertext`.
- `messageV1`: `legacyMsgField[0:12]` == `kid`, reszta base64 → iv 16 B i ct. AES-128-CBC, wynik `plaintextJson`.
  Klient mapuje `text` na `msg`.
- `fileCtr`: AES-CTR(key, counter=iv, length=64), `encrypt(plaintextUtf8)` == `ciphertextBase64`. `sha256(plaintext)` == `sha256Hex`.
- `rsaWrap`: `kid` = `wrappedRoomKey[0:-344]`, a ostatnie 344 znaki → base64 → 256 B. `RSA-OAEP-SHA256-decrypt(privateJwk)` == `expectedPlaintext`
  (string JWK klucza pokoju z `messageV2`).

## Załącznik B. Referencyjna implementacja (WebCrypto, wierna klientowi web 9.1.2)

Przydaje się jako druga strona testów interoperacyjności (Node ≥ 22: `node plik.mjs`). `latin1` odwzorowuje `Binary.decode` z klienta web.

```js
// Wierna kopia algorytmów klienta web 9.1.2 (client/lib/e2ee) na WebCrypto Node.
const S = crypto.subtle;
export const b64 = (u8) => Buffer.from(u8).toString('base64');
export const unb64 = (s) => new Uint8Array(Buffer.from(s, 'base64'));
export const latin1 = (s) => { const u = new Uint8Array(s.length); for (let i=0;i<s.length;i++){ const c=s.charCodeAt(i); if(c>0xff) throw new RangeError('illegal char code: '+c); u[i]=c;} return u; };
export const unlatin1 = (u8) => String.fromCharCode(...u8);
export async function rsaGenerate() {
  const kp = await S.generateKey({name:'RSA-OAEP',modulusLength:2048,publicExponent:new Uint8Array([1,0,1]),hash:{name:'SHA-256'}},true,['encrypt','decrypt']);
  return {kp, pub: JSON.stringify(await S.exportKey('jwk',kp.publicKey)), priv: JSON.stringify(await S.exportKey('jwk',kp.privateKey))};
}
const rsaAlg = {name:'RSA-OAEP',hash:{name:'SHA-256'},modulusLength:2048,publicExponent:new Uint8Array([1,0,1])};
export const rsaImportPub = (jwkStr) => S.importKey('jwk', JSON.parse(jwkStr), rsaAlg, true, ['encrypt']);
export const rsaImportPriv = (jwkStr) => S.importKey('jwk', JSON.parse(jwkStr), rsaAlg, true, ['decrypt']);
// Keychain.encryptKey (v2)
export async function encryptPrivateKey(privJwkStr, password, userId, {salt, iv, iterations=100000}={}) {
  salt = salt ?? `v2:${userId}:${crypto.randomUUID()}`;
  const base = await S.importKey('raw', latin1(password), {name:'PBKDF2'}, false, ['deriveBits']);
  const bits = await S.deriveBits({name:'PBKDF2',hash:'SHA-256',salt:latin1(salt),iterations}, base, 256);
  const key = await S.importKey('raw', bits, {name:'AES-GCM',length:256}, false, ['encrypt','decrypt']);
  iv = iv ?? crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(await S.encrypt({name:'AES-GCM',iv}, key, latin1(privJwkStr)));
  return {stored: {iv:b64(iv), ciphertext:b64(ct), salt, iterations}, derivedKeyHex: Buffer.from(bits).toString('hex')};
}
export async function decryptPrivateKey(storedStr, password, userId) {
  const j = JSON.parse(storedStr);
  let iv, ct, salt, iterations;
  if (j.$binary) { const bin = unb64(j.$binary); iv = bin.slice(0,16); ct = bin.slice(16); salt = userId; iterations = 1000; }
  else { iv = unb64(j.iv); ct = unb64(j.ciphertext); salt = j.salt; iterations = j.iterations; }
  const alg = iv.length === 16 ? 'AES-CBC' : 'AES-GCM';
  const base = await S.importKey('raw', latin1(password), {name:'PBKDF2'}, false, ['deriveBits']);
  const bits = await S.deriveBits({name:'PBKDF2',hash:'SHA-256',salt:latin1(salt),iterations}, base, 256);
  const key = await S.importKey('raw', bits, {name:alg,length:256}, false, ['decrypt']);
  return unlatin1(new Uint8Array(await S.decrypt({name:alg,iv}, key, ct)));
}
// klucz pokoju
export async function newRoomKey() {
  const k = await S.generateKey({name:'AES-GCM',length:256}, true, ['encrypt','decrypt']);
  return {key:k, jwkStr: JSON.stringify(await S.exportKey('jwk',k)), keyID: crypto.randomUUID()};
}
export async function wrapRoomKey(jwkStr, keyID, pubJwkStr) {
  const pub = await rsaImportPub(pubJwkStr);
  const enc = new Uint8Array(await S.encrypt({name:'RSA-OAEP'}, pub, latin1(jwkStr)));
  if (enc.length!==256) throw new Error('len');
  return keyID + b64(enc);
}
export async function unwrapRoomKey(wrapped, privKey) {
  const ENC=344; const kid = wrapped.slice(0, -ENC); const data = unb64(wrapped.slice(-ENC));
  const jwkStr = unlatin1(new Uint8Array(await S.decrypt({name:'RSA-OAEP'}, privKey, data)));
  const jwk = JSON.parse(jwkStr);
  const alg = jwk.alg === 'A256GCM' ? {name:'AES-GCM',length:256} : {name:'AES-CBC',length:128};
  return {kid, jwkStr, key: await S.importKey('jwk', jwk, alg, true, ['encrypt','decrypt'])};
}
export async function encryptContent(roomKey, keyID, obj, iv) {
  iv = iv ?? crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(await S.encrypt({name:'AES-GCM',iv}, roomKey, new TextEncoder().encode(JSON.stringify(obj))));
  return {algorithm:'rc.v2.aes-sha2', kid:keyID, iv:b64(iv), ciphertext:b64(ct)};
}
export async function decryptContent(roomKey, content) {
  let iv, ct;
  if (typeof content === 'string' || content.algorithm === 'rc.v1.aes-sha2') {
    const s = typeof content === 'string' ? content : content.ciphertext;
    const bin = unb64(s.slice(12)); iv = bin.slice(0,16); ct = bin.slice(16);
  } else { iv = unb64(content.iv); ct = unb64(content.ciphertext); }
  return JSON.parse(new TextDecoder().decode(await S.decrypt({name: roomKey.algorithm.name, iv}, roomKey, ct)));
}
```

Kroki testu na żywo (sprawdzone w tym badaniu, użytkownicy A i B z prefiksem):
1. A i B: `rsaGenerate`, `encryptPrivateKey(priv, haslo, userId)`, `POST e2e.setUserPublicAndPrivateKeys {public_key, private_key: JSON.stringify(stored)}`.
2. A: `POST groups.create {name, members:[B], extraData:{encrypted:true}}`.
3. A: `newRoomKey()`, `POST e2e.setRoomKeyID {rid, keyID}`, `POST e2e.updateGroupKey {rid, uid:A, key: wrapRoomKey(jwk, keyID, pubA)}`.
4. A: `GET e2e.getUsersOfRoomWithoutKey?rid=` → B. Przy `E2E_Enable=true`: `POST e2e.provideUsersSuggestedGroupKeys`.
   Przy `false`: `POST e2e.updateGroupKey {rid, uid:B, key: wrapRoomKey(jwk, keyID, pubB)}`.
5. B: `GET subscriptions.getOne?roomId=` → `E2ESuggestedKey`, `POST e2e.acceptSuggestedGroupKey {rid}`, `E2EKey`, `unwrapRoomKey`.
6. A: `POST chat.sendMessage {message:{_id, rid, msg:"", t:"e2e", e2e:"pending", content: encryptContent(...)}}`.
7. B: `GET groups.history?roomId=` → `decryptContent(key, m.content)` → `{"msg": …}`.

---

## Weryfikacja (niezależna, 2026-12-22)

Metoda: własny kod w Pythonie (`cryptography` 46, bez skryptów autora), własni użytkownicy `r-verify-e2e-a`/`-b`, `r-verify-u1`/`-u2` i pokój `r-verify-e2e-*` na serwerze 9.1.2, odczyt kodu `server/` i `mobile/`, pub.dev API, docs.github.com, docs.rocket.chat, ssh na pc-test (tylko odczyt). Tokeny unieważnione. Adres tailnetu zastąpiono w tekście `<host-z-ROOT_URL>`.

**Potwierdzone (✔) / poprawione (✎):**
1. ✔ **Wszystkie 6 wektorów z załącznika A** przeliczone własną implementacją: PBKDF2 v2 (100k, sól `v2:<uid>:<uuid>`) i v1 (1000, sól = userId), AES-GCM i AES-CBC klucza prywatnego, `messageV2` w obie strony (identyczny szyfrogram), `messageV1` (kid 12 znaków + CBC), `fileCtr` własnym CTR z licznikiem 64-bitowym oraz sha256, `rsaWrap` (RSA-OAEP-SHA256, prefiks = wszystko przed ostatnimi 344 znakami) [lokalny test].
2. ✔ Pułapka CTR: przy liczniku `00..00 ff..ff` wynik `length=64` różni się od 128-bitowego CTR od 2. bloku [lokalny test].
3. ✔ **Pełny cykl E2EE na żywo niezależnym kodem**: generacja RSA i JWK w Pythonie, `setUserPublicAndPrivateKeys` (powtórka bez `force` → 400 `error-keys-already-set`), `fetchMyKeys` zwraca stringi JSON, które da się odszyfrować; `groups.create extraData.encrypted` → `encrypted:true`; `setRoomKeyID` (drugi raz → 400 `error-room-e2e-key-already-exists`); `updateGroupKey` dla siebie i dla drugiego; `getUsersOfRoomWithoutKey` zwraca `e2e.public_key`; `acceptSuggestedGroupKey`; B rozpakował klucz (kid zgodny, 380 znaków), A wysłał `content` v2, B odszyfrował `{"msg":"Tajne zażółć 🔐"}` z `groups.history`. Wiadomość nie ma `md`, `msg:""`, `e2e:"pending"` [serwer].
4. ✔ Przy `E2E_Enable=false`: `fetchUsersWaitingForGroupKey` → `{usersWaitingForE2EKeys:{}}`, `provideUsersSuggestedGroupKeys` → sukces bez `E2ESuggestedKey` u odbiorcy; jawna wiadomość w pokoju szyfrowanym → 200 [serwer, kod `api/v1/e2e.ts:363,414`, `sendMessage.ts:93-103`].
5. ✔ Subskrypcja nie ma pola `encrypted` [serwer].
6. ✔ `resetRoomKey`: nowy `e2eKeyId`, `oldRoomKeys=[{e2eKeyId:<stary>, E2EKey (380 zn.)}]`, drugi członek w `usersWaitingForE2EKeys` i bez `E2EKey` [serwer].
7. ✔ `users.resetE2EKey` → następne żądanie 401, a `fetchMyKeys` po ponownym logowaniu zwraca `{success:true}` [serwer]; ✎ dopisano wymóg 2FA z hasłem dla kont starszych niż 30 min [kod].
8. ✔ Hasło: web koduje Latin-1 i rzuca `RangeError` > 0xFF (`binary.ts`); mobile używa UTF-8 (`encryption.ts:270`) [kod].
9. ✔ Passphrase: 12 słów, rejection sampling na uint32, lista 2048 słów od `abandon` do `zoo` (BIP-39 English) [kod `helper.ts`, `wordList.ts`].
10. ✔ Wybór CBC/GCM po długości IV (16/12) przy kluczu prywatnym; algorytm wiadomości z `alg` JWK (`A256GCM`/`A128CBC`); nowy klucz pokoju A256GCM + `crypto.randomUUID()` [kod `keychain.ts`, `crypto/aes.ts`, `rocketchat.e2e.room.ts:434`].
11. ✔ Mobile: v2 dla serwera ≥ 7.13.0, a kid v1 = `sha256(jwk).slice(0,12)` (≥ 7.0) lub `base64(jwk).slice(0,12)` [kod `mobile/app/lib/encryption/room.ts`].
12. ✔ Treść jawna = `EJSON.stringify({msg, attachments})` jako UTF-8; plik: AES-CTR 256, IV 16 B, `length:64`, nazwa = sha256hex(nazwa) [kod `rocketchat.e2e.room.ts:608-679`, `helper.ts`].
13. ✎ `webcrypto` 0.6.4: własne `sdk ^3.10.0`, Dart ≥ 3.13.3 wynika z `boring ^0.6.0`; opublikowany 2026-12-10; 6 platform, secure context na web, prebuilt BoringSSL, glibc ≥ 2.34, `AesCtrSecretKey.encryptBytes(data, counter, length)` [dok: pub.dev].
14. ✔ `cryptography` 2.9.0 nie ma RSA-OAEP (RSA tylko `RsaPss`, `RsaSsaPkcs1v15`) [dok: pub.dev].
15. ✔ `push.token`: `gcm`/`apn` → 200, `fcm`/`voip` → 400; ✎ ten sam `id` nadpisuje token; `DELETE push.token` istniejącego → 200, nieistniejącego → 404 `Resource not found` [serwer].
16. ✔ `push.info` → `{pushGatewayEnabled:true, defaultPushGateway:true}`; `Register_Server=false`, `Cloud_Service_Agree_PrivacyTerms=false` [serwer].
17. ✔ Warunek bramki i natywne FCM v1/APNs (cert+key PEM, bez .p8), `NOTIFICATIONS_SCHEDULE_DELAY_ONLINE=120` (nadpisywalne env) [kod]; ✎ limit 10k tylko dla bramki, APNs wczytywane przy `Push_enable` [dok, kod].
18. ✔ `push.get`: `data.notification.userId` to nadawca, a `payload` ma `host`, `messageId`, `notificationType`, `rid`, `sender`, `senderName`, `type`, `name`; FCM `data.ejson`, `msgcnt`, `soundname`, `notId`, `style`, `image` [serwer, kod `fcm.ts:113-134`].
19. ✔ `Push_request_content_from_server` jest EE (`push-privacy`), a odczyt daje `true` [kod, serwer].
20. ✔ `video-conference.capabilities` → 400 `no-videoconf-provider-app`, `providers` → `{data:[]}`, `VideoConf_Mobile_Ringing=false`; `media-calls.state` → `{calls:[]}`, `call-history.list` → `{items:[]...}` [serwer]; instalacja z Marketplace wymaga tokenu chmury `marketplace:download` [kod `ee/server/api/apps/rest.ts:300-305`]; `VoIP_TeamCollab_*` z `modules:['teams-voip']` [kod].
21. ✔ `licenses.info`, `cloud.registrationStatus` (niezarejestrowany), `Cloud_Workspace_AirGapped_Restrictions_Remaining_Days=10` [serwer]; ✎ blokada natychmiastowa bez żadnego `statsToken`, lista blokowanych endpointów uzupełniona o `chat.postMessage` [kod].
22. ✔ `OVERWRITE_SETTING_Statistics_reporting` w compose nie wpływa na wysyłkę (ta zależy tylko od env `RC_DISABLE_STATISTICS_REPORTING`) [kod `usageReport.ts:16`, `sendUsageReport.ts:44`].
23. ✎ `GET /api/apps/installed` → 200, nie 404 [serwer].
24. ✔ CI: Free 12 USD/mies., Pro 18; Linux 2-core 0,006, Windows 0,010, macOS 0,062 USD/min, zaokrąglanie do pełnej minuty na job; artefakty 500 MB/1 GB, cache 10 GB; bez metody płatności blokada; self-hosted „remains free”; opłata 0,002 USD/min odłożona [dok: docs.github.com billing + theregister/techzine].
25. ✔ Repo `gudaja/flutchat`: `PRIVATE`, Actions `enabled`, `allowed_actions: all` [gh].
27. ✔ `POST logout` → 200 z pustym ciałem i `Content-Type: application/json` [serwer].
28. ✔ Brak haseł i tokenów w `docs/` i `test/fixtures/` [lokalny grep]. Wektory E2EE zawierają tylko fikcyjne klucze testowe.

**Nie sprawdzone:** zachowanie przy `E2E_Enable=true` (kolejka, `provideUsersSuggestedGroupKeys`, odrzucanie jawnych wiadomości; tylko kod); interoperacyjność z prawdziwym klientem web/mobile (sprawdzona zgodność z algorytmami odczytanymi z kodu, bez uruchomienia ich klientów); pliki E2E na żywo (tylko kod i wektor `fileCtr`); `e2ekeyRequest` przez DDP; budowanie `webcrypto` na 6 platformach; realne wysłanie FCM/APNs (brak kluczy); działanie media-calls bez licencji; stan systemu w VM win10 (`10.0.2.2:3000`, OpenSSH, VS); test headless Chrome na localhost (secure context, mixed content); kwoty kont Apple/Google; szacowane czasy jobów CI; flagi `flutter run --web-tls-*`; zgodność fastforge i flatpak-flutter z Flutter 3.47.4; stawki dla Linux 1-core (0,002) nie są w tabeli autora, ale są w docs.
