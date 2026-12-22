# 01. REST API i logowanie: Rocket.Chat 9.1.2 z perspektywy klienta Flutter

Badanie z 2026-12-22 na serwerze testowym RC **9.1.2** (docker, bez licencji Enterprise, SMTP nieskonfigurowany, rate limiter wyłączony, CORS włączony).

Oznaczenia źródeł:
- **[serwer]**: sprawdzone na żywo (skrypty w `rest/`, poza repo).
- **[kod: ścieżka]**: przeczytane w źródłach. `S:` oznacza `server/apps/meteor/`, `M:` to `mobile/` (Rocket.Chat.ReactNative), `RT:` to `server/packages/rest-typings/src/`.
- **[dok: url]**: dokumentacja online.
- **[niepotwierdzone]**: nie dało się sprawdzić. Powód podaję przy twierdzeniu.

Ważne: w 9.x katalog API przeniesiono z `app/api/server` do **`S:server/api/`** (`ApiClass.ts`, `v1/*.ts`). Starsze opisy w sieci podają stare ścieżki.

Fixture (prawdziwe odpowiedzi, przycięte i zredagowane: tokeny `<redacted>`, host `rc.example.test`) leżą w `test/fixtures/rest/`. Lista jest w §15.

---

## 0. Najważniejsze pułapki (TL;DR dla implementującego)

1. **`users.logout` wylogowuje WSZYSTKIE sesje użytkownika** (usuwa wszystkie loginTokens). Pojedynczą sesję kończy `POST /api/v1/logout`. [kod: S:server/api/v1/users.ts:1967, serwer]
2. **`POST /api/v1/logout` zwraca 200 z pustym body** mimo `content-type: application/json`. Parser JSON nie może się na tym wywalić. [serwer]
3. **Wysyłka z istniejącym `_id`** zwraca `400 {"success":false,"error":"Cannot read properties of undefined (reading 'u')"}`. Nie ma kodu „duplicate”, a oryginał zostaje nietknięty. Po timeoucie lub takim błędzie zrób `chat.getMessage?msgId=` i dopiero wtedy decyduj. [serwer, kod: S:server/lib/messages/sendMessage.ts:257]
4. **Paginacja po `ts` gubi wiadomości o identycznym `ts` na granicy strony** (zarówno `channels.history?latest=`, jak i `rooms.history?previous=`). Na seedzie 130 wiadomości obie metody zgubiły 1. Obejście: `inclusive=true` lub `previous=<kursor+1>` i deduplikacja po `_id`. Daje 130/130. [serwer] *Weryfikacja: strata zależy od `count` (przy 7 i 13 jest 129/130, przy 5/10/20/50 jest 130/130), a obejście +1 dało 130/130 dla każdego `count`. To samo dotyczy kursorów `chat.syncMessages` po `_updatedAt`/`_deletedAt`, gdzie strata jest większa (§5.1) [serwer].*
5. **9.0 zmieniło kształty błędów**: 401 nie ma już `status`/`message`, odmowy dają 403 `errorType:"error-forbidden"`, walidacja daje `errorType:"error-invalid-params"`. Parametry `query`/`fields` są usunięte (400). [kod: S:CHANGELOG.md 9.0.0 #43138 #43214 #41948, serwer]
6. **`chat.sendMessage` w 9.x odrzuca nieznane pola** (np. `ts`) błędem 400. Pole `_id` jest dozwolone. [serwer]
7. **CORS nie przepuszcza nagłówków `x-2fa-code`/`x-2fa-method`** (lista Allow-Headers jest zaszyta w kodzie). W przeglądarce cross-origin 2FA działa tylko w body loginu (`code`). Endpointy z `twoFactorRequired` są niewykonalne z web, chyba że działa „remember” (§3.6). [kod: S:server/api/v1/middlewares/cors.ts, serwer]
8. **Pliki i avatary: nagłówki X-Auth-Token nie działają wszędzie.** `/file-upload/...` przyjmuje nagłówki, cookie i query. **`/avatar/...` przy `Accounts_AvatarBlockUnauthenticatedAccess=true` ignoruje nagłówki** i po cichu zwraca 200 z SVG-inicjałami. Działa tylko cookie `rc_uid`/`rc_token` albo query `?rc_uid=&rc_token=`. [serwer]
9. **OAuth w 9.x to wyłącznie flow serwerowy (Passport+PKCE) z deep linkiem `rocketchat://auth?...`**. Schemat jest zaszyty w webowym kliencie serwera. Natywny klient musi otworzyć WebView i przechwycić nawigację na `rocketchat://`. Na Flutter web OAuth praktycznie nie zadziała cross-origin. LDAP, SAML i Custom OAuth są w 9.x **Premium**. [kod, §3.8]
10. **Limit domyślny rate limitera: 10 wywołań / 60 s na (IP, route)**, jeśli admin go włączy (domyślnie ON w świeżej instalacji). Nagłówki `X-RateLimit-*` nie są eksponowane przez CORS. [kod: S:server/settings/rate.ts:58-70, S:server/api/ApiClass.ts:438]
11. **ID są nieprzezroczystymi stringami**: pokoje i subskrypcje mają 24-hex ObjectId, użytkownicy i wiadomości 17 znaków Random. **DM nie ma już `rid = uidA+uidB`.** [serwer]
12. Formaty dat: REST zwraca ISO-8601 string (`"2026-12-22T20:47:38.259Z"`) z wyjątkami. `chat.postMessage.ts` to liczba ms, `chat.delete.ts` to **string** z ms (`"1797972458881"`), kursory to stringi ms. DDP/`method.call` zwracają EJSON `{"$date": 1797972612620}`. [serwer]

---

## 1. Wykrywanie serwera

### 1.1 Normalizacja adresu
Algorytm M (`M:app/views/NewServerView/utils/completeUrl.ts`) [kod]:
- usuń białe znaki; jeśli URL ma `user:pass@`, zostaw `origin` (basic auth jest przechowywany osobno i wysyłany nagłówkiem `Authorization: Basic` tylko do tego origin) [kod: M:app/lib/methods/serverBasicAuth.ts];
- samo słowo bez kropki (≥3 znaki, nie `localhost`, nie `http...`) daje `https://<słowo>.rocket.chat`;
- `host[:port]` bez schematu daje `https://`, wyjątek `localhost` daje `http://`;
- usuń końcowe `/` i zamień `\` na `/`. **Ścieżka zostaje** (serwer w podkatalogu: `https://firma.pl/chat`).

Zalecenie dla Fluttera: przechowuj `baseUrl` bez końcowego `/`, łącz `baseUrl + '/api/v1/...'`. **Nie** używaj `Uri.resolve('/api/...')`, bo zgubi podkatalog. Linki z serwera (`/file-upload/...`, `/avatar/...`) są ścieżkami absolutnymi względem **ROOT_URL** i M łączy je jako `server + '/' + path.replace(/^\/+/, '')` [kod: M:app/lib/methods/helpers/formatAttachmentUrl.ts]. Serwer wspiera `ROOT_URL_PATH_PREFIX` [kod: S:server/lib/utils/getURL.ts]. Podkatalogu nie testowano na żywo [niepotwierdzone].

### 1.2 `GET /api/info` (bez `/v1`!), bez auth
`/api/v1/info` zwraca 404 [serwer]. Odpowiedź (fixture `info.json`) [serwer]:
```json
{"workspaceUrl":"rc.example.test:3000","hashedWorkspaceUrl":"567b…","version":"9.1",
 "minimumClientVersions":{"desktop":"3.9.6","mobile":"4.39.0"},
 "supportedVersions":{"signed":"<JWT RS256>"},"cloudWorkspaceId":"","success":true}
```
- `version` jest **obcięte do `major.minor`** (`"9.1"`). Pełne `"9.1.2"` oraz `info.{build,commit,marketplaceApiVersion}` dostaje tylko użytkownik z uprawnieniem `view-statistics` (admin) [kod: S:server/api/lib/getServerInfo.ts, serwer]. Klient porównuje wersje na poziomie major.minor.
- Brak `success:true` lub odpowiedź inna niż JSON oznacza „to nie jest serwer RC” (tak robi M) [kod: M:app/lib/methods/getServerInfo.ts].
- M dodatkowo sprawdza websocket (`/websocket`, DDP connect). Błąd z „400” oznacza wyłączony websocket [kod: M:app/lib/services/connect.ts:431]. Od 9.1 serwer obsługuje tylko transport websocket (bez `/sockjs` xhr) [kod: S:CHANGELOG 9.1.0 #43281].

### 1.3 `supportedVersions` i `minimumClientVersions`
- `supportedVersions.signed` to JWT RS256. Payload (zdekodowany) [serwer]: `{timestamp, messages:[{remainingDays,title,subtitle,description,type,roles,params,link}], exceptions:{}, i18n:{en:{…},…}, versions:[{version:"9.1.2",security,infoUrl,expiration:"2027-06-30T23:59:59.999Z",releaseType,lts}], enforcementStartDate?}`.
- Algorytm M [kod: M:app/lib/methods/checkSupportedVersions.ts]: zweryfikuj JWT kluczem publicznym (`M:app/lib/constants/supportedVersions.ts`, `SIGNED_SUPPORTED_VERSIONS_PUBLIC_KEY`). Jeśli brak lub nieważny: `GET https://releases.rocket.chat/v2/server/supportedVersions?uniqueId=<settings.public uniqueID>&domain=<server>&source=mobile` (nie częściej niż co 12 h). Jeśli i to zawiedzie: wbudowany `app-supportedversions.json`. Starszy `timestamp` przegrywa z wbudowanym. Wersję serwera dopasowuje do `~major.minor` w `versions` (i `exceptions.versions`). `expiration` w przeszłości daje **expired**: M rozłącza się i blokuje serwer. W oknie `messages[].remainingDays` daje **warn** (baner, teksty z `i18n` z `{{instance_version}}`, `{{instance_domain}}`, `{{remaining_days}}`). `enforcementStartDate` w przyszłości zamienia expired na warn.
- `minimumClientVersions.mobile/desktop` dotyczą oficjalnych aplikacji (wersje 4.39.0/3.9.6). **Klient zewnętrzny nie ma tu swojej pozycji.** Zalecenie: MVP tylko wyświetla ostrzeżenie (warn/expired) i nie blokuje. Zapytanie do `releases.rocket.chat` wysyła do chmury RC domenę serwera użytkownika, więc ma być opcjonalne [niepotwierdzone, decyzja projektowa].

### 1.4 `GET /api/v1/settings.public` (bez auth)
- Paginacja `count` (max `API_Upper_Count_Limit`=100) i `offset`. 370 publicznych ustawień [serwer].
- Filtr: `?_id=A,B,C` (lista po przecinku) [kod: S:server/api/v1/settings.ts:149, serwer]. `query=` jest od 9.0 odrzucane. M dla serwerów <7.0 używał `query={"_id":…}` [kod: M:getServerInfo.ts].
- Element: `{"_id":"FileUpload_MaxFileSize","value":104857600,"enterprise"?:…, "invalidValue"?:…, "modules"?:…}`.
- Ustawienia potrzebne klientowi (wartości z serwera testowego) [serwer]:

| Grupa | Klucze (wartość testowa) |
|---|---|
| Logowanie | `Accounts_ShowFormLogin`(true), `Accounts_RegistrationForm`("Public"/"Secret URL"/"Disabled"), `Accounts_RegistrationForm_LinkReplacementText`, `Accounts_PasswordReset`(true), `Accounts_EmailVerification`(false), `Accounts_ManuallyApproveNewUsers`(false), `Accounts_EmailOrUsernamePlaceholder`, `Accounts_PasswordPlaceholder`, `Accounts_LoginExpiration`(90 dni), `Accounts_ForgetUserSessionOnWindowClose` |
| Polityka haseł | `Accounts_Password_Policy_*` (Enabled, MinLength 14, MaxLength -1, AtLeastOne{Lower,Upper,Number,SpecialCharacter}, ForbidRepeatingCharacters(+Count 3)); prościej `GET /api/v1/pw.getPolicy` (bez auth) |
| 2FA | `Accounts_TwoFactorAuthentication_Enabled`, `_By_TOTP_Enabled`, `_By_Email_Enabled`(false), `_Enforce_Password_Fallback`(true) |
| SSO | `LDAP_Enable`, `CAS_enabled`, `CAS_login_url`, `CAS_popup_width/height`, `SAML_Custom_Default*`, `Accounts_OAuth_{Apple,Github,Gitlab,Google,Nextcloud}`, `API_Gitlab_URL`, `Accounts_Iframe_api_url/method` |
| Pliki | `FileUpload_Enabled`, `FileUpload_MaxFileSize`(104857600), `FileUpload_MediaTypeWhiteList`(""), `FileUpload_MediaTypeBlackList`("image/svg+xml"), `FileUpload_ProtectFiles`(true), `FileUpload_Enabled_Direct`, `Message_Attachments_Thumbnails_*`, `Accounts_AvatarBlockUnauthenticatedAccess`(true), `Message_AudioRecorderEnabled`, `Message_VideoRecorderEnabled` |
| Wiadomości | `Message_MaxAllowedSize`(5000), `Message_AllowEditing`(+`_BlockEditInMinutes`), `Message_AllowDeleting`(+`_BlockDeleteInMinutes`), `Message_AllowPinning`, `Message_AllowStarring`, `Message_ShowDeletedStatus`, `Message_GroupingPeriod`(300), `Message_Read_Receipt_Enabled`(false), `Threads_enabled`, `Discussion_enabled`, `Hide_System_Messages`([]), `Store_Last_Message`, `UI_Use_Real_Name`, `UI_Allow_room_names_with_special_chars`, `Unread_Count`("user_and_group_mentions_only"), `Unread_Count_DM`("all_messages"), `Favorite_Rooms`, `E2E_Enable` |
| Inne | `Site_Url`, `Site_Name`, `uniqueID`, `Language`, `Force_SSL`, `Assets_*` (`{"defaultUrl":"images/logo/logo.svg"}` lub `{"url":…}`) |

Niepubliczne (np. `API_Upper_Count_Limit`, `API_Enable_CORS`, `SMTP_Host`) zwracają przez `GET /api/v1/settings/<id>` dla zwykłego użytkownika błąd [serwer: dla admina 200 `{_id,value}`].

### 1.5 Usługi logowania
- `GET /api/v1/settings.oauth` (bez auth) zwraca `{"services":[…],"success":true}`. Na serwerze testowym lista jest pusta [serwer]. Kształt elementu [kod: S:server/api/v1/settings.ts:169]: dla wbudowanych `{_id,name,clientId,buttonLabelText,buttonColor,buttonLabelColor,custom:false,hideButtonOnMobile:true}`; dla custom/SAML pełny rekord + `hideButtonOnMobile:true`; dla `apple`, `cas`, `ldap` `hideButtonOnMobile:false`. Komentarz w kodzie: „Older mobile app versions only support the legacy Meteor OAuth flow, so they must hide these buttons”.
- `GET /api/v1/service.configurations` (bez auth) zwraca `{"configurations":[…]}` (pełne konfiguracje bez `secret`) [serwer: pusta lista].
- M: jeśli jakaś usługa ma `hideButtonOnMobile:true`, pokazuje przycisk **„Login on web”**, który otwiera `${server}/home?loginClient=mobile` [kod: M:app/containers/LoginServices/index.tsx:28, ServiceList.tsx:23]. Opis flow w §3.8.

---

## 2. Uwierzytelnianie żądań

- Nagłówki: **`X-User-Id: <userId>` + `X-Auth-Token: <authToken>`**. Oba są wymagane. Sam token, `Authorization: Bearer <authToken>` i cookie dla `/api/v1/*` dają **401** [serwer].
- Wyjątek: `Authorization: Bearer` dla tokenów OAuth2 serwera RC (OAuth Apps), gdy brak X-User-Id [kod: S:server/api/v1/middlewares/authentication.ts]. Nie dotyczy MVP.
- Personal Access Token wysyła się identycznie (`X-Auth-Token: <PAT>`, `X-User-Id`) [serwer].
- 401 bez sesji: `{"success":false,"error":"You must be logged in to do this."}` (fixture `error_unauthenticated.json`). Nie ma `status`/`message` [serwer]. Reakcja klienta na 401 przy endpointach innych niż login: token wygasł lub został unieważniony, więc wyczyść sesję i pokaż ekran logowania (M robi `logoutOnError`).
- Pliki: §8.3. Avatary: §8.5.

---

## 3. Logowanie, sesja, 2FA, SSO

### 3.1 `POST /api/v1/login` (bez auth)
Body (JSON), warianty [serwer]:
| Body | Wynik |
|---|---|
| `{"user":"alice","password":"…"}` | 200 (`user` z `@` jest traktowany jako e-mail) |
| `{"user":"alice@example.com","password":"…"}` | 200 |
| `{"username":"…","password":"…"}` / `{"email":…}` | 200 |
| `{"user":"…","password":{"digest":"<sha256 hex>","algorithm":"sha-256"}}` | 200 (hasło nie leci jawnie) |
| `{"user":"…","password":{"hashed":"…"}}` | **401** `error-invalid-login-attempt`. Mimo kodu w `loginCompatibility` nie działa |
| `{"user":"…","password":"…","code":"123456"}` | 200 z TOTP (lub kodem e-mail / zapasowym) |
| `{"totp":{"login":{"user":{"username":"…"},"password":"…"},"code":"…"}}` | 200 (forma Meteor) |
| `{"resume":"<authToken lub PAT>"}` | 200, **zwraca ten sam token** (nie odświeża) |
| dodatkowe nieznane pole obok user/password | 401 `error-invalid-login-attempt` |
[kod: S:server/api/ApiClass.ts:927-1050]

Sukces (fixture `login_success.json`):
```json
{"status":"success","data":{"userId":"tvz9qvyjeZygcYaNn","authToken":"<redacted>",
 "me":{"_id":"…","username":"r-rest-u2","name":"…","emails":[{"address":"…","verified":true}],
       "status":"offline","active":true,"roles":["user"],"settings":{"profile":{},"preferences":{…}},
       "avatarETag":"…","avatarUrl":"http://host/avatar/r-rest-u2","email":"…","isOAuthUser":false,
       "requirePasswordChange":false,"services":{"password":{"exists":true}},"_updatedAt":"…"}}}
```
Uwaga: w odpowiedzi sukcesu **nie ma pola `success`**. Jest `status:"success"` i `data` [serwer]. `me` ma te same pola co `GET /api/v1/me`. Odpowiedź **nie** zawiera `tokenExpires`. Wylicz go jako `now + Accounts_LoginExpiration dni` albo zignoruj [kod].

Błędy (status **401**, body z `error`, `message`, czasem `details`) [serwer]:
| Sytuacja | Body |
|---|---|
| złe hasło, brak użytkownika, pusty body, zły resume | `{"success":false,"error":"Unauthorized","message":"Unauthorized"}` (te same dla wszystkich, ochrona przed enumeracją) |
| wymagany 2FA | `{"success":false,"error":"totp-required","details":{"method":"totp","codeGenerated":false,"availableMethods":["totp"]},"message":"TOTP Required"}` |
| zły kod | `{"success":false,"error":"totp-invalid","details":{…jak wyżej…},"message":"TOTP Invalid"}` |
| za dużo prób kodu e-mail | `error:"totp-max-attempts"` [kod: S:server/lib/2fa/code/index.ts:254] |
| niedozwolony kształt | `{"success":false,"error":"error-invalid-login-attempt","details":{"function":"Accounts.validateLoginAttempt"},"message":"Invalid login attempt"}` |
Fixture: `login_unauthorized.json`, `login_totp_required.json`, `login_totp_invalid.json`.

Kod TOTP można wysłać w body `code` **lub** nagłówkiem `x-2fa-code` (+`x-2fa-method: totp`) [serwer]. Na web używaj body (§0.7).

Przepływ jak w M [kod: M:app/lib/services/connect.ts:361 loginTOTP]: login, a przy `totp-required`/`totp-invalid` dialog kodu dla `details.method` (`totp`/`email`/`password`). Potem ponowienie **tym samym body + `code`**. Dla `method:"email"` dialog pokazuje „kod wysłany” (`details.codeGenerated`, `details.emailOrUsername`) i przycisk „wyślij ponownie” przez `POST /api/v1/users.2fa.sendEmailCode {"emailOrUsername":"…"}` (bez auth, limit 5/min, zawsze `{"success":true}`, także dla nieistniejącego) [kod: S:server/api/v1/users.ts:1550].

### 3.2 Sesja, wygaśnięcie, wylogowanie
- Token żyje `Accounts_LoginExpiration` dni (90) od **utworzenia** (`when`). Resume go nie przedłuża. Okresowe zadanie `expireLoginTokens` usuwa stare tokeny [kod: S:server/lib/auth/expireLoginTokens.ts]. Po wygaśnięciu każde żądanie daje 401, więc trzeba zalogować się od nowa. Nie ma refresh tokenu [kod, serwer: resume zwraca identyczny token].
- `POST /api/v1/logout` (auth) usuwa **tylko bieżący** token. Odpowiedź: **200 z pustym body** [serwer]. Kod zwraca `{status:'success',data:{message:"You've been logged out!"}}` [kod: ApiClass.ts:1052], ale nowy router tego nie serializuje. Ponowne wywołanie daje 401. Dopuszczalny jest też GET (deprecated).
- `POST /api/v1/users.logout {}` wywołuje `unsetLoginTokens(userId)` i **wylogowuje wszystkie urządzenia**. Odpowiedź `{"message":"User <id> has been logged out!","success":true}` [kod, serwer]. **Nie używać** jako zwykłego „wyloguj”.
- `POST /api/v1/users.logoutOtherClients` usuwa wszystkie inne tokeny (bez PAT) i zwraca `{token, tokenExpires}` [kod: users.ts:1731]. Opcja „wyloguj inne urządzenia”.
- Sekwencja wylogowania M [kod: M:app/lib/methods/logout.ts:119]: `DELETE /api/v1/push.token {"token":<device token>}`, potem logout (DDP), czyszczenie cookies, bazy i kluczy.

### 3.3 Rejestracja
- `POST /api/v1/users.register` (bez auth) `{"username","name","email","pass","secretURL"?, "reason"?}`. Uwaga: pole to **`pass`**, nie `password` [serwer].
- 200: `{"user":{"_id","name","type":"user","status":"offline","active":true,"username","__rooms":["GENERAL"]},"success":true}`. **Brak tokenu**, więc potem trzeba wywołać `login` [serwer].
- Błędy 400 [serwer]: polityka haseł daje `{"error":"The password provided does not meet the server's password policy.","errorType":"error-password-policy-not-met","details":[{"error":"error-password-policy-not-met-minLength","message":"…"},…]}`; zajęta nazwa daje `{"success":false,"error":"Username is already in use"}` (bez errorType!).
- Pokaż formularz tylko gdy `Accounts_RegistrationForm=="Public"` (lub „Secret URL” z linkiem zaproszeniowym). Przy `Accounts_ManuallyApproveNewUsers` i `Accounts_EmailVerification` login się nie uda, dopóki konto nie zostanie zatwierdzone lub potwierdzone [niepotwierdzone, ustawienia off].
- Limit `Rate_Limiter_Limit_RegisterUser` (1 na okno API) [kod: S:server/settings/rate.ts:74].
- Pomocnicze: `GET users.checkUsernameAvailability?username=` (auth), `GET pw.getPolicy` (bez auth) zwraca `{"enabled":true,"policy":[["get-password-policy-minLength",{"minLength":14}],…]}` [serwer]. `users.getPasswordPolicy` daje 404 (usunięte) [serwer].

### 3.4 Reset hasła
- `POST /api/v1/users.forgotPassword {"email":"…"}` (bez auth) zawsze zwraca `{"success":true}`, także dla nieistniejącego adresu. Gdy `Accounts_PasswordReset=false` daje 400 „Password reset is not enabled” [serwer, kod: users.ts:1238]. Brak `email` daje 400 `error-invalid-params` [serwer].
- Link w mailu prowadzi do **webowego** `/reset-password/<token>`. REST endpointu na ustawienie nowego hasła z tokenem **nie ma** (zostaje metoda DDP `resetPassword`) [kod: brak w S:server/api]. Zalecenie MVP: po wysłaniu pokaż komunikat „sprawdź pocztę”, reset odbywa się w przeglądarce.
- [niepotwierdzone]: **SMTP_Host na serwerze testowym jest pusty**, więc mail nie wyszedł (Mailpit pusty). Do testów e2e trzeba skonfigurować SMTP na mailpit (to zmiana globalna, dla koordynatora).

### 3.5 2FA: TOTP, e-mail, hasło
Endpointy (REST, od 8.8; stare metody DDP `2fa:*` usunięto w 9.0) [kod: CHANGELOG 9.0.0 #40656]:
| Endpoint | Body | Odpowiedź [serwer] |
|---|---|---|
| `POST users.enableTotp` | `{}` | `{"secret":"BASE32","url":"otpauth://totp/Rocket.Chat:<user>?secret=…","success":true}` |
| `POST users.validateTotp` | `{"code":"123456"}` | `{"codes":[12 kodów zapasowych],"success":true}`. **Rotuje wszystkie inne tokeny logowania (poza PAT)**, bieżący zostaje [dok: openapi authentication.yaml:827; serwer: bieżący działał] |
| `GET users.totpCodesRemaining` | | `{"remaining":12,"success":true}` |
| `POST users.regenerateTotpCodes` | `{"code"}` | `{codes}` lub 400 `invalid-totp` |
| `POST users.disableTotp` | `{"code"}` | |
| `POST users.2fa.enableEmail` / `disableEmail` | | wymaga `Accounts_TwoFactorAuthentication_By_Email_Enabled` (off na testowym) |
`enableTotp`/`validateTotp` mają `twoFactorRequired` (od 8.8), ale świeży użytkownik bez metod 2FA jest zwolniony (patrz niżej) [kod].

Endpointy wrażliwe. Z `twoFactorRequired: true` w `S:server/api/v1/users.ts`: `users.generatePersonalAccessToken`, `users.regeneratePersonalAccessToken`, `users.removePersonalAccessToken`, `users.enableTotp`, `users.validateTotp`, `users.2fa.disableEmail`, `users.resetE2EKey`, `users.resetTOTP`, `users.update` (admin). Ponadto `users.updateOwnBasicInfo` idzie przez `saveUserProfile` opakowane `twoFactorRequired(…,{requireSecondFactor:true})`: pole `data.typedPassword` (sha256 hasła) działa jako kod metody `password`, a w razie TOTP potrzebne są nagłówki. `users.deleteOwnAccount` bierze `password` (sha256) w body [kod: S:server/meteor-methods/users/saveUserProfile.ts:210, users.ts:466]. Reguły:
- bez kodu: **400** (nie 401!) `{"success":false,"error":"TOTP Required [totp-required]","errorType":"totp-required","details":{"method":"totp","codeGenerated":false,"availableMethods":["totp"]}}` (fixture `endpoint_totp_required.json`) [serwer];
- ponów z nagłówkami **`x-2fa-code: <kod>`** i **`x-2fa-method: totp|email|password`**;
- metoda `password` (fallback, gdy użytkownik nie ma TOTP ani e-mail 2FA, a `Enforce_Password_Fallback=true` i ma hasło): `x-2fa-code = sha256_hex(hasło)` [kod: S:server/lib/2fa/code/PasswordCheckFallback.ts → `compareUserPassword(user,{sha256: code})`; serwer: bez kodu 400 `details:{"method":"password","codeGenerated":false,"availableMethods":[]}`, jawne hasło jako kod daje 400 `totp-invalid`, sha256 hex daje 200, kolejne wywołanie z tym samym tokenem i User-Agent przechodzi bez kodu (remember)]. Pusta `availableMethods` przy `method:"password"` oznacza „poproś o hasło”;
- kody zapasowe są akceptowane jako `code` w loginie [serwer].

### 3.6 „Zapamiętanie” 2FA (dlaczego czasem nie pyta)
[kod: S:server/lib/2fa/code/index.ts:80-128]. Kod nie jest wymagany, gdy:
1. token jest PAT z `bypassTwoFactor:true`;
2. użytkownik **utworzony < `Accounts_TwoFactorAuthentication_RememberFor` s temu** (1800 s) i nie ma żadnej metody 2FA [serwer: świeży r-rest-u2 wygenerował PAT bez kodu];
3. po udanej weryfikacji kodu na danym tokenie przez 1800 s, **pod warunkiem tego samego odcisku** `sha256({userAgent, clientAddress})`.
   - **POPRAWKA (weryfikacja):** w REST odcisk w praktyce zależy **tylko od IP**. `generateConnection(this.requestIp, this.request.headers)` przekazuje obiekt `Headers`, więc `httpHeaders['user-agent']` daje `undefined` [kod: S:server/api/ApiClass.ts:163,801; S:server/lib/2fa/code/index.ts:59].
   - Na żywo, po weryfikacji z `User-Agent: UA-A`, wywołanie z `User-Agent: UA-B` bez kodu przeszło (200) [serwer]. Twierdzenie autora „inny User-Agent dał 400” się nie potwierdziło.
   - Zapamiętanie działa **per token**: inny token tego samego użytkownika z tym samym UA i IP dostał 400 `totp-required` [serwer].
   - Login z `code` **nie** zapamiętuje 2FA dla nowo wydanego tokenu: pierwsze wrażliwe wywołanie po takim loginie i tak dało 400 `totp-required` [serwer].
   - W DDP `httpHeaders` to zwykły obiekt, więc tam UA wchodzi do odcisku [kod: P:ddp-server/src/Session.ts].

Wniosek dla klienta: obsługa `totp-required` musi być generyczna (interceptor, który pokazuje dialog i ponawia z nagłówkami) dla każdego endpointu. Zmiana IP, np. przejście z Wi-Fi na LTE, kasuje zapamiętanie. Stały User-Agent nie szkodzi, ale w REST niczego nie daje.
- `x-2fa-method` jest opcjonalny: sam `x-2fa-code` z kodem TOTP przeszedł (200). Kod zapasowy w `x-2fa-code` z `x-2fa-method: totp` też przechodzi [serwer]. Ten sam kod TOTP został przyjęty dwukrotnie w obrębie okna 30 s (brak ochrony przed powtórzeniem) [serwer].

### 3.7 Personal Access Token (logowanie tokenem)
- `POST users.generatePersonalAccessToken {"tokenName":"…","bypassTwoFactor":false}` daje `{"token":"…","success":true}` (wymaga 2FA, uprawnienie `create-personal-access-tokens`: admin, user) [serwer].
- Duplikat nazwy: 400 `{"error":"A token with this name already exists [error-token-already-exists]","errorType":"error-token-already-exists","details":{"method":"personalAccessTokens:generateToken"}}` [serwer].
- `GET users.getPersonalAccessTokens` zwraca `{tokens:[{name,createdAt,lastTokenPart,bypassTwoFactor}]}` [kod]. `POST users.regeneratePersonalAccessToken {tokenName}`, `POST users.removePersonalAccessToken {tokenName}` (oba z 2FA).
- Logowanie PAT w kliencie: formularz „ID użytkownika + token”, potem `GET /api/v1/me` z nagłówkami. Alternatywa: `POST login {"resume":"<PAT>"}`, które zwraca ten sam PAT i `me` [serwer]. Usunięty PAT daje 401.

### 3.8 OAuth / SAML / CAS / LDAP / Apple
Nic z tego nie jest skonfigurowane na serwerze testowym. Poniższe pochodzi z kodu [kod] i nie było testowane end-to-end [niepotwierdzone].

**Zmiany 9.0** [kod: CHANGELOG 9.0.0]: usunięto legacy Meteor OAuth (`Accounts_OAuth_Use_Modern_Flow`) i proxy OAuth (#42369). Usunięto dostawców Facebook, Twitter, LinkedIn, WordPress, Drupal, Meteor, GitHub Enterprise i Dolphin (#41992). **Custom OAuth wymaga licencji `oauth-enterprise`** (#42477). **LDAP i SAML wymagają Premium** (#41643). Crowd usunięty. Metoda DDP `OAuth.retrieveCredential` usunięta.

**OAuth (Google, GitHub, GitLab, Nextcloud, Apple-web, custom)**, flow serwerowy Passport [kod: S:server/lib/oauth/configureOAuthServices.ts, passportOAuthCallback.ts]:
1. Klient otwiera `GET {server}/oauth/{provider}?loginClient=mobile` (lub `desktop`). Serwer zapisuje `loginClient` w sesji (cookie `oauth`, TTL 5 min) i przekierowuje do dostawcy z `state` i PKCE. `redirect_uri = {Site_Url}/_oauth/{provider}`.
2. Callback `/_oauth/{provider}`: jeśli użytkownik ma 2FA, przekierowanie na `/2fa/{totp|email}/{challengeId}?loginClient=…` (webowy formularz 2FA). W przeciwnym razie przekierowanie na `{Site_Url}/home?loginCode=<64 znaki>&loginClient=mobile`.
3. Webowy klient serwera (strona `/home`) robi `POST /api/v1/loginCode.redeem {"code":"<64>"}`, które zwraca `{"loginToken","userId","success":true}` (bez auth, limit 10/min, kod jednorazowy; zły kod daje 400 `{"success":false,"error":"error-invalid-code"}` [serwer]), potem dla `loginClient=mobile|desktop`: **`window.location = "rocketchat://auth?host=<origin>&token=<resumeToken>&userId=<id>"`** [kod: S:client/lib/buildAuthDeeplinkURL.ts, S:client/views/root/hooks/useOAuthLogin.ts].
4. Błąd: `{Site_Url}/home?oauthError=error-oauth-login-failed|error-invalid-username`.

Konsekwencje dla Fluttera:
- **Android, iOS, desktop**: otwórz `{server}/home?loginClient=mobile` (ogólny „Zaloguj przez przeglądarkę”, jak M; użytkownik wybiera dowolną metodę na webowym ekranie logowania) albo bezpośrednio `{server}/oauth/{name}?loginClient=mobile` w **wbudowanym WebView** (np. `webview_flutter`, `flutter_inappwebview`, na desktopie `desktop_webview_window`) i przechwyć nawigację na schemat `rocketchat://auth`. Odczytaj `token` i `userId`, wywołaj `login {"resume":token}`. Jeśli użytkownik jest już zalogowany w webie, hook `useShareSessionWithOtherClients` też wykona przekierowanie z jego bieżącym tokenem [kod]. **System browser plus rejestracja schematu `rocketchat://` koliduje z oficjalną aplikacją**, więc zalecany jest WebView z przechwyceniem.
- **Web (Flutter web na innym origin)**: popup na origin serwera komunikuje się `postMessage(…, window.location.origin)`, czyli tylko z tym samym origin. Redirect wraca na `/home` serwera. Cross-origin **nie ma sposobu** na odebranie tokenu bez proxy na tym samym origin [kod: passportOAuthCallback.ts:sendPopupMessage]. MVP web: tylko hasło i PAT. Opcja: hostować Flutter web pod tym samym origin co RC (reverse proxy), wtedy można czytać `localStorage['Meteor.loginToken']`/`['Meteor.userId']` [kod: CHANGELOG 9.0.0 #42979; niepotwierdzone].
- **SAML**: M otwiera `{server}/_saml/authorize/{provider}/{ssoToken}` w WebView i czeka na URL z `saml_idp_credentialToken`. Webowy klient dla `loginClient=mobile` robi `rocketchat://auth?type=saml&host=…&credentialToken=…`. Potem `POST /api/v1/login {"saml":true,"credentialToken":"…"}` [kod: M:app/lib/methods/helpers/parseSamlOrCasRedirect.ts, S:client/lib/buildAuthDeeplinkURL.ts, S:ee/server/lib/saml/loginHandler.ts]. Premium.
- **CAS**: `ssoToken = random(17)`, WebView `{CAS_login_url}?service={server}/_cas/{ssoToken}`. Strona `/_cas/` zawiera atrybut `data-rc-cas-token`. Potem `login {"cas":{"credentialToken":ssoToken}}` [kod: M:app/lib/methods/helpers/casLogin.ts]. `/_cas/abc` odpowiada HTML 200 [serwer].
- **LDAP**: ten sam `POST /login {"user","password"}`. Serwer sam zamienia go na `{ldap:true,username,ldapPass}`, gdy `LDAP_Enable` [kod: ApiClass.ts:960]. M wysyła jawnie `{"username","ldapPass","ldap":true,"ldapOptions":{}}`. Premium.
- **Apple (iOS natywnie)**: `login {"identityToken","fullName","email"}` (M: `loginOAuthOrSso`) [kod: M:serviceLogin.ts].

---

## 4. Lista pokoi: `rooms.get` + `subscriptions.get`

### 4.1 Wywołania
- `GET /api/v1/rooms.get[?updatedSince=<ISO>]` zwraca `{"update":[IRoom…],"remove":[…],"success":true}` [serwer].
- `GET /api/v1/subscriptions.get[?updatedSince=<ISO>]` zwraca `{"update":[ISubscription…],"remove":[{"_id":"<subId>","_deletedAt":"ISO"}],"success":true}` [serwer].
- Bez `updatedSince`: wszystko, `remove:[]`. Brak paginacji, więc przy tysiącach pokoi odpowiedź jest duża [kod: S:server/api/v1/rooms.ts:228].
- Zły `updatedSince` (`yesterday`, liczba ms) w **`subscriptions.get`** daje 400 `{"error":"The \"lastUpdate\" query parameter must be a valid date. [error-roomId-param-invalid]","errorType":"error-roomId-param-invalid"}` (komunikat i kod niespójne z nazwą parametru) [serwer]. **`rooms.get`** odpowiada inaczej: 400 `errorType:"error-updatedSince-param-invalid"` [serwer, weryfikacja]. Format: ISO-8601 (`Date.parse`).
- Pojedyncza subskrypcja: `GET subscriptions.getOne?roomId=` zwraca `{"subscription":{…}}`. Pojedynczy pokój: `GET rooms.info?roomId=` lub `?roomName=` [serwer].

### 4.2 Delta sync (sprawdzone) [serwer]
| Zdarzenie od `t0` | `subscriptions.get?updatedSince=t0` | `rooms.get?updatedSince=t0` |
|---|---|---|
| dodano do nowego pokoju | `update:[sub]` | `update:[room]` |
| wyrzucenie z pokoju (`groups.kick`) | `remove:[{_id:subId,_deletedAt}]` | **nic** (pokój istnieje) |
| pokój usunięty (`groups.delete`) | `remove:[{subId}]` | `remove:[{_id:rid,_deletedAt}]` |
| utworzony i usunięty między synchronizacjami | tylko `remove` | tylko `remove` |
| ukrycie (`rooms.hide`) | `update:[sub z "open":false]` | – |
Fixture: `subscriptions_get_delta.json`, `rooms_get_delta.json`.

Algorytm: zapisz `lastSync`. Ponieważ `remove` w subskrypcjach podaje **id subskrypcji**, nie `rid`, trzymaj mapę `subId → rid`. Jako `updatedSince` używaj czasu **serwera** (np. max z `_updatedAt` otrzymanych rekordów albo nagłówka `Date` minus kilka sekund zapasu), nie zegara urządzenia [rekomendacja]. Usuwaj pokój z listy, gdy znika subskrypcja (pokoje bez subskrypcji nie są „moje”).

### 4.3 Pola i scalanie
- Subskrypcja (fixture `subscriptions_get.json`): `_id, rid, t ('c'|'p'|'d'|'l'), name, fname, u, ts, ls (last seen), lr (last reply), open, alert, unread, userMentions, groupMentions, tunread[], tunreadUser[], tunreadGroup[], f (ulubione), roles ['owner'|'moderator'|'leader'], prid?, archived?, blocked?, blocker?, hideUnreadStatus?, hideMentionStatus?, disableNotifications?, _updatedAt` [serwer]. Pola z wartością domyślną bywają **nieobecne** (`f`, `roles`, `ls`, `tunread`), więc wszystko jest opcjonalne.
- Pokój (fixture `rooms_get.json`): `_id, t, name, fname, u (twórca), ts, _updatedAt, msgs, usersCount, ro, default, sysMes, lastMessage (pełna wiadomość z md/reactions), lm, topic?, description?, announcement?, prid? (dyskusja), teamId?, teamMain?, encrypted?, archived?, avatarETag?, usernames?/uids? (DM)` [serwer].
- **Nazwa do wyświetlenia**: `fname ?? name` (dyskusje mają `name` = losowe id, `fname` = tytuł) [serwer]. DM 1:1: `sub.name` = username rozmówcy, `sub.fname` = jego pełna nazwa (zależnie od `UI_Use_Real_Name`). DM grupowy: `name` = `"r-rest-u2, r-rest-u3"`. Self-DM: `name` = własny username [serwer].
- **Ukryte**: pokazuj tylko `open == true` [serwer: hide → open:false].
- **Sortowanie „aktywność”** jak M [kod: M:app/lib/methods/helpers/mergeSubscriptionsRooms.ts:49]: `roomUpdatedAt = max(sub.lr, room.lm ?? sub.ts ?? sub._updatedAt)`, malejąco. Alfabetycznie: `fname`/`name` (wg `UI_Use_Real_Name`). Preferencje użytkownika: `me.settings.preferences.sidebarSortby` (`activity`|`alphabetical`), `sidebarShowUnread`, `sidebarShowFavorites`, `sidebarGroupByType` [serwer].
- **Nieprzeczytane** [serwer + kod]:
  - `unread` = licznik. W kanałach i grupach domyślnie liczy **tylko wzmianki** (`Unread_Count = user_and_group_mentions_only`), w DM wszystko (`Unread_Count_DM = all_messages`). Dlatego `flutchat-history` u alice ma `unread:0, alert:true`.
  - `alert:true` = są nowe wiadomości (pogrub pokój).
  - `userMentions` (bezpośrednie @me) / `groupMentions` (@all/@here). Styl badge'a wg `UI_Unread_Counter_Style` ("Different_Style_For_User_Mentions").
  - `tunread` = lista `tmid` wątków z nieprzeczytanymi odpowiedziami. `tunreadUser`/`tunreadGroup` = wątki ze wzmianką [serwer: po odpowiedzi w wątku z @r-rest-u1 `tunread:["<tmid>"], tunreadUser:["<tmid>"]`].
  - `hideUnreadStatus`/`hideMentionStatus` (ustawienia powiadomień pokoju) wyłączają badge.
- Licznik pokoju alternatywnie: `GET channels.counters?roomId=` (`groups.counters`, `im.counters`) zwraca `{joined,members,unreads,unreadsFrom,msgs,latest,userMentions}` [serwer].

### 4.4 Akcje na liście [serwer]
`POST rooms.hide {roomId}`, `POST rooms.open {roomId}`, `POST rooms.favorite {roomId,favorite:true|false}`, `POST rooms.leave {roomId}` (8.3+), `POST rooms.join {roomId, joinCode?}` (8.6+, dowolny typ). Starsze per-typ: `channels.join`, `channels.leave` / `groups.leave` / `im.leave`. Wszystkie zwracają `{"success":true}`.

---

## 5. Historia i synchronizacja wiadomości

### 5.1 Które endpointy
| Endpoint | Parametry | Odpowiedź | Uwagi [serwer/kod] |
|---|---|---|---|
| **`GET rooms.history`** (8.9+) | `roomId`, `count` (domyślnie 20, max 100), jeden z `previous`/`next`/`aroundId`, `lastSeen` (ISO), `showThreadMessages` (domyślnie true) | `{messages[] (zawsze od najnowszej), cursor:{next,previous} (stringi ms lub null), firstUnread?, unreadNotLoaded?}` | **Zalecany do ekranu pokoju.** Dowolny typ pokoju. Limit 20 żądań/10 s. `aroundId` służy do skoku do wiadomości. `lastSeen` = `sub.ls` daje `firstUnread` (pierwsza nieprzeczytana) i `unreadNotLoaded` (ile nieprzeczytanych poza stroną). Zły kursor: 400 `error-invalid-cursor`. Dwa kursory naraz: 400 `error-cursor-conflict`. Domyślnie **zawiera odpowiedzi w wątkach** (`tmid`), więc ustaw `showThreadMessages=false` albo filtruj. |
| `GET channels.history` / `groups.history` / `im.history` (alias `dm.*`) | `roomId` (`channels.history` przyjmuje jeszcze `roomName`), `latest`, `oldest` (ISO), `inclusive`, `count`, `offset`, `unreads`, `showThreadMessages` | `{messages[] (najnowsze pierwsze), unreadNotLoaded? (z unreads=true)}` | Domyślnie **ukrywa** odpowiedzi w wątkach bez `tshow` [serwer]. Typ musi pasować do pokoju. |
| `GET channels.messages` / `groups.messages` / `im.messages` | `roomId` (**wymagane, `roomName` daje 400** `must have required property 'roomId'`), `count`, `offset`, `sort={"ts":1}`, filtry `mentionIds`, `starredIds`, `pinned` | `{messages, count, offset, total}` | Offsetowa paginacja, **pokazuje wszystkie wiadomości łącznie z wątkami**. Dobra do „szukaj w plikach/pinach”, nie do czatu. `query=` daje 400 `must NOT have additional properties`. |
| `GET chat.syncMessages` | `roomId` + `lastUpdate` (ISO); albo `type=UPDATED|DELETED` + `next`/`previous`/`count` | `{result:{updated[], deleted:[{_id,_deletedAt}], cursor?}}` | Uzupełnienie luk po reconnect (zastąpiło DDP `loadMissedMessages`). Brak obu parametrów: 400 `error-param-required`. `type=UPDATED&count=2` bez kursora zwrócił puste listy [serwer], więc używaj `lastUpdate`. Szczegóły i pułapki kursorów pod tabelą. |
| `GET chat.getMessage?msgId=` | | `{message}` | Do weryfikacji wysyłki i deep linków. |
| `POST chat.getMessages` (8.9+) | `{msgIds:[…]}`? | | [niepotwierdzone, nie testowano] |
| `GET chat.getDeletedMessages?roomId&since=ISO` | | `{messages:[{_id}],count,offset,total}` | [serwer] |

**Uzupełnienia z weryfikacji (`rooms.history`)**
- `firstUnread` i `unreadNotLoaded` pojawiają się **tylko wtedy, gdy granica nieprzeczytanych leży poza załadowaną stroną**, czyli najstarsza wiadomość strony ma `ts > lastSeen` [kod: S:server/lib/messages/loadRoomHistory.ts `computeUnread`].
  - Na żywo: `lastSeen` = ts szóstej wiadomości od końca dało brak `firstUnread` i `unreadNotLoaded:0`. `lastSeen` = ts 51. wiadomości dało `firstUnread` i `unreadNotLoaded:30` [serwer].
  - Gdy granica jest na stronie, separator „nowe” klient wyznacza sam: pierwsza wiadomość z `ts > sub.ls`.
- `count` > 100 jest przycinany do 100 (`API_Upper_Count_Limit`) [serwer].
- Pierwsza strona (bez kursora) ma zawsze `cursor.next = null` [serwer, kod].
- Baza sortuje tylko po `ts` z limitem `count+1`. Tie-break po `_id` działa wyłącznie w pamięci, w obrębie strony [kod].

**Uzupełnienia z weryfikacji (`chat.syncMessages`)** [kod: S:server/publications/messages.ts, S:server/api/v1/chat.ts:675; serwer]
- **Kursory gubią rekordy o identycznym znaczniku na granicy strony.** `cursor.next` to `_updatedAt` (albo `_deletedAt`) **ostatniego zwróconego** rekordu, a kolejne zapytanie używa ostrego `$gt`.
  - Na seedzie (wiele par z tym samym `_updatedAt`) przejście `type=UPDATED` od `next=1` dało: `count=3` → 124/130, `count=7` → 128/130, `count=13` → 129/130 [serwer].
  - Kursor `next = cursor.next - 1` z deduplikacją po `_id` dał 130/130 [serwer].
- **Masowe usunięcie (`rooms.cleanHistory`) daje wszystkim rekordom w koszu ten sam `_deletedAt`** (40/40 identycznych) [serwer].
  - `type=DELETED` z `count < 40` zwraca wtedy tylko pierwszą stronę i staje. Nie pomaga nawet `next-1`, bo strona nie wnosi nic nowego.
  - `lastUpdate` zwrócił wszystkie 40 [serwer].
  - Wniosek: do zasypywania luk używaj `lastUpdate`, które nie ma limitu i nie gubi remisów. Gdy luka jest bardzo stara, wyczyść cache pokoju i załaduj go od nowa przez `rooms.history`.
- `type=UPDATED|DELETED` bez `next`/`previous` wpada w gałąź `getChannelHistory`, której wynik endpoint odrzuca. Stąd puste listy [kod]. Domyślne `count` przy kursorach to 20 [kod].
- `updated` (obie ścieżki) zawiera **także odpowiedzi w wątkach (`tmid`) i typy systemowe ukryte przez `Hide_System_Messages`/`sysMes`**. Filtr po stronie klienta jest obowiązkowy. Wiadomości `_hidden` są pomijane [kod: Messages.findForUpdates].
- `deleted` pochodzi z kolekcji kosza i obejmuje też `rooms.cleanHistory` [serwer].
- **Usunięcie nie zawsze trafia do `deleted`** [kod: S:server/lib/messages/deleteMessage.ts]:
  - Wiadomość z odpowiedziami (`tcount>0`, rodzic wątku) albo dowolna przy `Message_ShowDeletedStatus=true` zostaje w bazie jako `t:"rm"`, `msg:""`. Przychodzi w `updated` i strumieniem `stream-room-messages`, bez `deleteMessage` [serwer: rodzic wątku].
  - Przy `Message_KeepHistory=true` (i `ShowDeletedStatus=false`) wiadomość dostaje `_hidden:true`. **Nie ma jej wtedy ani w `updated`, ani w `deleted`**, więc usunięcie z czasu rozłączenia jest dla `chat.syncMessages` niewidoczne [kod; nie sprawdzone na żywo, bo to ustawienie globalne]. Obejście: dla pokoi z cache okresowo porównuj stronę `rooms.history` z cache.

### 5.2 Pułapka: kolizje `ts` (sprawdzone)
Seed wysyłał równolegle, więc 6 par wiadomości ma identyczny `ts` co do ms [serwer]. `rooms.history?previous=<cursor>` (zapytanie `ts < cursor`) i `channels.history?latest=<ts ostatniej>` (exclusive) **pominęły `seedhist0101`** (129/130). Obejście potwierdzone na żywo: `rooms.history?previous=<int(cursor)+1>` albo `channels.history?latest=…&inclusive=true` z deduplikacją po `_id` daje 130/130. Przerwij pętlę, gdy strona nie wnosi nowych `_id`. *Weryfikacja: strata zależy od tego, czy remis wypadnie na granicy strony. Powtórka dała przy `count=20` 130/130 bez obejścia, a przy `count=7` i `count=13` 129/130. Obejście +1 dało 130/130 dla `count` ∈ {5,7,10,13,20,25,30,50}. Ograniczenie obejścia: jeśli więcej niż `count` wiadomości ma ten sam `ts`, strona +1 nie wniesie nowych `_id` i pętla się zatrzyma przed starszymi wiadomościami. Wtedy jako `previous` podaj sam kursor bez +1 [serwer, kod].*

### 5.3 Ordering i scalanie
- Wiadomości z tym samym `ts`: kolejność wg `_id` (tie-break serwera w `rooms.history`) [kod: S:server/lib/messages/loadRoomHistory.ts:sortByTs].
- Cache lokalny: klucz `_id`. Aktualizacje (edycja, reakcja, pin, licznik wątku) zmieniają `_updatedAt`, a `ts` zostaje.

---

## 6. Wysyłanie i operacje na wiadomościach (sprawdzone na r-rest-c1)

### 6.1 `POST chat.sendMessage`
Body: `{"message":{"_id"?:"…","rid":"…","msg":"…","tmid"?:"…","tshow"?:true,"alias"?,"emoji"?,"avatar"?,"attachments"?,"blocks"?}, "previewUrls"?:[…]}` [serwer/kod].
- 200: `{"message":{_id,rid,msg,ts,u:{_id,username,name},_updatedAt,md:[AST],mentions:[{_id,username,name,type:"user"}],channels:[],urls:[]},"success":true}` (fixture `chat_send_message.json` zawiera już stan po edycji, reakcjach, pinie i wątku) [serwer].
- **Własne `_id`** (zalecane do idempotencji, tak robi M): serwer **nie waliduje formatu** (`"a b/c"` zostało przyjęte). Generuj 17 znaków `[23456789ABCDEFGHJKLMNPQRSTWXYZabcdefghijkmnopqrstuvwxyz]` jak Meteor `Random.id()` [serwer, rekomendacja].
- Powtórka z tym samym `_id` (dowolny użytkownik) daje **400 `{"success":false,"error":"Cannot read properties of undefined (reading 'u')"}`**, a wiadomość się nie zmienia (fixture `error_send_duplicate_id.json`) [serwer]. Przyczyna: `sendMessage` zwraca `undefined` [kod: S:server/lib/messages/sendMessage.ts:257]. Klient: przy tym błędzie lub timeoucie wywołaj `GET chat.getMessage?msgId=<_id>`. Jeśli istnieje i `u._id == ja`, oznacz jako wysłaną.
- Nieznane pole (np. `ts`) daje 400 `"The message fields cannot be set through 'chat.sendMessage': ts"` (9.0+) [serwer].
- Bez `rid`: 400 `"The 'rid' property on the message object is missing."`. Za długa (> `Message_MaxAllowedSize`=5000): 400 `errorType:"error-message-size-exceeded"`. **Pusty `msg` przechodzi (200)**, więc blokuj po stronie klienta [serwer].
- `tshow` bez `tmid` daje 400 `invalid-params` [kod: S:server/meteor-methods/messages/sendMessage.ts:53]. Wysłanie do pokoju read-only bez `post-readonly` daje błąd [niepotwierdzone].
- `chat.postMessage {roomId|channel, text, alias?, emoji?, attachments?}` jest przeznaczony dla botów i integracji. Odpowiedź `{"ts":1797972458539 (liczba!),"channel":rid,"message":{…,"groupable":false,"parseUrls":true}}`. Nie przyjmuje własnego `_id`. **Nie używać w kliencie** [serwer].

### 6.2 Edycja i kasowanie
- `POST chat.update {"roomId","msgId","text","previewUrls"?}` daje `{"message":{…,"editedAt","editedBy":{_id,username}}}` [serwer]. Cudza wiadomość bez `edit-message`: 400 `{"error":"Message editing not allowed [error-action-not-allowed]","errorType":"error-action-not-allowed","details":{"method":"updateMessage","action":"Message_editing"}}`. Zwróć uwagę na **400**, nie 403 [serwer].
- `POST chat.delete {"roomId","msgId","asUser"?}` daje `{"_id","ts":"1797972458881" (string ms!),"message":{_id,rid,u}}` [serwer]. Ponowne: 400 `No message found with the id of "…".`. Cudza wiadomość: 400 `Not allowed [error-action-not-allowed]` [serwer]. `ts` w odpowiedzi to `Date.now()` z chwili odpowiedzi, a nie `_deletedAt` [kod: S:server/api/v1/chat.ts].
- **Usunięcie rodzica wątku (`tcount>0`) nie usuwa dokumentu.** Wiadomość dostaje `t:"rm"`, `msg:""`, a odpowiedzi zostają. Tak samo dzieje się z każdą wiadomością przy `Message_ShowDeletedStatus=true`. Klient musi renderować `t:"rm"` jako „wiadomość usunięta” [serwer, kod: S:server/lib/messages/deleteMessage.ts].
- Kiedy wolno [kod + ustawienia]: edycja, gdy `Message_AllowEditing` i (`edit-message` w pokoju **lub** własna wiadomość) i nie minęło `Message_AllowEditing_BlockEditInMinutes` (0 = bez limitu). Kasowanie, gdy `Message_AllowDeleting` i (`delete-message` **lub** własna z `delete-own-message`) i limit `Message_AllowDeleting_BlockDeleteInMinutes`. `force-delete-message` i `bypass-time-limit-edit-and-delete` omijają ograniczenia.

### 6.3 Reakcje, piny, gwiazdki [serwer]
- `POST chat.react {"messageId","emoji":":thumbsup:"|"tada","shouldReact"?:bool}` (bez `shouldReact` działa jako przełącznik) daje `{"success":true}`. Zły emoji: **403** `{"error":"Invalid emoji provided.","errorType":"error-forbidden"}`. W wiadomości: `"reactions":{":thumbsup:":{"usernames":["r-rest-u1"]}}` (klucze zawsze z dwukropkami).
- `POST chat.pinMessage {"messageId"}` (`pin-message`: owner, moderator, admin) daje `{"message":<wiadomość systemowa t:"message_pinned" z attachments[cytat]>}`. Bez uprawnienia: **403** `{"success":false,"error":"Not Authorized","errorType":"error-forbidden"}` (fixture `error_forbidden.json`). Oryginał dostaje `pinned:true, pinnedAt, pinnedBy`. `POST chat.unPinMessage {messageId}`.
- `POST chat.starMessage {"messageId"}` / `chat.unStarMessage`. Wiadomość ma `starred:[{_id:<uid>}]`.
- Listy: `GET chat.getPinnedMessages?roomId`, `chat.getStarredMessages?roomId`, `chat.getMentionedMessages?roomId` zwracają `{messages,count,offset,total}`.

### 6.4 Wątki [serwer]
- Odpowiedź: `chat.sendMessage` z `tmid`. Rodzic dostaje `tcount, tlm, replies:[uid…]`. Odpowiedzi mają `tmid`. `tshow:true` pokazuje odpowiedź także w kanale.
- `GET chat.getThreadsList?rid=&type=unread|following&text=&count=&offset=` zwraca `{threads:[rodzice],count,offset,total}`. **`type=all` daje 400** (enum tylko `following`/`unread`; dla wszystkich pomiń `type`) [serwer, kod: RT:v1/chat.ts:243].
- `GET chat.getThreadMessages?tmid=&count=&offset=` zwraca `{messages,count,offset,total}` (bez rodzica) (fixture `chat_get_thread_messages.json`).
- `GET chat.syncThreadMessages?tmid=&updatedSince=ISO` zwraca `{"messages":{"update":[],"remove":[]}}`. `GET chat.syncThreadsList?rid=&updatedSince=ISO` zwraca `{"threads":{"update":[],"remove":[]}}`.
- `POST chat.followMessage` / `chat.unfollowMessage {mid}`. `POST chat.readThread {"tmid"}` czyści `tunread`/`tunreadUser` dla wątku, ale nie `unread` pokoju.
- Wątki wyłączone (`Threads_enabled=false`) dają 403 „Threads Disabled” [kod: CHANGELOG 9.0.0 #43214].

### 6.5 Dyskusje [serwer]
- `POST rooms.createDiscussion {"prid","t_name","reply"?,"users"?:[usernames],"pmid"?,"encrypted"?}` zwraca `{"discussion":{_id,rid,prid,fname:t_name,name:<losowe>,t:"c"|"p",topic:<nazwa rodzica>,description?…}}`. Wymaga członkostwa w rodzicu (9.0+) [kod: CHANGELOG #43038].
- W pokoju rodzica pojawia się wiadomość systemowa `t:"discussion-created"`, `msg:<fname>`, `drid`, `dcount`, `dlm`. Przy `pmid` oryginał wiadomości dostaje odnośnik.
- `GET rooms.getDiscussions?roomId=` zwraca `{discussions,count,offset,total}`. `GET chat.getDiscussions?roomId=` to wariant.

### 6.6 Wyszukiwanie [serwer]
- `GET chat.search?roomId=&searchText=&count=&offset=` zwraca `{messages}`. Tekst (`/regex/` zwrócił pusto przy domyślnym providerze). Globalnie: `GET spotlight?query=` zwraca `{users:[…,outside:true],rooms:[]}`; `GET directory?type=users|channels|teams&text=&count=` zwraca `{result,count,offset,total}`.

### 6.7 Odczyt i potwierdzenia [serwer]
- `POST subscriptions.read {"rid","readThreads"?:true}` zeruje `unread/alert/userMentions` i ustawia `ls`. Wątki czyści tylko z `readThreads:true` lub `chat.readThread`.
- `POST subscriptions.unread {"roomId"}` lub `{"firstUnreadMessage":{"_id":"<mid>"}}` daje `alert:true, unread:1, ls` cofnięte przed tę wiadomość.
- `GET chat.getMessageReadReceipts?messageId=` daje **400 „This is an enterprise feature [error-action-not-allowed]”** (Premium; także `Message_Read_Receipt_Enabled=false`) [serwer]. MVP: pomiń.

### 6.8 Wiadomości systemowe (do renderowania)
Spotkane [serwer]: `au` (dodano użytkownika; `msg`=username, `u`=kto dodał), `uj` (dołączył), `ul` (opuścił), `message_pinned` (z `attachments[0].text` cytatem), `discussion-created` (`drid`). Każda ma `t`, często `groupable:false`, `msg` jako parametr. Pełna lista typów i ukrywanie: `Hide_System_Messages` (globalnie) + `room.sysMes` [kod: S:server/lib/messaging/getHiddenSystemMessages.ts]. Fixture `channels_history.json` zawiera `au`, `discussion-created`, `message_pinned`, załącznik obrazu, odpowiedź w wątku z `tshow` i wiadomość z reakcjami.

---

## 7. Kanały, DM, członkowie, uprawnienia

### 7.1 Tworzenie [serwer]
- `POST channels.create {"name","members"?:[usernames],"readOnly"?,"extraData"?}` zwraca `{"channel":{…}}`. `groups.create` analogicznie (`{"group":…}`).
  - duplikat: 400 `errorType:"error-duplicate-channel-name"`, `details.channel_name`;
  - zła nazwa (spacje, polskie znaki przy `UI_Allow_room_names_with_special_chars=false`): 400 `error-invalid-room-name`;
  - sprawdzenie: `GET rooms.nameExists?roomName=` zwraca `{"exists":true}`.
- `POST im.create {"username"}`, grupowy `{"usernames":"a,b"}` (string po przecinku), self-DM z własnym username. Zwraca `{"room":{_id,rid,t:"d",usernames:[…]}}`. **Idempotentne** (ten sam `_id` przy powtórce). Nieistniejący użytkownik: 400 `error-invalid-user`. Alias `dm.create`.
- Członkowie: `channels.invite {roomId, username|userId}`, `channels.kick`, `channels.addModerator/addOwner/addLeader` (i `groups.*`), `rooms.invite` [kod].

### 7.2 Lista członków [serwer]
`GET channels.members?roomId=&count=&offset=` (`groups.members`, `im.members`) zwraca `{members:[{_id,username,name,status,avatarETag?}],count,offset,total}`. `GET rooms.membersOrderedByRole?roomId=` zwraca to samo plus `roles` i `subscription:{_id,ts,roles}`, właściciele pierwsi.

### 7.3 Uprawnienia: jak wyliczać
- `GET permissions.listAll[?updatedSince=ISO]` zwraca `{"update":[{"_id":"pin-message","roles":["owner","moderator","admin"],"_updatedAt"}…],"remove":[]}`. 993 wpisów, delta działa [serwer]. Fixture `permissions_listall_sample.json`.
- `GET roles.list` zwraca role z `scope`: `Users` (globalne: admin, user, bot, app, guest, …) lub `Subscriptions` (per-pokój: owner, moderator, leader) [serwer].
- Role w pokoju: `sub.roles` (własne) lub `GET rooms.roles?rid=` / `channels.roles?roomId=` (wszyscy z rolami) [serwer].
- **Algorytm M** [kod: M:app/lib/methods/helpers/hasPermission.ts]: `hasPermission(perm, rid) = perm.roles ∩ (me.roles ∪ sub(rid).roles) ≠ ∅`. Do tego dochodzą ustawienia globalne (`Message_AllowPinning`, `Message_AllowEditing`…) i stan pokoju (`ro` daje `post-readonly`, `archived`, `muted` zawiera mój username).
- Domyślne role istotnych uprawnień [serwer]: `create-c/p/d`: admin, user, bot, app; `start-discussion`: +user, guest; `pin-message`, `edit-message`, `delete-message`, `mute-user`, `edit-room`, `remove-user`, `add-user-to-joined-room`, `post-readonly`: admin, owner, moderator; `delete-own-message`: admin, user; `force-delete-message`, `delete-c/p`, `archive-room`, `set-owner/moderator`, `set-react-when-readonly`: admin, owner; `mention-all/here`: także user; `create-personal-access-tokens`: admin, user; `api-bypass-rate-limit`: admin, bot, app; `preview-c-room`: admin, user.
- Odświeżanie: delta `permissions.listAll?updatedSince` przy starcie i reconnect. Zmiany na żywo idą przez strumień DDP (temat realtime) [niepotwierdzone tutaj].

---

## 8. Pliki, podglądy, avatary, emoji

### 8.1 Upload: `rooms.media` + `rooms.mediaConfirm` (jedyna droga w 9.x)
`rooms.upload` **usunięto w 8.0.0** [kod: CHANGELOG 8.0.0 #36857]. Legacy `/ufs/...` usunięto w 9.0 (zwraca HTML SPA, 200 text/html) [serwer].
1. `POST /api/v1/rooms.media/{rid}`, `multipart/form-data`, pole **`file`** (+ opcjonalne `content`: JSON string z metadanymi, dla E2EE). Zwraca `{"file":{"_id":"6b2a…","url":"/file-upload/<id>/<nazwa>"},"success":true}` [serwer]. Plik tymczasowy wygasa po **24 h** bez potwierdzenia [kod: rooms.ts:292].
2. `POST /api/v1/rooms.mediaConfirm/{rid}/{fileId}` JSON `{"msg"?,"description"?,"tmid"?,"fileName"?,"t"?,"e2e"?,…}` zwraca `{"message":{…,"file":{…},"files":[…],"attachments":[…]}}` [serwer].
- Pułapki: **ponowne `mediaConfirm` tego samego pliku tworzy DRUGĄ wiadomość** (odpowiedź zawiera pierwszą), więc nie ponawiaj bez sprawdzenia [serwer]. Potwierdzenie cudzego uploadu: 400 `{"error":"[invalid-file]","errorType":"invalid-file"}` [serwer].
- Błędy uploadu [serwer/kod: S:server/api/lib/MultipartUploadHandler.ts]: typ z czarnej listy (SVG) daje 400 `{"error":"File type is not accepted. [error-invalid-file-type]","errorType":"error-invalid-file-type"}`; za duży daje `error-file-too-large` (limit `FileUpload_MaxFileSize`+1 bajt, nie testowano 100 MB); brak pliku: `error-no-file`; więcej niż 1 plik: `error-too-many-files`. Waliduj typ i rozmiar **przed** wysłaniem: `FileUpload_MediaTypeWhiteList` (pusty = wszystko), `FileUpload_MediaTypeBlackList`, `FileUpload_Enabled`, `FileUpload_Enabled_Direct` (DM).
- Uprawnienie: użytkownik musi móc pisać w pokoju (inaczej 403) [kod: rooms.ts:280].
- Kształt wiadomości z obrazem [serwer]:
```json
"file":{"_id":"…","name":"r-rest-big.png","type":"image/png","size":5150,"format":"png","typeGroup":"image"},
"files":[{…oryginał…},{"_id":"…570","name":"thumb-r-rest-big.png","type":"image/png","size":3333,"typeGroup":"thumb"}],
"attachments":[{"title":"r-rest-big.png","title_link":"/file-upload/<orig>/r-rest-big.png","title_link_download":true,
  "image_url":"/file-upload/<THUMB id>/r-rest-big.png","image_type":"image/png","image_size":5150,
  "image_dimensions":{"width":480,"height":360},"image_preview":"<base64 JPEG ~32px>","image_alt":"<description>","type":"file","fileId":"…"}]
```
  **POPRAWKA (weryfikacja):** wcześniej stało tu `1200×900`, co było błędem. Gdy powstaje miniatura, `image_dimensions` to wymiary **miniatury**, czyli obrazka pod `image_url` (480×360 dla oryginału 1200×900). `image_size` to nadal rozmiar **oryginału** [serwer, fixture `channels_history.json`, kod: S:server/meteor-methods/messages/sendFileMessage.ts:84-108]. Wymiarów oryginału REST w wiadomości nie podaje. Proporcje są zachowane. `description` przy obrazach trafia do `image_alt`, a przy audio, wideo i plikach do `description` [kod].
  Miniatura (`typeGroup:"thumb"`, ≤480×360) powstaje tylko dla obrazów większych od progu. Dla 64×48 `image_url` wskazuje oryginał, a `files` ma 1 element [serwer]. `image_preview` (base64 JPEG) służy jako placeholder blur. Plik nie-obraz: `attachments[{title,title_link,title_link_download,type:"file",format:"TXT",size,fileId}]`. Audio i wideo analogicznie z `audio_url`/`video_url` [kod, niepotwierdzone].
- `GET rooms.images?roomId=` / `channels.files?roomId=` (`groups.files`, `im.files`) zwracają listę uploadów (`{files:[{_id,name,size,type,rid,userId,identify,path,url,uploadedAt,…}],count,offset,total}`) [serwer].

### 8.2 Kolejność dla klienta
Upload z postępem (multipart, `dio` z `onSendProgress`). Gdy przerwany, nie ma wznowienia: wyślij od nowa (nowy fileId). Potwierdzenie robisz raz, a przy niepewności sprawdzasz `channels.files`/`chat.syncMessages`.

### 8.3 Pobieranie chronionych plików (`FileUpload_ProtectFiles=true`) [serwer]
| Sposób | `/file-upload/<id>/<name>` |
|---|---|
| bez auth | **403** (puste body) |
| nagłówki `X-User-Id` + `X-Auth-Token` | 200 |
| cookie `rc_uid=…; rc_token=…` | 200 |
| query `?rc_uid=…&rc_token=…` | 200 |
| `Authorization: Bearer` | 403 |
| użytkownik spoza pokoju (nawet publicznego) | 403 |
- Odpowiedź: `Content-Disposition: attachment; filename*=UTF-8''…`, `Cache-Control: max-age=31536000` (cache'uj po `_id`), `Content-Security-Policy: default-src 'none'`, `X-Frame-Options: sameorigin`.
- **Web**: GET z nagłówkami X-Auth wymusza preflight, a `OPTIONS /file-upload/...` daje **403** z samym `Access-Control-Allow-Origin: *` [serwer], więc fetch z nagłówkami z innego origin **nie zadziała**. Użyj query `rc_uid`/`rc_token` (tak robi M dla wszystkich platform [kod: M:formatAttachmentUrl.ts]). GET bez nagłówków ma `ACAO: *` [serwer]. Ryzyko: token w URL trafia do logów, historii i cache; nie loguj URL-i.
- `CDN_PREFIX` (jeśli ustawiony) to alternatywny host plików, zaufany jak serwer [kod: M].

### 8.4 Podglądy linków
Wiadomość ma `urls:[{url, meta:{…}, headers?, parsedUrl?}]`. Meta wypełnia się asynchronicznie (przychodzi aktualizacją wiadomości). `GET chat.getURLPreview?roomId=&url=` służy do podglądu przed wysłaniem, a potem `previewUrls` w `chat.sendMessage` [kod: CHANGELOG 6.6]. Na seedzie `meta:{}` (brak dostępu do internetu lub `API_Embed`) [serwer].

### 8.5 Avatary [serwer]
- URL: `/avatar/{username}`, `/avatar/room/{rid}`, `/avatar/@{roomName}`, `/avatar/uid/{userId}`. Parametry `size`, `format=png` i `etag` (`user.avatarETag` lub `room.avatarETag`; zmiana etag unieważnia cache).
- Przy `Accounts_AvatarBlockUnauthenticatedAccess=true`: **nagłówki X-Auth-Token są ignorowane** i serwer zwraca 200 `image/svg+xml` z inicjałami zamiast zdjęcia. Prawdziwy avatar (`image/png`, `Cache-Control: public, max-age=3600`) przychodzi **tylko z cookie albo query `rc_uid`/`rc_token`**. Sprawdzone po `users.setAvatar`. Pułapka: wygląda jak „brak avatara”, nie jak błąd.
- Brak avatara: SVG z inicjałami (`format`/`size` nie zmieniają typu).
- M buduje URL tak: `${server}/avatar/${room}?format=png&size=${dpr*size}&rc_token=…&rc_uid=…&etag=…` [kod: M:app/lib/methods/helpers/getAvatarUrl.ts].
- Zmiana własnego: `POST users.setAvatar` multipart pole **`image`** (lub JSON `{"avatarUrl"}`) zwraca `{"success":true}`. Reset: `POST users.resetAvatar` [serwer/kod].

### 8.6 Emoji własne
`GET emoji-custom.list[?updatedSince=ISO]` zwraca `{"emojis":{"update":[{_id,name,aliases,extension,etag?}],"remove":[]}}`. `GET emoji-custom.all` zwraca paginowane `{emojis,count,offset,total}`. Na serwerze testowym brak emoji [serwer]. URL obrazka: `/emoji-custom/{encodeURIComponent(name)}.{extension}` [kod, niepotwierdzone na żywo]. W `md` emoji ma postać `{"type":"EMOJI","value":{"type":"PLAIN_TEXT","value":"rocket"},"shortCode":"rocket"}` [serwer].

---

## 9. Rate limiting
- Ustawienia: `API_Enable_Rate_Limiter` (domyślnie **true**; na serwerze testowym **false**), `API_Enable_Rate_Limiter_Limit_Calls_Default`=10, `_Limit_Time_Default`=60000 ms [kod: S:server/settings/rate.ts; serwer: admin settings].
- Klucz limitu: **(IP klienta, metoda+route)**, nie użytkownik. Wielu użytkowników za NAT dzieli limit. Uprawnienie `api-bypass-rate-limit` (admin, bot, app) omija limit [kod: S:server/api/ApiClass.ts:430].
- Endpointy z własnym limitem [kod]: `rooms.history` 20/10 s, `loginCode.redeem` 10/min, `users.2fa.sendEmailCode` 5/min. Część endpointów ma `rateLimiterOptions:false`.
- Nagłówki przy każdym limitowanym żądaniu: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset` (**epoch ms**) [kod: ApiClass.ts:451-456]. **Web ich nie odczyta** (brak `Access-Control-Expose-Headers`) [kod: cors.ts].
- 429: `{"success":false,"error":"Error, too many requests. Please slow down. You must wait 37 seconds before trying this endpoint again."}`. Liczba sekund jest tylko w tekście (`details` nie jest zwracane) [kod: ApiClass.ts:415, 459]. Klient: backoff wg `X-RateLimit-Reset`, a gdy go brak, parsuj liczbę z komunikatu lub czekaj domyślnie 60 s. Kolejkuj żądania per route.
- OAuth `/oauth/*` ma osobny limiter z 429 `{"success":false,"error":"Too many requests. Please try again later."}` [kod: S:server/configuration/configurePassport.ts].
- [niepotwierdzone na żywo]: nie zmieniałem ustawień globalnych. Test wymaga `RC_RATE_LIMITER=true ./rc.sh up` (koordynator).

## 10. CORS i przeglądarka
- `API_Enable_CORS` domyślnie **false** (na testowym true, `API_CORS_Origin="*"`). Przy false preflight daje **405** „CORS not enabled…”, więc Flutter web z innego origin nie działa, dopóki admin nie włączy [kod: cors.ts, settings/general.ts:24].
- Allow-Headers (stałe): `Origin, X-Requested-With, Content-Type, Accept, X-User-Id, X-Auth-Token, x-visitor-token, Authorization`. Allow-Methods: `GET, POST, PUT, DELETE, HEAD, PATCH` [serwer]. **Brak `x-2fa-code`/`x-2fa-method`** (§0.7). Brak `Access-Control-Allow-Credentials`, więc cookies cross-origin odpadają.
- Lista originów (`API_CORS_Origin="https://a,https://b"`): nieznany origin w preflight daje 403 „Invalid origin” [kod].
- `/avatar/*`: `ACAO:*`, bez preflight dla prostego GET. `/file-upload/*`: preflight 403 (§8.3).
- Rekomendacja web: komunikacja tylko z nagłówkami X-User-Id/X-Auth-Token na `/api/*`, pliki i avatary przez query `rc_uid`/`rc_token`, 2FA tylko w loginie. Token trzymaj w `sessionStorage`/`localStorage` (decyzja bezpieczeństwa).

## 11. Format dat i JSON
- REST: daty jako string ISO-8601 UTC z ms (`"2026-12-22T20:47:38.259Z"`) [serwer]. Parsuj `DateTime.parse(...).toUtc()`.
- Wyjątki [serwer]: `chat.postMessage.ts` to liczba (ms); `chat.delete.ts` to **string** z ms; kursory `rooms.history`/`chat.syncMessages` to stringi ms (przekazuj bez zmian, nie parsuj jako datę poza obejściem §5.2).
- DDP i `POST /api/v1/method.call/<m>` (body `{"message":"<EJSON string>"}`): odpowiedź `{"message":"<EJSON string>","success":true}`, a daty mają postać `{"$date":1797972612620}` [serwer, `getRoomByTypeAndName`]. Konwerter dat w modelach musi przyjmować: String ISO, int ms, String cyfr, `{"$date": int}`.
- Wiele metod DDP usunięto w 9.0 (`loadHistory`, `getSingleMessage`, `sendMessage`, `getRoomRoles`, `readMessages`, …). Zwracają `Method 'X' not found [404]` w EJSON, przez `method.call` jako HTTP 400 [serwer, kod: CHANGELOG 9.0.0 #40656]. **Nie używać `method.call` w nowym kliencie.**
- Nieznany endpoint: **404 `text/plain` „404 Not Found”** (nie JSON!) [serwer].

## 12. Kształty błędów (9.x) i mapowanie w kliencie
| HTTP | Body | Kiedy |
|---|---|---|
| 400 | `{"success":false,"error":"<msg> [<kod>]","errorType":"<kod>","details"?:{…}}` | błąd biznesowy (ClientSafeError) |
| 400 | `{"success":false,"error":"<msg>"}` (bez errorType) | `throw new Error` (np. duplikat nazwy użytkownika, duplikat `_id`, brak rid) |
| 400 | `{"success":false,"errorType":"error-invalid-params","error":"must have required property 'roomId'"}` | walidacja AJV |
| 401 | `{"success":false,"error":"You must be logged in to do this."}` | brak lub zły token |
| 401 | `{"success":false,"error":"…","message":"…","details"?}` | tylko `/login` |
| 403 | `{"success":false,"error":"<komunikat>","errorType":"error-forbidden"}` | brak uprawnień lub odmowa (pin, react, rooms.info bez dostępu) |
| 404 | `{"success":false,"error":"…"}` lub text/plain | brak zasobu / brak route |
| 429 | `{"success":false,"error":"Error, too many requests…"}` | rate limit |
Źródło: [kod: CHANGELOG 9.0.0 #43138 #43214, ApiClass.ts:840-858; serwer]. Mapowanie: najpierw `errorType`; gdy go brak, szukaj `[kod]` w `error` regexem `/\[([\w-]+)\]$/`; dla 401 ze ścieżką inną niż `/login` wyloguj. Uwaga: **niektóre odmowy nadal są 400** (`error-action-not-allowed` w `chat.update`/`chat.delete`, read receipts), a nie 403 [serwer].

---

## 13. Endpointy MVP: tabela

Wersje: „9.x” oznacza sprawdzone na 9.1.2. „≤6.x” oznacza starsze niż changelog w repo (6.2), bez dokładnej daty [niepotwierdzone]. Wersje z changelogu: [kod: S:CHANGELOG.md].

| Endpoint | Kiedy używać | Od wersji | Uwagi |
|---|---|---|---|
| `GET /api/info` | dodanie serwera, start | ≤6.x | `version` = major.minor; JWT supportedVersions |
| `GET settings.public?_id=a,b` | po dodaniu serwera, cache | ≤6.x (`_id` filtr ≥7.0) | max 100/stronę; `query` usunięte 9.0 |
| `GET settings.oauth` | ekran logowania | ≤6.x | `hideButtonOnMobile` |
| `GET pw.getPolicy` | rejestracja, zmiana hasła | ≤6.x | bez auth |
| `POST login` | hasło / resume / PAT / 2FA | ≤6.x | sukces bez `success`; błędy 401 z `details` |
| `POST loginCode.redeem` | (tylko jeśli sam robisz OAuth na swoim origin) | ~9.0 [niepotw.] | kod 64 znaki |
| `GET me` | start sesji, weryfikacja tokenu | ≤6.x | |
| `POST logout` | wylogowanie tego urządzenia | ≤6.x | 200 puste body |
| `POST users.logoutOtherClients` | „wyloguj inne” | ≤6.x | NIE `users.logout` |
| `POST users.register` | rejestracja | ≤6.x | pole `pass`; potem login |
| `POST users.forgotPassword` | reset | ≤6.x | zawsze success |
| `POST users.enableTotp` / `validateTotp` / `disableTotp`, `GET users.totpCodesRemaining` | ustawienia 2FA | REST od 8.8 | validate rotuje inne tokeny |
| `POST users.2fa.sendEmailCode` | ponowne wysłanie kodu e-mail | ≤6.x | 5/min |
| `POST users.generatePersonalAccessToken` (+get/regenerate/remove) | PAT | ≤6.x | 2FA wymagane |
| `GET rooms.get?updatedSince` | lista pokoi, delta | ≤6.x | `remove` tylko dla usuniętych pokoi |
| `GET subscriptions.get?updatedSince` | lista pokoi, delta | ≤6.x | `remove` = id subskrypcji |
| `GET subscriptions.getOne?roomId` | odświeżenie jednego | ≤6.x | |
| `POST subscriptions.read` / `subscriptions.unread` | odczyt / „oznacz nieprzeczytane” | ≤6.x (DDP readMessages usunięte 9.0) | `readThreads` |
| `POST rooms.hide/open/favorite/leave/join` | akcje na liście | hide 7.4, leave (nowy) 8.3, join 8.6 | |
| `GET rooms.info?roomId|roomName` | szczegóły pokoju | ≤6.x | |
| `GET rooms.history` | **historia w pokoju** | 8.9 | kursory, `aroundId`, `lastSeen`; §5.2 |
| `GET channels/groups/im.history` | historia dla starszych serwerów | ≤6.x | ukrywa wątki; `inclusive` |
| `GET chat.syncMessages?lastUpdate` | luki po reconnect | ≤6.x (kursory ~7.x) | `{result:{updated,deleted}}` |
| `GET chat.getMessage?msgId` | deep link, weryfikacja wysyłki | ≤6.x | |
| `POST chat.sendMessage` | wysyłka (własny `_id`) | ≤6.x (ścisła walidacja 9.0) | duplikat 400 „reading 'u'” |
| `POST chat.update` / `chat.delete` | edycja / kasowanie | ≤6.x | odmowa 400 |
| `POST chat.react` | reakcje | ≤6.x | zły emoji 403 |
| `POST chat.pinMessage/unPinMessage`, `chat.starMessage/unStarMessage`, `GET chat.getPinnedMessages/getStarredMessages/getMentionedMessages` | piny, gwiazdki | ≤6.x | |
| `GET chat.getThreadsList`, `chat.getThreadMessages`, `chat.syncThreadMessages`, `chat.syncThreadsList`, `POST chat.readThread/followMessage/unfollowMessage` | wątki | ≤6.x (DDP wersje usunięte 9.0) | `type` tylko unread/following |
| `POST rooms.createDiscussion`, `GET rooms.getDiscussions` | dyskusje | ≤6.x | członkostwo wymagane od 9.0 |
| `GET chat.search`, `spotlight`, `directory` | wyszukiwanie | ≤6.x | |
| `POST rooms.media/{rid}` + `rooms.mediaConfirm/{rid}/{fileId}` | upload | ≤6.x; `rooms.upload` usunięte 8.0 | confirm nieidempotentny |
| `GET /file-upload/{id}/{name}` | pobieranie | – | query `rc_uid`/`rc_token`; `/ufs` usunięte 9.0 |
| `GET /avatar/...` | avatary | – | tylko cookie/query przy blokadzie |
| `GET emoji-custom.list?updatedSince` | emoji | ≤6.x | |
| `POST channels.create`, `groups.create`, `im.create`, `GET rooms.nameExists` | tworzenie | ≤6.x | `im.create` idempotentne |
| `GET channels/groups/im.members`, `rooms.membersOrderedByRole` | członkowie | ≤6.x / ~6.x | |
| `GET permissions.listAll?updatedSince`, `roles.list`, `rooms.roles` | uprawnienia | ≤6.x | algorytm §7.3 |
| `POST push.token` / `DELETE push.token` | push (osobny temat) | 9.0 zmienił kształt odpowiedzi | `{tokenValue, tokenType}` [kod: CHANGELOG #41382] |

## 14. Usunięte lub zmienione w 8.x/9.x (lista kontrolna)
[kod: S:CHANGELOG.md 8.0.0, 8.9.0, 9.0.0; serwer tam, gdzie zaznaczono]
- `rooms.upload` usunięte w 8.0.0. Zamiast niego `rooms.media` + `rooms.mediaConfirm`.
- `/ufs/...` usunięte w 9.0 [serwer: HTML zamiast pliku].
- Parametry `query` i `fields` usunięte w 9.0 (400 `error-invalid-params`). `channels.online`/`groups.online` wymagają `_id`. `users.list` nie zwraca `customFields`, `nickname`, `bio`, `statusText`… (użyj `users.info`).
- `channels.messages` (i `groups/im.messages`) wymaga `roomId`, `roomName` daje 400 [serwer]. `channels.history` wciąż przyjmuje `roomName` [serwer].
- `users.getPasswordPolicy` daje 404, używaj `pw.getPolicy` [serwer].
- 157 metod DDP usunięto w 9.0 (lista w changelogu, m.in. `loadHistory`, `loadMissedMessages`, `sendMessage`, `updateMessage`, `readMessages`, `getThreadsList`, `createDirectMessage`, `2fa:*`, `personalAccessTokens:*`, `OAuth.retrieveCredential`, `spotlight`, `getRoomRoles`). Dla każdej podano odpowiednik REST.
- 401 bez `status`/`message`; 403 z `errorType:"error-forbidden"`; `error-not-authorized` przeszło z 400 na 403; walidacja body ma `errorType:"error-invalid-params"` (wcześniej `invalid-params`); login bez `status:"error"` [serwer].
- `chat.sendMessage` odrzuca nieobsługiwane pola [serwer].
- `chat.postMessage` do pokoju bez dostępu daje 400 `error-invalid-room` (zamiast `error-not-allowed`).
- Pole użytkownika `phone` zamieniono na `phones[{number,label?}]`. `freeSwitchExtension` zamieniono na `sipExtension`.
- `push.token` zwraca płaskie `tokenValue`/`tokenType`.
- OAuth: tylko Passport+PKCE. Usunięto wielu dostawców. Custom OAuth, LDAP i SAML są Premium. Gravatar usunięty. Anonymous write usunięte (anonymous read zostało).
- Domyślny `MESSAGE_MAX_PARSE_LENGTH`=10000. Dłuższe wiadomości nie mają `md`, więc klient musi umieć renderować samo `msg`.
- 9.1: DDP tylko przez websocket (bez sockjs xhr).

Rozbieżności z dokumentacją [dok: https://docs.rocket.chat/apidocs/login-with-username-and-password, https://docs.rocket.chat/apidocs/upload-media-files-to-a-room, https://docs.rocket.chat/docs/rate-limiter]: dokumentacja loginu nie opisuje odpowiedzi błędów, `details` 2FA, formy `digest` ani tego, że resume zwraca ten sam token. Strona rate limitera nie wspomina nagłówków ani 429. Strona `rooms.media` jest zgodna, ale nie wspomina, że `rooms.upload` już nie istnieje. `developer.rocket.chat` przekierowuje (301) na `docs.rocket.chat`. Oficjalna specyfikacja OpenAPI w repo (`openapi/*.yaml`) jest aktualniejsza: zawiera `rooms.history`, `loginCode.redeem`, `users.enableTotp` oraz rotację tokenów w `validateTotp`.

## 15. Fixture (`test/fixtures/rest/`)
Wszystkie są realnymi body z 9.1.2 (status HTTP w nawiasie). Tokeny i sekrety mają wartość `"<redacted>"`, host to `rc.example.test`.
| Plik | Źródło |
|---|---|
| `info.json` (200) | `GET /api/info` bez auth (z pełnym JWT supportedVersions) |
| `settings_oauth.json` (200) | `GET settings.oauth` (pusta lista) |
| `login_success.json` (200) | `POST login` (preferences przycięte, znacznik `__trimmed__`) |
| `login_totp_required.json` (401), `login_totp_invalid.json` (401), `login_unauthorized.json` (401) | błędy logowania |
| `endpoint_totp_required.json` (400) | `users.removePersonalAccessToken` bez kodu 2FA |
| `error_unauthenticated.json` (401), `error_forbidden.json` (403), `error_invalid_params.json` (400), `error_send_duplicate_id.json` (400) | kształty błędów |
| `rooms_get.json`, `subscriptions_get.json`, `subscriptions_getone.json` (200) | lista pokoi r-rest-u1 (kanał, dyskusje, DM 1:1, DM grupowy, self-DM, read-only) |
| `rooms_get_delta.json`, `subscriptions_get_delta.json` (200) | `updatedSince` po utworzeniu i usunięciu grupy (`remove`) |
| `channels_history.json` (200) | wiadomości: systemowe `au`, `discussion-created`, `message_pinned`; obraz z miniaturą; odpowiedź w wątku z `tshow`; rodzic wątku z reakcjami, pinem, gwiazdką, edycją |
| `rooms_history.json` (200) | `rooms.history` z `cursor`, zawiera odpowiedź w wątku z plikiem |
| `chat_get_thread_messages.json`, `chat_get_threads_list.json` (200) | wątki |
| `chat_sync_messages.json` (200) | `chat.syncMessages?lastUpdate` |
| `chat_send_message.json` (200) | `chat.getMessage` rodzica wątku (pełny zestaw pól) |
| `permissions_listall_sample.json` (200) | wycinek `permissions.listAll` |

## 16. Czego nie sprawdzono i dlaczego
- E-mail 2FA, mail resetu hasła i weryfikacji: SMTP nieskonfigurowany, `Accounts_TwoFactorAuthentication_By_Email_Enabled=false`, a ustawień globalnych nie zmieniałem.
- 2FA fallback hasłem: sprawdzony dopiero po upływie 30-minutowego okna zwolnienia nowego konta (§3.5 i §3.6). Wynik zgodny z kodem.
- OAuth, SAML, CAS, LDAP, Apple: brak konfiguracji i licencji. Opis z kodu.
- Rate limiter (429): wyłączony globalnie. Opis z kodu.
- Serwer w podkatalogu: brak reverse proxy. Opis z kodu.
- Upload > `FileUpload_MaxFileSize` (100 MB): nie testowano.
- Read receipts: Premium.

---

## Weryfikacja (niezależna, 2026-12-22)

Weryfikator sprawdzał twierdzenia własnymi wywołaniami na żywym 9.1.2: konta `r-ver-u1..u3` i `r-ver-reg`, pokoje `r-ver-*`. Skrypty leżą w `v0102/` (`t01…t13.py`), a hasła i tokeny tylko poza repo. Kod czytał niezależnie od autora. Legenda: ✔ potwierdzone, ✘ obalone i poprawione w tekście, ~ doprecyzowane.

### Poprawione w tekście
| # | Twierdzenie | Wynik | Podstawa |
|---|---|---|---|
| 1 | „2FA remember wymaga tego samego User-Agent” (§3.6) | ✘ W REST odcisk to w praktyce samo IP (obiekt `Headers` w miejscu mapy). Inny UA bez kodu przeszedł. Zapamiętanie działa per token. Login z `code` nie zapamiętuje dla nowego tokenu | [serwer, kod: ApiClass.ts:163/801, 2fa/code/index.ts:59] |
| 2 | `image_dimensions` = wymiary oryginału 1200×900 (§8.1) | ✘ Przy miniaturze to wymiary miniatury (480×360). Fixture autora też ma 480×360 | [serwer, kod: sendFileMessage.ts:84-108] |
| 3 | Zły `updatedSince` daje `error-roomId-param-invalid` w obu endpointach (§4.1) | ~ Tylko `subscriptions.get`. `rooms.get` zwraca `error-updatedSince-param-invalid` | [serwer] |
| 4 | `lastSeen` „daje `firstUnread`” (§5.1) | ~ Tylko gdy granica nieprzeczytanych leży poza stroną. Inaczej `firstUnread` brak, a `unreadNotLoaded:0` | [serwer, kod: loadRoomHistory.ts] |
| 5 | „Na seedzie obie metody zgubiły 1” (§0.4, §5.2) | ~ Zależy od `count`: 129/130 przy 7 i 13, 130/130 przy 20. Obejście +1 zawsze 130/130. Gdy remis jest dłuższy niż `count`, +1 się zatrzymuje | [serwer] |
| 6 | `chat.syncMessages` z kursorami jako alternatywa | ✘ (nowe) Kursory gubią remisy `_updatedAt` na granicy każdej strony: 124/130 przy `count=3`. Po `rooms.cleanHistory` cała partia ma ten sam `_deletedAt` i `DELETED` staje po pierwszej stronie. `lastUpdate` jest kompletne | [serwer, kod: publications/messages.ts] |
| 7 | Usunięcie = rekord w `deleted` | ✘ (nowe) Rodzic wątku (`tcount>0`) i każde usunięcie przy `ShowDeletedStatus` dają `t:"rm"` w `updated`. Przy `KeepHistory` wiadomość dostaje `_hidden` i znika z obu list | [serwer: rodzic wątku; kod: deleteMessage.ts] |
| 8 | `x-2fa-method` wymagany | ~ Opcjonalny. Sam `x-2fa-code` przechodzi, kod zapasowy w nagłówku też. Ten sam kod TOTP przyjęty 2× w oknie | [serwer] |

### Potwierdzone (✔)
1. `users.logout` unieważnia wszystkie tokeny (drugi token od razu 401). `POST /logout` daje 200 z pustym body (`application/json`), ponowne wywołanie 401, inny token żyje. `GET /logout` też 200 [serwer, własne konto].
2. Ponowna wysyłka z tym samym `_id` (ten sam i inny użytkownik) daje 400 „reading 'u'”, a oryginał zostaje bez zmian [serwer].
3. `chat.sendMessage`: `ts` daje 400 „fields cannot be set”, pusty `msg` daje 200, `tshow` bez `tmid` daje 400 `invalid-params`, brak `rid` daje 400 bez errorType [serwer].
4. 401 = `{"success":false,"error":"You must be logged in to do this."}` przy braku auth, złym tokenie, `Bearer` i samym tokenie [serwer].
5. Nieznany endpoint i `/api/v1/info`: 404 `text/plain` „404 Not Found”. `/api/info` daje `"9.1"` dla zwykłego użytkownika i `"9.1.2"` plus `info{version,build,marketplaceApiVersion,commit}` dla admina [serwer].
6. Login:
   - złe hasło i nieistniejący użytkownik dają identyczne 401 `Unauthorized`;
   - forma `digest` sha-256 działa;
   - dodatkowe pole i `{hashed}` dają 401 `error-invalid-login-attempt`;
   - `resume` zwraca ten sam token;
   - forma Meteor `{totp:{login,code}}` działa [serwer].
7. 2FA:
   - `enableTotp` zwraca `{secret,url}` (świeże konto bez kodu, potwierdza zwolnienie <30 min), a `validateTotp` daje 12 kodów;
   - **inne tokeny tracą ważność (401), bieżący działa**;
   - login bez kodu daje 401 `totp-required` z `details{method,codeGenerated,availableMethods}`, zły kod daje 401 `totp-invalid`;
   - kod przyjmowany w body, w nagłówku `x-2fa-code` i jako kod zapasowy;
   - endpoint wrażliwy bez kodu daje 400 `errorType:"totp-required"` (kształt jak w fixture), a nagłówki odblokowują [serwer].
7a. Fallback hasłem po upływie 30 min od utworzenia konta bez 2FA [serwer: r-ver-u1, 21:47 UTC]:
   - bez kodu: 400 `totp-required` z `details:{"method":"password","codeGenerated":false,"availableMethods":[]}`;
   - jawne hasło jako `x-2fa-code`: 400 `totp-invalid`;
   - `sha256_hex(hasło)` z `x-2fa-method: password`: 200;
   - kolejne wywołanie bez kodu: 200 (remember).
8. CORS: preflight `/api/*` daje 200 z `Allow-Headers` bez `x-2fa-*` (lista dokładnie jak w §10) [serwer].
9. Pobieranie plików:
   - `/file-upload`: bez auth 403, nagłówki, cookie i query dają 200, `Bearer` 403;
   - użytkownik spoza publicznego kanału dostaje 403;
   - preflight daje 403 z `ACAO:*` [serwer].
10. Avatar przy blokadzie: nagłówki dają SVG (304 B), cookie i query dają PNG z `Cache-Control: public, max-age=3600`. `/avatar/uid/<id>` z query daje PNG [serwer].
11. Upload:
    - `rooms.media` zwraca `{file:{_id,url}}`, a drugie `mediaConfirm` tworzy **drugą** wiadomość i odpowiada pierwszą;
    - cudzy `mediaConfirm` daje 400 `invalid-file`;
    - SVG daje 400 `error-invalid-file-type`, brak pliku 400 `error-no-file`;
    - `rooms.upload` daje 404, a `/ufs/...` 200 z HTML [serwer].
12. Delta pokoi [serwer]:
    - wyrzucenie z pokoju daje `subscriptions.get.remove=[{_id:<subId>,_deletedAt}]` **bez `rid`**, a `rooms.get` nic;
    - usunięcie pokoju daje oba `remove`;
    - `rooms.hide` daje `open:false`.
13. Liczniki [serwer]:
    - w kanale zwykła wiadomość daje `alert:true, unread:0`, a wzmianka `unread:1, userMentions:1`;
    - w DM `unread` liczy wszystko;
    - druga zwykła wiadomość przy `alert:true` nie zmienia subskrypcji, więc nie ma jej w delcie, ale `rooms.get` delta niesie nowe `lm`;
    - `channels.counters` ma kształt jak w §4.3.
14. `im.create` jest idempotentne, a `rid` DM to 24-hex (nie konkatenacja uid) [serwer].
15. Formaty [serwer]: `chat.postMessage.ts` to liczba, `chat.delete.ts` string ms, a `method.call` zwraca EJSON w stringu `message`.
16. Odmowy [serwer]:
    - cudza edycja: 400 `error-action-not-allowed` z `details.action`;
    - cudze kasowanie: 400;
    - zły emoji: 403 `error-forbidden`;
    - pin bez prawa: 403 `Not Authorized`;
    - `getThreadsList type=all`: 400 `error-invalid-params`;
    - `channels.messages?roomName` i `?query`: 400;
    - read receipts: 400 „enterprise feature”.
17. `rooms.history` [serwer, kod]:
    - domyślnie 20, `count=500` przycięte do 100;
    - `previous=abc` daje 400 `error-invalid-cursor`, dwa kursory 400 `error-cursor-conflict`;
    - `previous` to ostre `$lt` po `ts`;
    - limit 20/10 s w kodzie.
18. `users.register` [serwer]:
    - wymaga `pass` (z `password` jest 400 „must have required property 'pass'”);
    - zwraca brak tokenu i `__rooms:["GENERAL"]`;
    - duplikat daje 400 bez errorType.
19. `users.forgotPassword` z nieistniejącym adresem daje `{"success":true}`, a bez `email` 400 `error-invalid-params`. `pw.getPolicy` zwraca 200, `users.getPasswordPolicy` 404 [serwer].
20. `channels.create` z duplikatem daje 400 `error-duplicate-channel-name` z `details.channel_name` [serwer].
21. `settings.public?_id=A,B,C` zwraca dokładnie 3 [serwer].
22. Rate limiter (kod) [kod: settings/rate.ts:57-70, ApiClass.ts:430-470, 794]:
    - `API_Enable_Rate_Limiter` domyślnie true, 10 wywołań na 60000 ms;
    - klucz to `{IPAddr, route}`;
    - nagłówki `X-RateLimit-*`, a `Reset` w epoch ms;
    - 429 daje `{success:false,error}` bez `details`.
23. `users.logoutOtherClients` odpowiada `{token,tokenExpires,success}`. `token` to **bieżący** token wywołującego, a inne tokeny dostają 401 [serwer, własne konto].
24. Avatar, pliki i 2FA na web: wnioski autora (query `rc_uid/rc_token`, 2FA tylko w body loginu) pozostają aktualne po poprawce #1.

### Niesprawdzone przez weryfikatora (zostają z oznaczeniem autora)
- OAuth, SAML, CAS, LDAP, Apple (§3.8): kod i brak konfiguracji. E-mail 2FA, `totp-max-attempts`, maile resetu.
- 429 na żywo, serwer w podkatalogu, upload > 100 MB, `audio_url`/`video_url`, URL `/emoji-custom/`.
- Algorytm `supportedVersions` (§1.3), wartości z tabeli ustawień §1.4 (poza 3 kluczami), algorytm uprawnień (§7.3) i domyślne role, dyskusje (§6.5), wyszukiwanie (§6.6), członkowie i role (§7.2), `push.token`, `chat.getMessages`, `loginCode.redeem`.
- Tabela „od wersji” (§13).

### Sekrety w repo
Skan `docs/` i `test/fixtures/`: dopasowania do haseł z `.env`, haseł i tokenów kont testowych (`rest`, `v0102`), sekretów TOTP i kodów zapasowych, wzorców `rc_token=`, `X-Auth-Token:`, `otpauth://…secret=` oraz pól `authToken/token/password` z wartościami. **Brak trafień.** Tokeny w fixture mają wartość `<redacted>`/`<REDACTED>`. Host to `rc.example.test`, a nazwy tailnetu ani IP nie występują. Jedyne „password” to syntetyczny wektor testowy E2EE w `05-…md` („correct horse battery staple”).

### Dane weryfikatora na serwerze
Usunięte: użytkownicy `r-ver-u1..u3` i `r-ver-reg`, kanały `r-ver-c1`, `r-ver-pub`, `r-ver-bulk`, DM. **Zostały** trzy puste grupy prywatne `r-ver-g1`, `r-ver-g3`, `r-ver-g4`. Ich właściciele są już usunięci, a `groups.delete` z konta admina bez członkostwa daje 400. Usunięcie przez `rooms.delete` (admin) zablokowały uprawnienia sesji, więc decyzja należy do koordynatora. `r-ver-reg` przy rejestracji dodał wiadomość systemową `uj` w `general`.
