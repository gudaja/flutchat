# 03. Funkcje i parytet z oficjalnymi klientami: inwentaryzacja pod backlog

Wersje źródeł: serwer Rocket.Chat **9.1.2 CE** (żywy, docker na pc-test), kod serwera tag 9.1.2, klient mobilny React Native **4.80.0**, desktop Electron **4.20.0**, `@rocket.chat/message-parser` **0.33.1**. Stan na 2026-12-22.

Oznaczenia podstawy: **[serwer]** sprawdzone na żywym serwerze; **[kod: ścieżka]** odczytane ze źródeł (ścieżki względem repo `server/`, `mobile/`, `desktop/`); **[dok: url]** dokumentacja; **[niepotwierdzone]** wiedza ogólna, niesprawdzona tutaj.

Fixtures wiadomości: `test/fixtures/md/*.json` (81 plików, opis w `test/fixtures/md/README.md`).

---

## 1. Najważniejsze wnioski (TL;DR)

1. **Serwer testowy to CE bez licencji** [serwer: `GET /api/v1/licenses.info`]: `activeModules: []`, `hasValidLicense: false`, limity `privateApps.max=0`, `marketplaceApps.max=5`. Funkcje EE kończą się błędem `400 {"error":"This is an enterprise feature [error-action-not-allowed]","errorType":"error-action-not-allowed"}` (sprawdzone dla `chat.getMessageReadReceipts`, `sessions/list`, `experimental/rooms.setCategory`).
2. **Pole `md` (AST) jest na serwerze 9.1.2 wypełniane dla każdej zwykłej wiadomości z niepustym `msg`** [serwer], ale **brakuje go** w: wiadomościach systemowych (`t`), wiadomościach z samym plikiem (`msg: ""`), UiKit (`blocks`), wiadomościach E2EE, tekście załączników legacy (`attachments[].text` bez `md`), w załączniku przypięcia (`message_pinned`) i dyskusji. Patrz 4.3. Klient bez parsera Darta pokaże te treści jako czysty tekst; to akceptowalne do etapu 2, potem potrzebny port parsera.
3. **Renderer AST to rdzeń MVP**: 32 typy węzłów (4.2). Oficjalny mobile i web renderują wszystkie [kod: `mobile/app/containers/markdown`, `server/packages/gazzodown/src`].
4. **Pułapki AST zaobserwowane na żywo**: pojedyncze `\n` dzieli tekst na osobne `PARAGRAPH` (nie ma węzła miękkiego łamania); puste linie to `LINE_BREAK` z `value: null`; offsety `fallback` liczone są w **jednostkach UTF-16** (zgodne z `String` w Darcie); goły `rocket.chat` daje `src: "//rocket.chat"`; nieistniejący `@user` i `:emoji:` też są węzłami `MENTION_USER`/`EMOJI`. Rozstrzyga lista `mentions`/`channels` w wiadomości i zbiór emoji.
5. **Pliki są chronione** (`FileUpload_ProtectFiles=true`) [serwer]: `GET /file-upload/...` bez auth zwraca 403. Działają nagłówki `X-Auth-Token`/`X-User-Id`, ciasteczka `rc_uid`/`rc_token` oraz query `?rc_uid=&rc_token=` [serwer]. Na Flutter web nie zawsze da się ustawić nagłówki dla `<img>`, więc potrzebna jest strategia z query/ciastkiem.
6. **Domyślne awatary są SVG** (`image/svg+xml`) niezależnie od `?format=png` [serwer]. Potrzebny `flutter_svg` albo własne inicjały.
7. **Upload w 9.x**: `POST /api/v1/rooms.media/:rid` (multipart `file`), potem `POST /api/v1/rooms.mediaConfirm/:rid/:fileId`. `rooms.upload` zwraca **404** [serwer]. Opis obrazka trafia do `attachments[0].image_alt`, a nie do `description`; dla innych plików trafia do `description` + `descriptionMd` [serwer, kod: `server/apps/meteor/server/meteor-methods/messages/sendFileMessage.ts`].
8. **Push na telefony dla własnej aplikacji** wymaga **własnych kluczy FCM/APNs w ustawieniach serwera** (`Push_google_api_credentials`, `Push_apn_*`). Gateway obsługuje tylko oficjalne aplikacje. Limit 10 000 pushy/mies. dla Community dotyczy **pushy wysyłanych przez gateway** [dok: https://docs.rocket.chat/docs/push-notifications], a wysyłka natywna idzie bezpośrednio do FCM/APNs [kod: `server/apps/meteor/server/lib/notifications/push/push.ts:438-449`]. *Poprawka weryfikatora:* gateway jest używany tylko przy `Push_enable_gateway && Register_Server && Cloud_Service_Agree_PrivacyTerms` [kod: `server/apps/meteor/server/configuration/pushNotification.ts:11-13`]. Na niezarejestrowanym serwerze testowym (`Register_Server=false` [serwer]) gateway i tak nie działa, więc `Push_enable_gateway=false` nie jest tam potrzebne. Na serwerze zarejestrowanym trzeba go wyłączyć. Serwer nie ma Web Push/VAPID [kod: brak w `server/apps/meteor/server/lib/notifications/push`]. Web i desktop dostają powiadomienia tylko przy otwartym połączeniu DDP (`stream-notify-user` `<uid>/notification`) [serwer].
9. **Wideorozmowy na serwerze testowym nie działają**: `video-conference.capabilities` zwraca `400 no-videoconf-provider-app` [serwer]. Potrzebna aplikacja-provider (Jitsi/Pexip/BBB z marketplace). Natywne rozmowy (LiveKit) i VoIP są EE.
10. **E2EE jest funkcją CE, ale wyłączoną na serwerze** (`E2E_Enable=false`) [serwer], a zmiany ustawień globalnych są zabronione. Do testów E2EE potrzebna osobna decyzja.
11. **Nowe w 9.x względem starszej dokumentacji**: `rooms.history` z kursorami (`previous`/`next`/`aroundId`) [serwer], `rooms.banUser`/`unbanUser` i typy `user-banned`/`user-unbanned` [serwer], `rooms.saveDraft` [serwer], węzły `TABLE`, `SPOILER`, `SPOILER_BLOCK` i pole `fallback` [serwer], typ systemowy `uir`, wiadomości `abac-*`.
12. **Do codziennej pracy zespołu** (etapy 0–2) wystarczy: logowanie z 2FA, lista pokoi z nieprzeczytanymi, historia i realtime, pełny renderer AST, wysyłka/edycja/usuwanie, wątki, reakcje, pliki i obrazy, wzmianki z autouzupełnianiem, wyszukiwanie, powiadomienia, statusy, wiele serwerów (desktop). Omnichannel, administrację, VoIP, UiKit-modale i E2EE można odłożyć.

---

## 2. Licencje i ustawienia serwera testowego

### 2.1 Moduły licencyjne (EE) i co blokują

Pełna lista modułów: [kod: `server/packages/core-typings/src/license/LicenseModule.ts`]. Najważniejsze dla klienta:

| Moduł | Co blokuje (istotne dla klienta) | Podstawa |
|---|---|---|
| `message-read-receipt` | potwierdzenia odczytu, `chat.getMessageReadReceipts` | [serwer: 400 enterprise], [kod: `server/apps/meteor/ee/server/api/chat.ts`] |
| `device-management` | lista sesji/urządzeń `sessions/*` | [serwer: `sessions/list` 400] |
| `livechat-enterprise`, `omnichannel-mobile-enterprise` | omnichannel w oficjalnym mobile (bez licencji mobile go ukrywa), SLA, priorytety, on-hold, monitorzy | [kod: `mobile/app/lib/methods/enterpriseModules.ts`, `server/apps/meteor/ee/server/lib/omnichannel/index.ts`] |
| `canned-responses` | gotowe odpowiedzi | [kod: `server/apps/meteor/ee/server/lib/canned-responses/index.ts`], [serwer: 403 dla zwykłego użytkownika] |
| `push-privacy` | `Push_request_content_from_server` (push bez treści, klient pobiera ją przez `push.get`) | [kod: `server/apps/meteor/server/settings/push.ts:125-128` `enterprise: true, invalidValue: false`] |
| `videoconference-enterprise` | zakładka „Calls” (historia rozmów w pokoju) w web | [kod: `server/apps/meteor/client/hooks/roomActions/useCallsRoomAction.ts`] |
| `video-conference-native` | natywne rozmowy LiveKit | [kod: `server/apps/meteor/ee/server/lib/livekit`] |
| `teams-voip` | VoIP/media calls | [kod: `server/apps/meteor/ee/server/settings/voip.ts`] |
| `outlook-calendar` | import kalendarza Outlook | [kod: `server/apps/meteor/server/api/v1/calendar.ts:60`] |
| `unlimited-presence` | bez licencji presence jest wyłączane powyżej 200 połączeń | [kod: `server/ee/packages/presence/src/Presence.ts:17,188`] |
| `custom-roles` | własne role | [kod: `server/apps/meteor/ee/server/api/roles.ts`] |
| `federation`, `abac`, `auditing`, `engagement-dashboard`, `ldap-enterprise`, `saml-enterprise`, `oauth-enterprise` | administracja i federacja; klienta dotyczy pośrednio | [kod: `LicenseModule.ts`] |
| (bez modułu, gate po stronie UI) | własne kategorie w sidebarze. Web pokazuje upsell (`useIsEnterprise`). Preferencja `sidebarCategories` zapisuje się w CE, ale przypisanie pokoju `POST /api/experimental/rooms.setCategory` ma `licenseRequired: true` | [kod: `server/apps/meteor/client/sidebar/categories/hooks/useCategoryModals.tsx`, `server/apps/meteor/server/api/experimental/rooms.setCategory.ts`], [serwer: setPreferences 200, setCategory 400 enterprise] |

Uwaga: ścieżka eksperymentalna to `/api/experimental/rooms.setCategory`. Pod `/api/v1/experimental/...` jest 404 [serwer].

Klient powinien przy starcie pobrać `GET /api/v1/licenses.info` (wymaga zalogowania) i ukrywać funkcje EE. Odpowiedź [serwer, przycięte]:

```json
{"license":{"activeModules":[],"externalModules":[],
 "preventedActions":{"activeUsers":false,"guestUsers":false,"roomsPerGuest":false,"privateApps":true,"marketplaceApps":false,"monthlyActiveContacts":false},
 "limits":{"activeUsers":{"max":-1},"privateApps":{"max":0},"marketplaceApps":{"max":5}},
 "tags":[],"trial":false,"hasValidLicense":false},"success":true}
```

`GET /api/v1/licenses.isEnterprise` zwraca **404** w 9.1.2 [serwer]. Dawniej służył do tego samego, więc nie używać.

### 2.2 Ustawienia serwera testowego istotne dla funkcji [serwer: `GET /api/v1/settings/:id` jako admin]

| Ustawienie | Wartość | Wpływ na klienta |
|---|---|---|
| `Message_MaxAllowedSize` | 5000 | dłuższa wiadomość: `400 error-message-size-exceeded` |
| `Message_AllowEditing` / `_BlockEditInMinutes` | true / 0 | edycja bez limitu czasu |
| `Message_AllowDeleting` / `_BlockDeleteInMinutes` | true / 0 | usuwanie bez limitu |
| `Message_ShowDeletedStatus` | false | usunięta wiadomość znika (event `deleteMessage`), nie ma `t: "rm"` |
| `Message_KeepHistory` | false | brak historii edycji |
| `Message_AllowPinning` / `Message_AllowStarring` | true / true | |
| `Message_GroupingPeriod` | 300 (s) | grupowanie kolejnych wiadomości autora |
| `Message_TimeFormat` / `Message_DateFormat` | `LT` / `LL` | formaty moment.js, trzeba je zmapować na `intl` |
| `Message_QuoteChainLimit` | 2 | głębokość zagnieżdżania cytatów |
| `Message_AudioRecorderEnabled` / `Message_VideoRecorderEnabled` | true / true | |
| `Threads_enabled` / `Discussion_enabled` | true / true | |
| `Katex_Enabled` / `Katex_Dollar_Syntax` / `Katex_Parenthesis_Syntax` | true / **false** / true | `$x$` zostaje tekstem, działa `\(x\)` |
| `HexColorPreview_Enabled` | true | węzły `COLOR` |
| `Message_Code_highlight` | `javascript,css,markdown,dockerfile,json,go,rust,clean,bash,plaintext,powershell,scss,shell,yaml,vim` | lista języków podświetlanych w web |
| `Hide_System_Messages` | `[]` | (globalnie) ukrywane typy `t`; pokój może mieć własne `sysMes` |
| `FileUpload_Enabled` / `FileUpload_MaxFileSize` | true / 104857600 | |
| `FileUpload_MediaTypeBlackList` | `image/svg+xml` | |
| `FileUpload_ProtectFiles` | true | pliki wymagają auth |
| `FileUpload_Storage_Type` | GridFS | |
| `Message_Attachments_Thumbnails_Enabled` / `_Strip_Exif` | true / true | duże obrazy dostają miniaturę |
| `API_Embed` | true | podglądy linków (`urls[].meta`) |
| `Accounts_TwoFactorAuthentication_Enabled` / `_By_TOTP_Enabled` / `_By_Email_Enabled` | true / true / false | |
| `Accounts_RegistrationForm` | Public | rejestracja możliwa |
| `Accounts_AllowDeleteOwnAccount` | false | |
| `Accounts_Allow*Change` (avatar, realname, username, email, password, status message) | true | |
| `E2E_Enable` | **false** | E2EE nietestowalne bez zmiany globalnej |
| `Message_Read_Receipt_Enabled` | false | (i tak EE) |
| `VideoConf_Default_Provider` | `""` | brak providera |
| `AutoTranslate_Enabled` | false | |
| `Livechat_enabled` | false | omnichannel wyłączony |
| `Push_enable` | true; gateway włączony (`push.info`: `pushGatewayEnabled:true, defaultPushGateway:true`) | |
| `UI_Use_Real_Name` | false | wyświetlać `username` |
| `Unread_Count` / `Unread_Count_DM` | `user_and_group_mentions_only` / `all_messages` | semantyka licznika w kanałach |
| `Accounts_Default_User_Preferences_sidebarGroupByType` | true | |
| `Accounts_Default_User_Preferences_enableAutoAway` / `idleTimeLimit` | true / 300 | auto-away po 5 min |
| `DirectMesssage_maxUsers` | 8 | (literówka w nazwie jest oryginalna) maks. osób w grupowym DM |
| `Search.Provider` | `defaultProvider` | |
| `UserData_EnableDownload` | true | |
| `settings.oauth` | `{"services":[]}` | brak OAuth na serwerze testowym |
| `Apps` | `GET /api/apps/installed` → `{"apps":[]}` | brak aplikacji |

Niektóre ID zwracają `400 {"success":false}` (`Message_ShowEditedStatus`, `Jitsi_Enabled`, `Omnichannel_enabled`, `Apps_Framework_enabled`, `Federation_Matrix_enabled`, `Message_Attachments_GroupAttach`): w 9.1.2 takich ustawień nie ma [serwer].

---

## 3. Tabela funkcji (backlog)

Kolumny: **ID**; **Funkcja**; **M/W/D**: jest w oficjalnym kliencie Mobile / Web / Desktop (`M W D`, `-` = brak; desktop to powłoka na web, więc dziedziczy funkcje web); **API**; **Licencja/ustawienie**; **Tr.**: trudność S/M/L; **Zależności**; **Et.**: etap 0 fundament, 1 MVP, 2 codzienne użycie, 3 zaawansowane, 4 eksperckie, `—` = pominąć.

Endpointy REST mają prefiks `/api/v1/`, chyba że podano inaczej. „DDP” oznacza WebSocket `/websocket`. Jeśli nie zaznaczono inaczej, API pochodzi z [kod: `mobile/app/lib/services/restApi.ts`]. [serwer] przy API oznacza, że wywołanie zostało wykonane na żywo.

### 3.0 Fundament (przekrój)

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| F-01 | Klient REST (nagłówki `X-Auth-Token`, `X-User-Id`; obsługa `success:false`, `errorType`, 401→relogin, 429) | M W D | wszystkie. Uwaga: serwer testowy ma rate limiter wyłączony (`RC_RATE_LIMITER=false` w `.env`, `OVERWRITE_SETTING_API_Enable_Rate_Limiter`), więc 429 nie da się wywołać na nim; testować na mockach [kod: `docker/rocketchat/compose.yml:52-55`] | — | M | — | 0 |
| F-02 | Klient DDP: `connect`, `ping`/`pong`, `login {resume}`, `sub` z `{useCollection:false,args:[]}`, reconnect z resubskrypcją | M W D | `/websocket` [serwer] | — | L | F-01 | 0 |
| F-03 | Dekoder EJSON (`{"$date": ms}` w DDP, ISO-8601 w REST) | M W D | [serwer: fixtures `ddp-*`] | — | S | F-02 | 0 |
| F-04 | Ustawienia publiczne + nasłuch zmian | M W D | `GET settings.public?count=…&offset=…` (370 pozycji) [serwer] | — | S | F-01 | 0 |
| F-05 | Uprawnienia i role do bramkowania UI (edit/delete/pin/mention-all…) | M W D | `GET permissions.listAll` [serwer], `GET roles.list` [niepotwierdzone] | — | M | F-04 | 1 |
| F-06 | Lokalny cache (pokoje, subskrypcje, wiadomości) i delta-sync | M W D | `subscriptions.get?updatedSince=`, `rooms.get?updatedSince=` (zwracają `update`, `remove`) [serwer] | — | L | F-01 | 1 |
| F-07 | Wykrywanie wersji i licencji | M W D | `GET /api/info` (bez auth: `version`, `minimumClientVersions`, `supportedVersions` JWT) [serwer]; `licenses.info` [serwer] | — | S | F-01 | 0 |
| F-08 | Obsługa trybu offline (kolejka wysyłki, status temp/error) | M - - | lokalnie | — | M | F-06 | 2 |

### 3.1 Konto i serwery

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| KS-01 | Dodanie serwera (walidacja URL, `/api/info`, nazwa/logo workspace) | M - D | `GET /api/info` [serwer], `settings.public`, `assets` [niepotwierdzone] | — | S | F-07 | 0 |
| KS-02 | Logowanie loginem/e-mailem i hasłem | M W D | `POST login {user,password}` → `data.{authToken,userId,me}` [serwer] | `Accounts_ShowFormLogin=true` | S | F-01 | 0 |
| KS-03 | 2FA przy logowaniu (TOTP; e-mail wyłączony na serwerze) | M W D | `POST login {user,password,code}` po błędzie `totp-required`; `users.2fa.sendEmailCode` [kod: mobile] | `Accounts_TwoFactorAuthentication_*` | M | KS-02 | 1 |
| KS-04 | Utrzymanie sesji (bezpieczny magazyn tokenu, `resume` w DDP) | M W D | DDP `login {resume}` [serwer] | — | S | F-02 | 0 |
| KS-05 | Wylogowanie (tylko własny token) | M W D | `POST logout` (unieważnia tylko bieżący token) [serwer 200]; mobile: `users.removeOtherTokens` dla „wyloguj inne” | — | S | KS-02 | 1 |
| KS-06 | Wiele serwerów naraz (przełącznik, osobne sockety i tokeny, wspólny badge) | M - D | lokalnie | — | M | F-02 | 2 |
| KS-07 | Rejestracja konta | M W D | `POST users.register` | `Accounts_RegistrationForm` | S | KS-01 | 3 |
| KS-08 | Reset hasła | M W D | `POST users.forgotPassword {email}` | — | S | KS-01 | 2 |
| KS-09 | Linki zaproszeń (invite) | M W D | `POST validateInviteToken`, `POST useInviteToken`, `POST findOrCreateInvite` | — | S | KS-01, SYS-04 | 3 |
| KS-10 | OAuth / SAML / CAS (webview + `credentialToken`) | M W D | `GET settings.oauth` [serwer: pusta lista]; `POST loginCode.redeem {code(64)}` → `{loginToken,userId}` [kod: `server/apps/meteor/server/api/v1/loginCode.ts`] | serwer: brak providerów | L | KS-02 | 4 |
| KS-11 | Ustawienie username po OAuth | M W D | `users.getUsernameSuggestion` | — | S | KS-10 | 4 |
| KS-12 | Egzekwowanie „supported versions” (oficjalne klienty blokują stare serwery) | M - D | `/api/info.supportedVersions` (JWT RS256) [serwer] | — | S | F-07 | 3 (tylko ostrzeżenie) |
| KS-13 | Certyfikaty: self-signed / klienta (mTLS) | M - D | lokalnie [kod: `mobile/app/lib/methods/helpers/sslPinning.ts`, `desktop/src/systemCertificates.ts`] | — | M | F-01 | 4 |
| KS-14 | Osobiste tokeny dostępu | - W D | `users.generatePersonalAccessToken` itd. [kod: `server/apps/meteor/server/api/v1/users.ts`] | — | S | — | — |
| KS-15 | Zarządzanie urządzeniami/sesjami | - W D | `sessions/*` | EE `device-management` [serwer: 400] | M | — | — |
| KS-16 | Usunięcie własnego konta | M W D | `users.deleteOwnAccount` | `Accounts_AllowDeleteOwnAccount=false` | S | — | 4 |

### 3.2 Lista pokoi

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| RL-01 | Lista subskrypcji z nazwą, typem (`c`, `p`, `d`, `l`), ostatnią wiadomością | M W D | `subscriptions.get` + `rooms.get` (łączyć po `rid`; `room.lastMessage` zawiera `md`) [serwer] | — | M | F-06 | 1 |
| RL-02 | Aktualizacje w czasie rzeczywistym | M W D | DDP `stream-notify-user` `<uid>/subscriptions-changed` i `<uid>/rooms-changed`, args `["updated"\|"inserted"\|"removed", obj]` [serwer] | — | M | F-02 | 1 |
| RL-03 | Liczniki: `unread`, `userMentions`, `groupMentions`, `alert`, `tunread*` | M W D | pola subskrypcji [serwer] | `Unread_Count*` | S | RL-01 | 1 |
| RL-04 | Sortowanie (aktywność/alfabet) i grupowanie (typ, nieprzeczytane, ulubione) | M W D | preferencje `sidebarSortby` (`"activity"`/`"alphabetical"`), `sidebarGroupByType`, `sidebarShowUnread`, `sidebarShowFavorites`, `sidebarViewMode` przez `users.setPreferences` [kod: `accounts.ts:583`, `rest-typings/src/v1/users/UsersSetPreferenceParamsPOST.ts:34-47`] | domyślne z `Accounts_Default_User_Preferences_*` | S | PRF-04 | 2 |
| RL-05 | Ulubione | M W D | `POST rooms.favorite {roomId,favorite}` | — | S | RL-01 | 2 |
| RL-06 | Ukryj pokój / otwórz ponownie | M W D | `POST rooms.hide`, `POST rooms.open` [kod: `server/apps/meteor/server/api/v1/rooms.ts`] | — | S | RL-01 | 3 |
| RL-07 | Oznacz jako przeczytany / nieprzeczytany | M W D | `POST subscriptions.read {rid}`, `POST subscriptions.unread {roomId}` lub `{firstUnreadMessage:{_id}}` [kod: `server/packages/rest-typings/src/v1/subscriptionsEndpoints.ts`] | — | S | RL-01 | 1 |
| RL-08 | Filtr/szukajka po nazwie na liście | M W D | lokalnie | — | S | RL-01 | 1 |
| RL-09 | Nowy DM i grupowy DM | M W D | `POST im.create {username}` lub `{usernames:"a,b"}` | `DirectMesssage_maxUsers=8` | S | SRCH-02 | 1 |
| RL-10 | Utworzenie kanału/grupy (prywatny, read-only, broadcast, encrypted) | M W D | `POST channels.create` / `groups.create {name, members[], readOnly, extraData{broadcast,encrypted}}` [serwer: name+members] | uprawnienia `create-c`/`create-p` | S | F-05 | 2 |
| RL-11 | Podgląd pokoju bez członkostwa + dołączenie | M W D | `rooms.history` działa dla `c` z `preview-c-room` [kod]; `POST channels.join {roomId}` [serwer] | — | S | MSG-01 | 2 |
| RL-12 | Awatary pokoi i użytkowników | M W D | `GET /avatar/<username>`, `GET /avatar/room/<rid>` (domyślnie SVG) [serwer] | — | S | F-01 | 1 |
| RL-13 | Status obecności przy DM | M W D | `GET users.presence` [serwer], DDP presence [niepotwierdzone nazwa strumienia] | limit 200 połączeń bez licencji | M | F-02 | 2 |
| RL-14 | Własne kategorie | M W D | `users.setPreferences {data:{sidebarCategories:[{_id,name,showUnreads?,keepUnreadsOnTop?}]}}` [serwer 200]; `POST /api/experimental/rooms.setCategory {roomIds,category}` [serwer: 400 EE] | EE (de facto) | M | RL-04 | — |
| RL-15 | Zaproszenia do pokoju (status `invited`, akceptuj/odrzuć) | M W D | `POST rooms.invite` [kod: mobile `replyRoomInvite`] | federacja | M | — | 4 |
| RL-16 | Widok „Home”/„Inbox” web, banery | - W D | `GET banners?platform=web` [serwer: pusta] | — | S | — | — |

### 3.3 Wiadomości

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| MSG-01 | Historia z paginacją | M W D | `GET rooms.history?roomId&count&previous|next|aroundId&showThreadMessages&lastSeen` → `{messages (od najnowszej), cursor:{next,previous}, unreadNotLoaded}`; kursory to ms jako string [serwer]. **Weryfikacja:** `showThreadMessages` ma domyślnie `true`, więc odpowiedzi w wątku **bez** `tshow` są w wyniku (inaczej niż w `channels.history`) [serwer, kod: `server/apps/meteor/server/api/v1/rooms.ts:1794`]. Dla listy głównej trzeba przekazać `showThreadMessages=false` albo filtrować po `tmid`. Domyślne `count=20`. Podanie więcej niż jednego z `next`/`previous`/`aroundId` daje 400 `error-cursor-conflict`, a nieznany `aroundId` daje 404. Limit 20 żądań/10 s [kod: `rooms.ts:1788-1802`]. Alternatywnie `channels/groups/im.history?roomId&count&latest&oldest` [serwer] | — | M | F-06 | 1 |
| MSG-02 | Nowe/zmienione wiadomości na żywo | M W D | DDP `stream-room-messages` `[rid, {useCollection:false,args:[]}]`; każda zmiana (reakcja, edycja) przychodzi jako **cała wiadomość** [serwer: fixture `ddp-stream-room-messages-reaction`] | — | M | F-02 | 1 |
| MSG-03 | Wysyłka tekstu (optymistyczna, z własnym `_id`) | M W D | `POST chat.sendMessage {message:{_id?,rid,msg,tmid?,tshow?}}` [serwer] | `Message_MaxAllowedSize` | S | MSG-02 | 1 |
| MSG-04 | Renderer AST `md` (rozdz. 4.2), z linkami, wzmiankami, emoji, kodem | M W D | pole `md` | Katex/Color wg ustawień | L | — | 1 (podzbiór), 2 (komplet) |
| MSG-05 | Parser markdown w Darcie (gdy brak `md`) | M W D | — (port `packages/message-parser/src/grammar.pegjs`, 971 linii PEG) | — | L | MSG-04 | 3 |
| MSG-06 | Grupowanie, separatory dni, separator „nowe wiadomości” (`ls` w subskrypcji) | M W D | `Message_GroupingPeriod` | — | S | MSG-01 | 1 |
| MSG-07 | Edycja | M W D | `POST chat.update {roomId,msgId,text}` → `editedAt`, `editedBy` [serwer] | `Message_AllowEditing*`, uprawnienie `edit-message` | S | MSG-03 | 1 |
| MSG-08 | Usuwanie | M W D | `POST chat.delete {roomId,msgId}` [serwer]; DDP `stream-notify-room` `<rid>/deleteMessage` args `[{_id}]` [serwer]; `<rid>/deleteMessageBulk` [niepotwierdzone kształt] | `Message_AllowDeleting*` | S | MSG-02 | 1 |
| MSG-09 | Reakcje (dodaj/usuń, lista kto) | M W D | `POST chat.react {messageId,emoji:":x:",shouldReact}` [serwer]; `reactions: {":thumbsup:":{usernames:[…]}}` | — | S | CMP-03 | 2 |
| MSG-10 | Przypinanie i lista przypiętych | M W D | `POST chat.pinMessage {messageId}` (tworzy wiadomość `t:"message_pinned"`) [serwer]; `chat.unPinMessage`; `GET chat.getPinnedMessages?roomId` [serwer] | `Message_AllowPinning` | S | MSG-04 | 2 |
| MSG-11 | Gwiazdki i lista | M W D | `POST chat.starMessage {messageId}` [serwer], `chat.unStarMessage`; `GET chat.getStarredMessages?roomId` [serwer] | `Message_AllowStarring` | S | — | 2 |
| MSG-12 | Cytowanie i przekazywanie (forward) | M W D | wysłać `msg = "[ ](<permalink>)\n<tekst>"`; serwer dokleja `attachments[]` z `message_link`, `text`, `md` [serwer: `quote-permalink`], [kod: `mobile/app/views/ForwardMessageView/index.tsx:44`] | `Message_QuoteChainLimit=2` | M | MSG-13 | 2 |
| MSG-13 | Permalink (kopiuj) i skok do wiadomości | M W D | `<site>/<channel|group|direct>/<name lub rid>?msg=<id>` [kod: `mobile/app/lib/methods/getPermalinks.ts`]; skok: `rooms.history?aroundId=` [serwer] | — | M | MSG-01 | 2 |
| MSG-14 | Oznacz jako nieprzeczytane od tej wiadomości | M W D | `POST subscriptions.unread {firstUnreadMessage:{_id}}` | — | S | RL-07 | 3 |
| MSG-15 | Zgłoś wiadomość | M W D | `POST chat.reportMessage {messageId,description}` | — | S | — | 3 |
| MSG-16 | Potwierdzenia odczytu | M W D | `GET chat.getMessageReadReceipts?messageId` | EE [serwer: 400] | S | — | — |
| MSG-17 | Ignorowanie użytkownika w pokoju | M W D | `GET chat.ignoreUser?rid&userId&ignore=true` (to GET; bez `rid` daje 400 `must have required property 'rid'`) [serwer] | — | S | — | 3 |
| MSG-18 | „X pisze…” | M W D | wysyłka: DDP method `stream-notify-room` params `["<rid>/user-activity","<username>",["user-typing"],{}]`; odbiór: sub `stream-notify-room` `<rid>/user-activity`, args `[username, ["user-typing"], {}]` [serwer] | — | S | F-02 | 2 |
| MSG-19 | Wiadomości systemowe (tekst z i18n) | M W D | pole `t` (rozdz. 4.5) | `Hide_System_Messages`, `room.sysMes` | M | I18N-01 | 1 |
| MSG-20 | Podglądy linków (OpenGraph) | M W D | `urls[].meta` (`ogTitle`, `ogImage`, `pageTitle`, `description`, `twitter*`…) [serwer: `url-preview`] | `API_Embed` | M | MSG-04 | 2 |
| MSG-21 | Znacznik „edytowano” | M W D | `editedAt`, `editedBy` [serwer] | — | S | — | 1 |
| MSG-22 | Pokoje broadcast (odpowiedź tylko przez „reply”), read-only, archiwalne, wyciszony użytkownik: stany kompozytora | M W D | `room.ro`, `room.broadcast`, `room.archived`, `room.muted[]`; web: `ComposerReadOnly`, `ComposerArchived`, `ComposerBlocked` [kod: `server/apps/meteor/client/views/room/composer`] | — | M | F-05 | 2 |
| MSG-23 | Automatyczne tłumaczenie | M W D | `autotranslate.getSupportedLanguages`, `autotranslate.saveSettings`, `autotranslate.translateMessage` | `AutoTranslate_Enabled=false` [serwer: 400 „AutoTranslate is disabled.”] | M | — | — |
| MSG-24 | Udostępnianie lokalizacji | - W D | `message.location` [kod: `server/apps/meteor/client/views/room/ShareLocation`] | — | M | — | — |
| MSG-25 | Status wysyłki (temp/error, ponów, usuń lokalnie) | M - - | lokalnie [kod: `mobile/CONTEXT.md`] | — | S | MSG-03 | 1 |
| MSG-26 | Odpowiedź w DM (z wiadomości kanału) | M W D | `im.create` + cytat | — | S | MSG-12 | 3 |

### 3.4 Kompozytor

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| CMP-01 | Pole wieloliniowe; Enter wysyła / Shift+Enter nowa linia (desktop/web) | M W D | pref. `sendOnEnter`: `"normal"` (domyślnie) / `"alternative"` / `"desktop"` [kod: `server/apps/meteor/server/settings/accounts.ts:631-643`] | — | S | MSG-03 | 1 |
| CMP-02 | Autouzupełnianie `@user` | M W D | `GET users.autocomplete?selector={"term":"…"}` [kod: mobile], `spotlight` [serwer] | — | M | — | 2 |
| CMP-03 | Picker emoji, `:shortcode:`, emoji własne serwera | M W D | `GET emoji-custom.list` → `{emojis:{update:[],remove:[]}}` [serwer]; obraz `/emoji-custom/<name>.<ext>` [niepotwierdzone] | — | M | — | 2 |
| CMP-04 | Autouzupełnianie `#kanał` | M W D | `GET spotlight?query=%23flut` zwraca `{users:[], rooms:[{_id,fname,name,t}]}` [serwer]; `GET rooms.autocomplete.channelAndPrivate?selector={"name":"…"}` → `{items:[]}` [serwer] | — | S | — | 2 |
| CMP-05 | Szkice (draft) per pokój/wątek | M W D | `POST rooms.saveDraft {rid, draft, tmid?}` (zapis w subskrypcji, emituje subscriptions-changed) [serwer 200, kod: `rooms.ts:448`] | limit `Message_MaxAllowedSize` | S | RL-02 | 2 |
| CMP-06 | Pasek formatowania (B/I/S/kod/link) | - W D | lokalnie (`wrapSelection`) [kod: `server/apps/meteor/client/views/room/composer/messageBox/wrapSelection.ts`] | — | S | — | 3 |
| CMP-07 | Strzałka w górę edytuje ostatnią własną wiadomość | - W D | lokalnie [kod: `useComposerHistory.ts`] | — | S | MSG-07 | 3 |
| CMP-08 | Wklejanie/przeciąganie plików i obrazów | - W D (M: wybór) | → MED-01 | — | M | MED-01 | 2 |
| CMP-09 | Baner „odpowiadasz w wątku / cytujesz / edytujesz” | M W D | lokalnie | — | S | THR-03 | 2 |
| CMP-10 | Komendy slash (lista, podpowiedzi, wykonanie, preview) | M W D | `GET commands.list?count=100` (28 komend) [serwer]; `POST commands.run {command,params,roomId,tmid?,triggerId?}` [serwer: `shrug`, `me`]; `commands.preview` | — | M | CMP-02 | 3 |

### 3.5 Media i pliki

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| MED-01 | Upload pliku z opisem (i w wątku) | M W D | `POST rooms.media/:rid` multipart `file` (+`content` JSON dla E2EE) → `{file:{_id,url}}`; `POST rooms.mediaConfirm/:rid/:fileId {msg?, description?, tmid?, fileName?}` → `{message}` [serwer]; niepotwierdzony upload wygasa po 24 h [dok: https://docs.rocket.chat/apidocs/upload-file-to-a-room]; `rooms.upload` → 404 [serwer] | `FileUpload_*` | M | F-01 | 2 |
| MED-02 | Wyświetlanie obrazów: blurhash-like `image_preview` (base64 JPEG), wymiary, miniatury | M W D | `attachments[].image_url` (względny), `image_dimensions`, `image_preview` [serwer: `att-image`] | `FileUpload_ProtectFiles` | M | F-01 | 2 |
| MED-03 | Podgląd pełnoekranowy, zoom, galeria obrazów pokoju | M W D | `GET rooms.images?roomId` [serwer] | — | M | MED-02 | 2 |
| MED-04 | Odtwarzacz audio (ogg/opus, mp3) | M W D | `audio_url`, `audio_type` [serwer: `att-audio-*`] | — | M | MED-02 | 2 |
| MED-05 | Odtwarzacz wideo | M W D | `video_url`, `video_type` [serwer: `att-video`] | — | M | — | 3 |
| MED-06 | Pobieranie/zapis pliku, otwieranie w systemie | M W D | `title_link` + `?download` [serwer 200] | — | S | — | 2 |
| MED-07 | Nagrywanie wiadomości głosowej | M W D | → MED-01 | `Message_AudioRecorderEnabled` | M | MED-01 | 3 |
| MED-08 | Nagrywanie wideo | - W D | → MED-01 | `Message_VideoRecorderEnabled` | M | MED-01 | 4 |
| MED-09 | Lista plików pokoju | M W D | `GET channels.files|groups.files|im.files?roomId` [serwer] | — | S | — | 3 |
| MED-10 | Aparat i galeria (mobile), wybór plików (desktop) | M W D | lokalnie | — | S | MED-01 | 2 |
| MED-11 | Auto-pobieranie mediów wg sieci | M - - | lokalnie [kod: `mobile/app/views/MediaAutoDownloadView`] | — | S | — | 4 |
| MED-12 | Podgląd PDF / dokumentów | - - D | [kod: `desktop/src/documentViewerWindow`] | — | M | — | — |

### 3.6 Wątki

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| THR-01 | Podsumowanie wątku pod wiadomością (liczba odpowiedzi, ostatnia, uczestnicy) | M W D | `tcount`, `tlm`, `replies[]` [serwer: `thread-root`] | `Threads_enabled` | S | MSG-04 | 2 |
| THR-02 | Widok wątku (historia + realtime) | M W D | `GET chat.getThreadMessages?tmid&count&offset&aroundId?` [kod: `rest-typings/src/v1/chat.ts:732`]; realtime przez `stream-room-messages` pokoju: odpowiedź przychodzi z `tmid`, a zaraz po niej rodzic z nowym `tcount`/`tlm` [serwer: weryfikacja DDP] | — | M | MSG-02 | 2 |
| THR-03 | Odpowiedź w wątku, opcja „wyślij też na kanał” | M W D | `chat.sendMessage {…,tmid,tshow:true}` [serwer]; odpowiedzi bez `tshow` nie występują w `channels.history` [serwer] | — | S | THR-02 | 2 |
| THR-04 | Lista wątków pokoju (wszystkie / obserwowane / nieprzeczytane) | M W D | `GET chat.getThreadsList?rid&type=following|unread&count&offset` [serwer, kod: `chat.ts:255`]; `chat.syncThreadsList` | — | S | — | 2 |
| THR-05 | Obserwuj / przestań obserwować | M W D | `POST chat.followMessage {mid}`, `chat.unfollowMessage` | — | S | — | 3 |
| THR-06 | Nieprzeczytane wątki (`tunread`, `tunreadUser`, `tunreadGroup`) i oznaczanie | M W D | subskrypcja; `POST chat.readThread` / DDP `readThreads` | — | M | RL-03 | 3 |

### 3.7 Dyskusje

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| DSC-01 | Render wiadomości `discussion-created` (nazwa, licznik, ostatnia aktywność, wejście) | M W D | `t:"discussion-created"`, `drid`, `dcount`, `dlm`, załącznik z `message_link` [serwer] | `Discussion_enabled` | S | MSG-19 | 2 |
| DSC-02 | Utworzenie dyskusji (z wiadomości lub nowej) | M W D | `POST rooms.createDiscussion {prid,t_name,pmid?,reply?,users?,encrypted?}` → `{discussion:{_id,…}}` [serwer] | — | S | — | 3 |
| DSC-03 | Lista dyskusji pokoju | M W D | `GET chat.getDiscussions?roomId` [serwer] / `rooms.getDiscussions` | — | S | — | 3 |
| DSC-04 | Pokój-dyskusja (`prid`) w liście i nagłówku z linkiem do rodzica | M W D | `room.prid` | — | S | RL-01 | 3 |

### 3.8 Zespoły (Teams)

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| TEAM-01 | Rozpoznanie pokoju zespołu (`teamMain`, `teamId`), ikona | M W D | pola pokoju; `GET teams.info?teamName|teamId` [serwer] | — | S | RL-01 | 3 |
| TEAM-02 | Kanały zespołu (lista, dołącz, autoJoin) | M W D | `GET teams.listRooms?teamId`, `teams.listRoomsOfUser`, `POST teams.addRooms {teamName,rooms[]}` [serwer], `teams.removeRoom` [serwer], `teams.updateRoom` | — | M | TEAM-01 | 3 |
| TEAM-03 | Członkowie zespołu | M W D | `GET teams.members`, `POST teams.addMembers {teamName,members:[{userId,roles}]}` [serwer], `teams.removeMember` [serwer], `teams.leave` [serwer] | — | S | — | 3 |
| TEAM-04 | Tworzenie zespołu | M W D | `POST teams.create {name,type:0|1,members[]}` [serwer] | — | S | — | 3 |
| TEAM-05 | Konwersja kanał↔zespół, usunięcie zespołu | M W D | `POST channels.convertToTeam {channelId \| channelName}` [serwer: walidacja 400], `teams.convertToChannel`, `teams.delete` | — | S | — | 4 |
| TEAM-06 | Moje zespoły | M W D | `GET users.listTeams?userId` [serwer], `teams.list` [serwer] | — | S | — | 3 |

### 3.9 Wyszukiwanie

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| SRCH-01 | Szukaj w pokoju | M W D | `GET chat.search?roomId&searchText&count&offset` [serwer] | `Search.Provider=defaultProvider` | S | MSG-04 | 2 |
| SRCH-02 | Szybkie wyszukiwanie użytkowników i pokoi | M W D | `GET spotlight?query` → `{users:[…,outside], rooms:[…]}` [serwer] | — | S | — | 1 |
| SRCH-03 | Katalog (kanały, użytkownicy, zespoły) | M W D | `GET directory?type=channels|users|teams&text&sort&count` [serwer] | `Accounts_Directory_DefaultView` | S | — | 2 |
| SRCH-04 | Moje wzmianki w pokoju | M W D | `GET chat.getMentionedMessages?roomId` [serwer] | — | S | — | 3 |
| SRCH-05 | Operatory wyszukiwania (`from:`, `has:`, `is:`, `before:`…) | - W D | provider serwera | — | S | SRCH-01 | 4 [niepotwierdzone składnia] |
| SRCH-06 | Lokalny indeks wiadomości E2EE | - - D | [kod: `desktop/src/e2eeSearch`, SQLite FTS] | — | L | E2E | — |

### 3.10 Powiadomienia

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| NOT-01 | Powiadomienie w aplikacji (baner przy aktywnej sesji) | M W D | DDP `stream-notify-user` `<uid>/notification`, args `[{title,text,payload:{_id,rid,sender,type,message:{msg},name}}]`, bez `md` [serwer: `ddp-notify-user-notification`] | — | S | F-02 | 2 |
| NOT-02 | Natywne powiadomienia systemowe (Windows, Linux, macOS, web Notification API) z kliknięciem → pokój | M W D | jak NOT-01 | prefs `desktopNotifications` | M | NOT-01 | 2 |
| NOT-03 | Szybka odpowiedź z powiadomienia | M - D | `chat.sendMessage` [kod: `desktop/src/notifications`] | — | M | NOT-02 | 4 |
| NOT-04 | Push na Android/iOS | M - - | `POST push.token {id?, type:"gcm"|"apn", value, appName, voipToken?}` [kod: `server/apps/meteor/server/api/v1/push.ts:63`]; payload `data.ejson = EJSON(payload)` z `rid`, `sender`, `type`, `messageId`, `host` [kod: `.../lib/notifications/push/fcm.ts:113`]; `GET push.get?id=<msgId>` [kod] | gateway tylko dla oficjalnych aplikacji; własna aplikacja = `Push_google_api_credentials` / `Push_apn_*` (+ `Push_enable_gateway=false` tylko na serwerze zarejestrowanym) [dok, kod]; limit 10 000/mies. dotyczy tylko pushy przez gateway [dok]. `push.token` z tym samym `id` nadpisuje poprzedni token, także innego typu [serwer] | L | F-01 | 3 |
| NOT-05 | Preferencje powiadomień per pokój | M W D | `POST rooms.saveNotification {roomId, notifications:{disableNotifications, muteGroupMentions, hideUnreadStatus, desktopNotifications, audioNotificationValue, mobilePushNotifications, emailNotifications}}`, wartości to **stringi** (`"0"/"1"`, `"all"/"mentions"/"nothing"/"default"`) [kod: `rest-typings/src/v1/rooms.ts:502`] | — | M | — | 3 |
| NOT-06 | Globalne preferencje powiadomień i dźwięków | M W D | `users.getPreferences`/`users.setPreferences {data:{…}}` [serwer]; `GET custom-sounds.list` → `{sounds:[],count,offset,total}` [serwer] | — | M | PRF-04 | 3 |
| NOT-07 | Diagnostyka push | M W D | `GET push.info` [serwer], `POST push.test` | — | S | NOT-04 | 4 |
| NOT-08 | Web push przy zamkniętej karcie | - - - | brak w serwerze (`webpush` istnieje tylko jako pole FCM) [kod] | — | — | — | — |

### 3.11 Profil i ustawienia użytkownika

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| PRF-01 | Status (online/away/busy/offline) i opis statusu | M W D | `POST users.setStatus {status, message?}` [kod: `rest-typings/src/v1/users.ts:337`]; własne statusy `GET custom-user-status.list` [serwer: pusta] | `Accounts_AllowUserStatusMessageChange` | S | — | 2 |
| PRF-02 | Auto-away po bezczynności | M W D | DDP `UserPresence:away` / `UserPresence:online` [kod: mobile]; desktop wykrywa idle w OS [kod: `desktop/src/userPresence`] | `idleTimeLimit=300` | M | F-02 | 3 |
| PRF-03 | Edycja profilu (imię, username, e-mail, hasło) | M W D | `POST users.updateOwnBasicInfo {data:{name?,username?,email?,currentPassword?(sha256 hex),newPassword?}}`: `currentPassword` trafia jako kod 2FA metody `password` i jest porównywany jako SHA-256 hex hasła; `newPassword` jest jawny [kod: `server/apps/meteor/server/api/v1/users.ts:208-224`, `server/lib/2fa/code/PasswordCheckFallback.ts:25`] | `Accounts_Allow*Change` | M | — | 3 |
| PRF-04 | Preferencje (motyw, język, sortowanie, wiadomości systemowe) | M W D | `GET/POST users.getPreferences/setPreferences` [serwer] | — | M | — | 2 |
| PRF-05 | Awatar: upload, URL, reset | M W D | `POST users.setAvatar` (multipart `image` lub `{avatarUrl}`), `POST users.resetAvatar`, `users.getAvatarSuggestion` | `Accounts_AllowUserAvatarChange` | S | — | 3 |
| PRF-06 | Motyw jasny/ciemny/systemowy/wysoki kontrast | M W D | lokalnie + pref `themeAppearence` (literówka oryginalna; domyślnie `"auto"`, dalej `"light"`, `"dark"`, …) [kod: `accounts.ts:533`, `core-typings/src/themes.ts`] | — | S | — | 1 |
| PRF-07 | Zarządzanie 2FA (TOTP włącz/wyłącz, kody zapasowe) | - W D | `users.enableTotp`, `users.validateTotp`, `users.disableTotp`, `users.regenerateTotpCodes` [kod: `users.ts`] | — | M | — | 4 |
| PRF-08 | Blokada ekranu PIN/biometria | M - - | lokalnie; serwer `Force_Screen_Lock*` [niepotwierdzone] | — | M | — | 4 |
| PRF-09 | Pobranie danych użytkownika | - W D | `GET users.requestDataDownload` (POST daje 404) [serwer, kod: `users.ts:1692`] | `UserData_EnableDownload=true` | S | — | — |

### 3.12 Administracja pokoju i workspace

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| ADM-01 | Info o pokoju (temat, opis, ogłoszenie, członkowie, pliki) | M W D | `GET rooms.info?roomId`, `channels.info?roomName` [serwer] | — | S | — | 2 |
| ADM-02 | Edycja ustawień pokoju | M W D | `POST rooms.saveRoomSettings {rid, roomName?, roomTopic?, roomAnnouncement?, roomDescription?, readOnly?, reactWhenReadOnly?, roomType?:"c"|"p", encrypted?, …}` [serwer: readOnly, reactWhenReadOnly, roomType]; `channels.setTopic/setDescription/setAnnouncement`, `channels.rename` [serwer] | uprawnienia `edit-room` | M | F-05 | 3 |
| ADM-03 | Członkowie i role w pokoju | M W D | `GET channels.members|groups.members?roomId`, `rooms.membersOrderedByRole` [kod]; `GET channels.roles`; `POST channels.addModerator|removeModerator|addOwner|addLeader {roomId,userId}` [serwer: moderator] | — | M | — | 3 |
| ADM-04 | Zaproś / usuń z pokoju | M W D | `POST channels.invite|groups.invite {roomId,userId}`, `channels.kick {roomId,userId}` [serwer] | — | S | — | 3 |
| ADM-05 | Wycisz / odcisz | M W D | `POST rooms.muteUser|unmuteUser {roomId,userId}` [serwer] | — | S | — | 4 |
| ADM-06 | Ban / unban (nowe w 9.x) | - W D | `POST rooms.banUser|unbanUser {roomId,userId}`, `GET rooms.bannedUsers` [serwer] | — | S | — | 4 |
| ADM-07 | Archiwizacja | M W D | `POST rooms.changeArchivationState {rid, action:"archive"|"unarchive"}` [serwer]; `groups.archive` dla właściciela działa, ale `groups.unarchive` zwraca **403** (uprawnienie `unarchive-room` ma domyślnie tylko admin) [serwer] | uprawnienia | S | — | 4 |
| ADM-08 | Usuń pokój, wyczyść historię, eksport | M W D | `rooms.delete`, `rooms.cleanHistory`, `rooms.export` [kod: `rooms.ts`] | — | M | — | — |
| ADM-09 | Opuść pokój | M W D | `POST channels.leave|groups.leave {roomId}` [serwer], `rooms.leave` | ostatni właściciel nie może wyjść | S | — | 2 |
| ADM-10 | Blokowanie użytkownika w DM | M W D | DDP `blockUser`/`unblockUser` [kod: mobile], `im.blockUser` [kod] | — | S | — | 4 |
| ADM-11 | Zgłoszenie użytkownika | M W D | `POST moderation.reportUser {userId,description}` | — | S | — | 4 |
| ADM-12 | Panel administracyjny workspace (użytkownicy, ustawienia, uprawnienia, integracje, aplikacje) | M(webview) W D | dziesiątki endpointów; dla zwykłego użytkownika 403 [serwer: `integrations.list`, `statistics`] | admin | L | — | — (link do web) |

### 3.13 Omnichannel (agent)

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| OMNI-01 | Status agenta, kolejka zapytań, przejęcie czatu | M W D | `POST livechat/agent.status` (GET → 404; POST dla nie-agenta → 403) [serwer], `GET livechat/inquiries.queuedForUser` [serwer: 403 dla nie-agenta], `livechat/inquiries.take` [niepotwierdzone] | `Livechat_enabled=false`; mobile: tylko z licencją | L | — | — |
| OMNI-02 | Zamknięcie, przekazanie, powrót do kolejki, wstrzymanie | M W D | `livechat/room.closeByUser`, `livechat/room.forward`, `livechat/inquiries.returnAsInquiry`, `livechat/room.onHold` (EE) | jw. | M | OMNI-01 | — |
| OMNI-03 | Info o odwiedzającym, edycja (tagi, dział, pola własne) | M W D | `livechat/visitors.info`, `livechat/room.saveInfo`, `livechat/tags`, `livechat/department`, `livechat/custom-fields` | jw. | M | — | — |
| OMNI-04 | Gotowe odpowiedzi | M W D | `GET canned-responses` [serwer: 403] | EE | M | — | — |

### 3.14 E2EE

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| E2E-01 | Generacja i zapis klucza użytkownika, hasło (fraza) | M W D | `POST e2e.setUserPublicAndPrivateKeys`, `GET e2e.fetchMyKeys` [serwer: `{success:true}` bez kluczy] [kod: `server/apps/meteor/server/api/v1/e2e.ts`] | `E2E_Enable=false` na serwerze | L | — | 4 |
| E2E-02 | Klucze pokoju, rozdawanie kluczy, reset | M W D | `e2e.setRoomKeyID`, `e2e.getUsersOfRoomWithoutKey`, `e2e.updateGroupKey`, `e2e.provideUsersSuggestedGroupKeys`, `e2e.accept/rejectSuggestedGroupKey`, `e2e.fetchUsersWaitingForGroupKey`, `e2e.resetRoomKey`, `e2e.requestSubscriptionKeys`; `users.resetE2EKey` | jw. | L | E2E-01 | 4 |
| E2E-03 | Szyfrowanie/deszyfrowanie wiadomości (`t:"e2e"`, `content:{algorithm:"rc.v2.aes-sha2",ciphertext,iv,kid}`; v1 bez iv/kid) | M W D | `chat.sendMessage {message:{t:"e2e", content, e2eMentions}}` [kod: `core-typings/src/IMessage/IMessage.ts`] | jw. | L | E2E-02, MSG-05 | 4 |
| E2E-04 | Szyfrowane pliki | M W D | `rooms.media` z `content`; `attachments[].encryption {iv,key}`, `hashes.sha256` [kod] | `E2E_Enable_Encrypt_Files` | L | E2E-03 | 4 |
| E2E-05 | Włącz/wyłącz E2EE w pokoju | M W D | `rooms.saveRoomSettings {encrypted}`; wiadomości `room_e2e_enabled`/`disabled` [kod] | jw. | S | E2E-02 | 4 |

### 3.15 Rozmowy audio/wideo

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| CALL-01 | Wideokonferencja przez aplikację-providera (Jitsi/Pexip/BBB): start, dołącz, anuluj, render `t:"videoconf"` z blokiem `video_conf` | M W D | `GET video-conference.capabilities` [serwer: `400 no-videoconf-provider-app`], `GET video-conference.providers` [serwer: `[]`], `POST video-conference.start {roomId,allowRinging?}` [serwer: 400], `video-conference.join`, `video-conference.cancel`, `video-conference.info` | wymaga aplikacji z marketplace (CE: maks. 5) | M | UIK-01, SYS-04 | 4 |
| CALL-02 | Dzwonienie w DM (ringing, CallKit/ConnectionService) | M W D | strumień `video-conference` [niepotwierdzone] | część EE (`videoconference-enterprise`) | L | CALL-01 | — |
| CALL-03 | Natywne rozmowy (LiveKit), VoIP, historia połączeń | M W D | `media-calls.*`, `call-history.list` [serwer: puste 200] | EE `video-conference-native`, `teams-voip` | L | — | — |
| CALL-04 | Udostępnianie ekranu, okno rozmowy | - - D | [kod: `desktop/src/screenSharing`, `desktop/src/videoCallWindow`] | — | L | CALL-01 | — |

### 3.16 UiKit i aplikacje

| ID | Funkcja | M/W/D | API | Licencja/ust. | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|---|
| UIK-01 | Render bloków w wiadomości: `section`, `divider`, `context`, `actions` (button, static_select, overflow, datepicker), `image`, `preview`, `video_conf` | M W D | `message.blocks[]` [serwer: `uikit-blocks`]; typy w 4.6 | — | M | MSG-04 | 3 |
| UIK-02 | Interakcje (klik przycisku, wybór) | M W D | `POST /api/apps/ui.interaction/:appId {type:"blockAction", actionId, payload:{blockId,value}, container:{type:"message",id:mid}, mid, rid, tmid?, triggerId}` [kod: `server/packages/ui-kit/src/interactions/UserInteraction.ts`, `server/apps/meteor/ee/server/api/apps/uikit.ts`]; odpowiedź może zawierać akcję serwera (np. `modal.open`); także DDP `stream-notify-user` `<uid>/uiInteraction` [kod: `client/hooks/useAppUiKitInteraction.ts`] | aplikacje; serwer testowy: brak | M | UIK-01 | 4 |
| UIK-03 | Modale, panel boczny, banery z aplikacji (`modal.open/update/close/push/clear`, `contextual_bar.*`, `banner.*`, `errors`) | M W D | jw. [kod: `ui-kit/src/interactions/ServerInteraction.ts`] | — | L | UIK-02 | 4 |
| UIK-04 | Przyciski akcji aplikacji (menu wiadomości, nagłówek pokoju) | M W D | `GET /api/apps/actionButtons` → `[]` (goła tablica, bez `success`) [serwer], [kod: `mobile/app/lib/apps/useAppActionButtons.ts`] | — | M | UIK-02 | 4 |
| UIK-05 | Legacy `attachments[].actions` (przyciski URL/wyślij wiadomość) | M W D | `actions:[{type:"button",text,url?,msg?,msg_in_chat_window?,msg_processing_type?}]`, `button_alignment` [serwer: `att-legacy-fields-actions`] | — | S | MSG-04 | 3 |

### 3.17 Komendy slash

Serwer testowy ma 28 komend [serwer: `commands.list`]: `sendEmailAttachment`, `slackbridge-import`, `archive`, `gimme`*, `lennyface`*, `shrug`*, `tableflip`*, `unflip`*, `ban`, `unban`, `create`, `help`, `hide`, `invite`, `invite-all-to`, `invite-all-from`, `join`, `kick`, `leave`, `part`, `me`, `msg`, `mute`, `unmute`, `status`, `topic`, `unarchive`, `xmpp-join`. Gwiazdka oznacza `clientOnly: true`: web obsługuje je lokalnie, ale `commands.run` z `shrug` też zadziałał i dał wiadomość `"no cóż ¯\\_(ツ)_/¯"` [serwer]. `/me tekst` daje zwykłą wiadomość `"_tekst_"` bez `t` [serwer: `slash-me`]. Kształt pozycji: `{command, params, description (klucz i18n, np. "Slash_Shrug_Description"), clientOnly, providesPreview}` [serwer]. Implementacja: CMP-10 (etap 3). Komendy aplikacji pojawiają się na tej samej liście.

### 3.18 Livechat (widget dla odwiedzających)

Widget livechat (`server/packages/livechat`) to osobny produkt osadzany na stronach WWW, a nie część klienta zespołu. **Pominąć.** Funkcje agenta opisuje OMNI.

### 3.19 Dostępność

| ID | Funkcja | M/W/D | Podstawa | Tr. | Et. |
|---|---|---|---|---|---|
| A11Y-01 | Etykiety `Semantics` dla wiadomości (autor, czas, treść, reakcje), kolejność czytania | M W D | [kod: `mobile/app/containers/message/components/MessageA11yOrder.tsx`] | M | 1 (bazowo), 3 (pełne) |
| A11Y-02 | Skalowanie czcionki (textScaler), duże czcionki systemowe | M W D | [kod: `mobile/app/views/AccessibilityAndAppearanceView`] | S | 1 |
| A11Y-03 | Pełna nawigacja klawiaturą (desktop/web), skróty (Ctrl+K szukaj, Alt+↑/↓ pokoje) | - W D | [kod: `client/views/room/hooks/useMessageListNavigation.ts`] | M | 2 |
| A11Y-04 | Alt-text obrazów z `image_alt` | M W D | [serwer: `att-image`] | S | 2 |
| A11Y-05 | Kontrast (WCAG 2.2 AA), motyw wysokiego kontrastu, `reduceMotion` | M W D | [kod: `desktop/PRODUCT.md`] | S | 2 |
| A11Y-06 | Ogłaszanie nowych wiadomości czytnikom (live region) | M W D | [kod: `mobile/app/lib/methods/helpers/announceSearchResultsForAccessibility.ts`] | M | 3 |

### 3.20 i18n i RTL

| ID | Funkcja | Podstawa | Tr. | Et. |
|---|---|---|---|---|
| I18N-01 | Tłumaczenia UI (`flutter gen-l10n`), na start `pl` i `en`; teksty wiadomości systemowych przenieść z kluczy RC (np. `User_joined_the_channel`) z `server/packages/i18n` | [kod: `server/packages/message-types/src/registrations/*.ts`] | M | 1 |
| I18N-02 | Formaty daty/czasu wg locale, mapowanie `Message_TimeFormat=LT`, `Message_DateFormat=LL` (moment.js) na `intl` | [serwer] | S | 1 |
| I18N-03 | RTL interfejsu (ar, he, fa) i kierunek per akapit wiadomości (bidi) | [serwer: `md-polish-unicode` z arabskim] | M | 2 |
| I18N-04 | Czasy względne w `TIMESTAMP` format `R` | [kod: README message-parser] | S | 2 |

### 3.21 Integracja z systemem

| ID | Funkcja | M/W/D | API/Podstawa | Tr. | Zależności | Et. |
|---|---|---|---|---|---|---|
| SYS-01 | Ikona w zasobniku z menu (status, pokaż/ukryj, wyjdź) i stanem nieprzeczytanych | - - D (Win/Linux/macOS menubar) | [kod: `desktop/docs/feature-map.md` „Tray”] | M | RL-03 | 3 |
| SYS-02 | Badge: dock (macOS), overlay paska zadań (Windows), ikona aplikacji (Android/iOS z pusha), tytuł karty (web) | M W D | [kod: feature-map „Dock badge”, „Taskbar overlay icon”] | M | RL-03 | 3 |
| SYS-03 | Miganie okna / podskakiwanie ikony w docku przy nowej wiadomości | - - D | [kod: `desktop/src/notifications/attentionDrawing.ts`] | S | NOT-02 | 4 |
| SYS-04 | Deep linki `rocketchat://<akcja>?…` i `https://go.rocket.chat/<akcja>?…`; akcje `auth`, `room`, `invite`, `conference` (desktop), `shareextension` (mobile) | M - D | parametry: `host`, `path`, `token`, `userId`, `type=saml`, `credentialToken` [kod: `desktop/src/deepLinks/main.ts:51-110,447-490`, `mobile/app/lib/methods/helpers/parseDeepLinking.ts`] | M | KS-06 | 3 |
| SYS-05 | Udostępnianie z innych aplikacji (Android intent, iOS share extension) | M - - | [kod: `mobile/app/views/ShareListView`, `ShareView`] | L | MED-01 | 4 |
| SYS-06 | Linki do pokoi i wiadomości w przeglądarce (routing web `/channel/<name>`, `/group/<name>`, `/direct/<rid>`, `?msg=`) | - W - | [kod: `getPermalinks.ts`] | M | MSG-13 | 3 |
| SYS-07 | Wklejanie obrazów ze schowka | - W D | lokalnie | S | MED-01 | 2 |
| SYS-08 | Sprawdzanie pisowni | M W D | desktop: [kod: `desktop/src/spellChecking`] | M | — | 4 |
| SYS-09 | Menedżer pobrań | - - D | [kod: `desktop/src/downloads`] | M | MED-06 | — |
| SYS-10 | Autostart, minimalizacja do zasobnika przy zamknięciu | - - D | ustawienie „Minimize on close” [kod: feature-map] | S | SYS-01 | 4 |
| SYS-11 | Auto-aktualizacja | - - D | electron-updater [kod: `desktop/src/updates`] | L | — | — (sklepy/MSIX) |
| SYS-12 | Linki `tel:`/`callto:`, kalendarz Outlook | - - D | [kod: `desktop/src/telephony`, `desktop/src/outlookCalendar`] (EE) | — | — | — |

---

## 4. Format wiadomości

### 4.1 Obiekt wiadomości (IMessage): pola istotne dla klienta

Źródło typu: [kod: `server/packages/core-typings/src/IMessage/IMessage.ts`]. Przykłady: `test/fixtures/md/*.json` [serwer].

| Pole | Typ | Uwagi |
|---|---|---|
| `_id`, `rid`, `ts`, `_updatedAt` | string, string, data | REST: ISO-8601 `"2026-12-22T20:44:54.430Z"`; DDP: `{"$date": 1797972353378}` [serwer] |
| `u` | `{_id, username, name?}` | autor |
| `msg` | string | surowy tekst; `""` dla plików i UiKit. W systemowych zawiera argument (np. username, nowa nazwa pokoju) |
| `md` | `Root` (4.2) | brak w przypadkach z 4.3 |
| `t` | string? | typ systemowy (4.5); brak = zwykła wiadomość |
| `tmid`, `tshow` | string?, bool? | odpowiedź w wątku; `tshow:true` = widoczna też w kanale |
| `tcount`, `tlm`, `replies[]` | rodzic wątku | `replies` to userIds uczestników |
| `drid`, `dcount`, `dlm` | dyskusja | w wiadomości `discussion-created` |
| `mentions[]` | `{_id, username, name?, type?:"user"|"team"}` | `@all`/`@here` mają `_id: "all"|"here"` bez `type` [serwer: `md-mentions`] |
| `channels[]` | `{_id, name, fname?}` | rozpoznane `#kanały` |
| `urls[]` | `{url, meta:{…}, headers?, ignoreParse?, parsedUrl?}` | `meta` wypełniane asynchronicznie (afterSave → kolejny event `stream-room-messages`); permalink ma `ignoreParse:true` [serwer] |
| `attachments[]` | 4.4 | |
| `file`, `files[]` | `{_id,name,type,size,format,typeGroup}` | `file` jest przestarzałe; używać `files` [kod] |
| `reactions` | `{":emoji:": {usernames:[], names?:[]}}` | |
| `starred` | `[{_id}]` | tylko gwiazdki bieżącego użytkownika są istotne |
| `pinned`, `pinnedAt`, `pinnedBy` | | [serwer: `pinned-original`] |
| `editedAt`, `editedBy` | | |
| `blocks` | UiKit (4.6) | |
| `groupable` | bool | `false` wyłącza grupowanie (pliki, systemowe) [serwer] |
| `alias`, `avatar`, `emoji` | | podszywanie się (bot, integracja; wymaga `message-impersonate`); renderować alias zamiast `u.name` |
| `e2e`, `content`, `e2eMentions` | | E2EE |
| `location` | `{type:"Point",coordinates:[lng,lat]}` | |
| `translations`, `autoTranslateShowInverse` | | auto-tłumaczenie |
| `role` | string | dla `subscription-role-added/removed` |
| `parseUrls` | bool | pojawia się w odpowiedzi `chat.postMessage` [serwer: legacy] |

Zasada parsowania w Darcie: **ignorować nieznane pola i nieznane typy węzłów/bloków/`t`**, pokazując fallback zamiast rzucać wyjątek. Serwer dodaje pola między wersjami.

### 4.2 Pole `md`: AST z `@rocket.chat/message-parser` 0.33.1

Źródło: [kod: `server/packages/message-parser/src/definitions.ts`, `README.md`]; zachowanie potwierdzone fixtures `md-*` [serwer].

**Root** = `Array<PARAGRAPH | Blok>` albo `[BIG_EMOJI]`. 32 typy to klucze `Types` w `definitions.ts` [kod, policzone przy weryfikacji]. Plik definiuje też martwy typ `BLOCKQUOTE`, którego nie ma w `Types` ani w gramatyce, więc serwer go nie tworzy. Parser kodu `language` uzupełnia `'none'` [kod: `utils.ts:49`].
**Bloki** (najwyższy poziom): `PARAGRAPH`, `HEADING`, `QUOTE`, `CODE`, `UNORDERED_LIST`, `ORDERED_LIST`, `TASKS`, `TABLE`, `HORIZONTAL_RULE`, `SPOILER_BLOCK`, `KATEX`, `LINE_BREAK` (w typach jest też `LIST_ITEM`).
**Inline**: `PLAIN_TEXT`, `BOLD`, `ITALIC`, `STRIKE`, `INLINE_CODE`, `SPOILER`, `LINK`, `IMAGE`, `MENTION_USER`, `MENTION_CHANNEL`, `EMOJI`, `COLOR`, `TIMESTAMP`, `INLINE_KATEX`.

Każdy węzeł ma `type` i `value`. Kształty:

| Typ | Kształt | Uwagi (z serwera) |
|---|---|---|
| `PARAGRAPH` | `{value: Inline[]}` | **każda linia tekstu to osobny PARAGRAPH**: `"linia 1\nlinia 2"` daje 2 paragrafy [serwer: `md-line-breaks`]. Renderować paragrafy bez dodatkowego odstępu (jak `\n`) |
| `LINE_BREAK` | `{value: null}` | jedna pusta linia = jeden `LINE_BREAK`; `\n\n\n` dało 2 [serwer] |
| `HEADING` | `{level: 1..4, value: Inline[]}` | `#####` to już paragraf z tekstem `"##### H5"` [serwer] |
| `QUOTE` | `{value: PARAGRAPH[]}` | wewnątrz tylko paragrafy: `"> - punkt"` daje tekst `"- punkt"`, nie listę [serwer: `md-quote-with-list`] |
| `CODE` | `{language: string?, value: CODE_LINE[]}` | `CODE_LINE = {value: PLAIN_TEXT}`; język np. `"dart"`, bez języka **`"none"`** (string, nie null) [serwer: `md-code-block-nolang`]; fence 4+ backticków może zawierać ``` [serwer] |
| `UNORDERED_LIST` / `ORDERED_LIST` | `{value: LIST_ITEM[]}` | |
| `LIST_ITEM` | `{value: Inline[], number?: int, nested?: (UNORDERED_LIST\|ORDERED_LIST\|TASKS)[]}` | `number` zachowuje numer z tekstu (`5.` daje 5) [serwer: `md-lists`]; zagnieżdżenia w `nested` [serwer: `md-lists-nested`] |
| `TASKS` | `{value: TASK[]}` | |
| `TASK` | `{status: bool, value: Inline[], nested?}` | tylko do odczytu (klik niczego nie zmienia na serwerze) |
| `TABLE` | `{value:{header: TABLE_CELL[], rows: TABLE_ROW[]}, fallback?: [start,end] \| PLAIN_TEXT}` | `TABLE_ROW = {value: TABLE_CELL[]}`; `TABLE_CELL = {align: "left"\|"center"\|"right"\|undefined, value: Inline[]}`; `\|` w komórce daje `\|` [serwer: `md-table`] |
| `HORIZONTAL_RULE` | `{value: null, fallback?}` | tylko `---`; `***`/`___` zostają tekstem |
| `SPOILER_BLOCK` | `{value: PARAGRAPH[]}` | `\|\|` w osobnych liniach [serwer] |
| `KATEX` | `{value: string}` | blok `\[ … \]` (oraz `$$…$$`, gdy `Katex_Dollar_Syntax`) [serwer: `md-katex`] |
| `BIG_EMOJI` | `{value: EMOJI[1..3]}` | tylko gdy cała wiadomość to 1–3 emoji (spacje dozwolone); 4 emoji = zwykły paragraf [serwer] |
| `PLAIN_TEXT` | `{value: string}` | |
| `BOLD` / `ITALIC` / `STRIKE` | `{value: Inline[]}` | `*x*`, `**x**`; `_x_`, `__x__`; `~x~`, `~~x~~`; zagnieżdżanie dowolne [serwer: `md-emphasis`, `md-mention-in-markup`] |
| `INLINE_CODE` | `{value: PLAIN_TEXT}` | |
| `SPOILER` | `{value: Inline[]}` | `\|\|tekst\|\|` [serwer] |
| `LINK` | `{value:{src: PLAIN_TEXT, label: Markup \| Markup[]}}` | `label` bywa tablicą (zawsze tablica w 9.1.2 [serwer]); mailto i tel dostają `src: "mailto:…"`/`"tel:…"`; **goła domena** `rocket.chat` → `src: "//rocket.chat"`; uzupełnić `https:` [serwer: `md-links`]. Goły URL kończy się na `)` [serwer: `md-url-paren`] |
| `IMAGE` | `{value:{src: PLAIN_TEXT, label: Markup}}` (w typach `Markup`, w praktyce `PLAIN_TEXT`) | `![alt](url)`; zewnętrzny URL; nie ładować automatycznie bez zgody (prywatność). **Weryfikacja:** `![alt *b*](url)` z markupem w alt **nie** daje `IMAGE`, tylko `PLAIN_TEXT "!"` + `LINK` z etykietą `[PLAIN_TEXT, BOLD]` [serwer], [kod: `definitions.ts` `Image`] |
| `MENTION_USER` | `{value: PLAIN_TEXT}` | wartość bez `@`; `all`, `here` też; **nieistniejący user też jest węzłem**. Renderować jako wzmiankę tylko, gdy jest w `message.mentions` (albo `all`/`here`), inaczej jako tekst `@x` (tak robi web) [kod: `server/packages/gazzodown/src/mentions/UserMentionElement.tsx`] |
| `MENTION_CHANNEL` | `{value: PLAIN_TEXT}` | analogicznie z `message.channels` |
| `EMOJI` | `{value: PLAIN_TEXT, shortCode: string}` albo `{value: null, unicode: string}` | emotikony `:)` i `<3` dają `value:":)"`, `shortCode:"slight_smile"`/`"heart"` [serwer]; nieznany shortcode też jest EMOJI, więc fallback to tekst `:nazwa:`. Shortcode może być emoji własnym serwera |
| `COLOR` | `{value:{r,g,b,a}}` | `a` w 0–255. **Wyjaśnione przez weryfikację:** reguła `Color = "color:#" rgba !AnyText`, a `AnyText` obejmuje spację, litery, cyfry i większość interpunkcji [kod: `message-parser/src/grammar.pegjs:908,929`]. `COLOR` powstaje więc tylko wtedy, gdy po kodzie jest koniec linii albo znak spoza `AnyText`: nawiasy okrągłe i kwadratowe, gwiazdka, backslash, daszek, podkreślnik, backtick, klamry, pionowa kreska, tylda (zakresy ASCII 0x28–0x2A, 0x5B–0x60, 0x7B–0x7E). `"Kolor color:#ff0000"` (koniec linii) daje `COLOR`, a `"color:#ff0000 i …"` zostaje tekstem [serwer] |
| `TIMESTAMP` | `{value:{timestamp: "<unix s jako string>", format: "t"\|"T"\|"d"\|"D"\|"f"\|"F"\|"R"}, fallback?: [start,end] \| PLAIN_TEXT}` | `<t:1700000000>` daje format `t`; ISO z offsetem jest konwertowane na unix; `…Z` nie jest rozpoznawane [serwer: `md-timestamps`]. Renderować w strefie i locale czytelnika |
| `INLINE_KATEX` | `{value: string}` | `\(…\)`; `$…$` tylko przy `Katex_Dollar_Syntax` [serwer] |

**`fallback` (`TABLE`, `TIMESTAMP`, `HORIZONTAL_RULE`)**: `[start, end]` to offsety w `message.msg` w **jednostkach UTF-16**. Przykład: `"👨‍👩‍👧 ż <t:1700000000:R>"` daje `fallback: [11, 27]` (emoji ZWJ ma 8 jednostek) [serwer: `md-fallback-offsets-utf16`]. W Darcie: `msg.substring(start, end)`. Starsze zapisy mogą mieć tu węzeł `PLAIN_TEXT` [kod].

**Escapowanie** [kod: README, serwer: `md-escapes`]: `\` działa tylko przed `* _ ~ \` # .`; `\@user` daje `PLAIN_TEXT "\\"` + `MENTION_USER` (backslash zostaje); `\<t:…>` zostaje tekstem.

**`null` vs brak klucza**: MongoDB zapisuje `undefined` jako `null` (`LINE_BREAK.value`, `HORIZONTAL_RULE.value`, `EMOJI.value` dla unicode) [serwer]. Model Darta musi przyjmować oba warianty. Weryfikacja: w odpowiedzi `chat.sendMessage` (obiekt z pamięci, nie z bazy) klucza w ogóle nie ma, np. `{"type":"LINE_BREAK"}`, `{"type":"EMOJI","unicode":"😀"}`, `{"type":"HORIZONTAL_RULE","fallback":[0,3]}`; w `history` jest `null` [serwer].

**Opcje parsera po stronie serwera** [kod: `server/apps/meteor/server/services/messages/service.ts:292-307`]: `colors = HexColorPreview_Enabled`, `emoticons: true`, `customDomains = Message_CustomDomain_AutoLink.split(',')`, `katex = {dollarSyntax, parenthesisSyntax}`, gdy `Katex_Enabled`. Port parsera w Darcie powinien przyjmować te same opcje, budowane z `settings.public`.

**Kolejność przetwarzania przy zapisie** [kod: `service.ts:263-280`]: canned responses → filtr wulgaryzmów (`Message_AllowBadWordsFilter`) → `closeUnclosedCodeBlock` (domyka ```; `msg` w bazie zmienia się na `"```\nniedomkniety\n```"`) [serwer: `md-code-unclosed`] → parse `md` → wzmianki → `urls` → Spotify → załączniki cytatów z permalinków.

### 4.3 Kiedy `md` brakuje i co wtedy

| Przypadek | Co jest | Strategia |
|---|---|---|
| Wiadomość systemowa (`t` ustawione) | `msg` = argument, brak `md` [serwer: wszystkie `sys-*`] | tekst z i18n wg 4.5; argument jako tekst |
| Wiadomość z samym plikiem | `msg:""`, brak `md`; opis w `attachments[0].description` + `descriptionMd` (plik, audio, wideo) albo w `image_alt` (obraz, bez `descriptionMd`) [serwer] | renderować `descriptionMd`; dla obrazu `image_alt` jako tekst pod obrazem i jako etykieta a11y |
| UiKit (`blocks`) | `msg:""`, brak `md` [serwer] | renderer bloków (4.6); `mrkdwn` w blokach wymaga parsera lub czystego tekstu |
| Załączniki legacy (`chat.postMessage`, integracje, boty) | `attachments[].text` **bez `md`** [serwer: `att-legacy-fields-actions`]; główne `msg` ma `md` | parser Darta lub tekst |
| Cytat z permalinku | `attachments[0].md` jest [serwer: `quote-permalink`] | renderować `md` |
| Przypięcie (`message_pinned`) | `attachments[0].text` **bez `md`** [serwer] | parser lub tekst |
| `discussion-created` | `attachments[0].text` bez `md` [serwer] | jw. |
| E2EE (`t:"e2e"`) | serwer pomija parsowanie [kod: `BeforeSaveMarkdownParser.ts:28`] | deszyfrować `content`, a potem parsować lokalnie (bez parsera Darta E2EE nie ma formatowania) |
| `msg` dłuższe niż `MESSAGE_MAX_PARSE_LENGTH` (env, domyślnie 10000) | `md` usuwane [kod: `BeforeSaveMarkdownParser.ts:32-36`] | na tym serwerze nieosiągalne, bo `Message_MaxAllowedSize=5000` [serwer] |
| Serwer z `DISABLE_MESSAGE_PARSER=true` | brak `md` wszędzie [kod: `service.ts:33`] | parser lub tekst |
| Wiadomości importowane / bardzo stare | może brakować [niepotwierdzone] | parser lub tekst |
| Błąd parsera po stronie serwera | wyjątek tylko logowany, brak `md` [kod: `BeforeSaveMarkdownParser.ts:46`] | parser lub tekst |
| Powiadomienia (`<uid>/notification`, push) | tylko `text`/`msg` [serwer] | czysty tekst |
| `room.lastMessage` w `rooms.get`/`rooms-changed` | ma `md` [serwer] | podgląd na liście: spłaszczyć AST do tekstu |

Oficjalny mobile robi to samo: `md ?? parse(msg)` w wątku tła, a dla tekstu powyżej 10000 znaków pokazuje czysty tekst [kod: `mobile/app/containers/markdown/hooks/useMessageRoot.ts`, `parseMessage.ts`]. Rekomendacja: **etap 1–2 bez parsera** (fallback do tekstu z autolinkowaniem URL), **etap 3 port parsera** (np. `petitparser`). Testy golden: `input` → `message.md` z fixtures `md-*`.

### 4.4 Załączniki (`attachments[]`)

Unia typów [kod: `server/packages/core-typings/src/IMessage/MessageAttachment/*.ts`]. Rozróżnianie w kolejności:

1. `type == "removed-file"` → plik usunięty (`fileId?`; bez `fileId` usunięto wszystkie).
2. `type == "file"` → plik; podtyp po kluczu: `image_url` (obraz), `audio_url` (audio), `video_url` (wideo), w pozostałych przypadkach plik ogólny (`title`, `title_link`, `format`, `size`).
3. `message_link` obecne → **cytat** (`author_name`, `author_icon`, `message_link`, `text`, `md?`, `ts`, zagnieżdżone `attachments[]`).
4. `actions` obecne → przyciski legacy (`button_alignment`, `actions[]`).
5. W pozostałych przypadkach **domyślny** (Slack-like): `color`, `author_name/link/icon`, `title`, `title_link`, `title_link_download`, `text`, `md?`, `pretext`, `fields[{short,title,value}]`, `image_url`, `thumb_url`, `collapsed`, `mrkdwn_in`, zagnieżdżone `attachments[]`.

Wspólne pola bazowe: `title`, `ts`, `collapsed`, `description`, `descriptionMd`, `text`, `md`, `size`, `format`, `title_link`, `title_link_download`, `encryption{iv,key}`, `hashes{sha256}`.

Przykład obrazu [serwer: `att-image`, przycięty]:

```json
{"title":"img.png","title_link":"/file-upload/<fileId>/img.png","title_link_download":true,
 "image_dimensions":{"width":64,"height":48},"image_preview":"/9j/2wBDAAYEBQYF…(base64 JPEG)",
 "image_url":"/file-upload/<fileId>/img.png","image_type":"image/png","image_size":446,
 "type":"file","image_alt":"Obrazek z *opisem*","fileId":"<fileId>"}
```

Pułapki:
- URL-e są **względne** (`/file-upload/...`, `/avatar/...`). Doklejać adres serwera [serwer].
- Pliki wymagają auth (`FileUpload_ProtectFiles=true`): bez niego 403; działają nagłówki, cookie `rc_uid`/`rc_token` i query `?rc_uid=…&rc_token=…` [serwer].
- Duże obrazy: serwer tworzy miniaturę, `image_url` wskazuje miniaturę, `title_link` oryginał, a `files[]` zawiera oba pliki [kod: `sendFileMessage.ts`]. Mały testowy obraz miniatury nie dostał [serwer].
- `format` bywa pusty (`""`) dla audio/wideo, a dla pliku tekstowego attachment ma `format: "TXT"` [serwer].
- `image_preview` to mały JPEG base64 bez prefiksu `data:` [serwer]. Używać jako placeholder.
- `title_link` + `?download` wymusza pobranie [serwer 200].
- Załącznik cytatu ma `author_icon: "/avatar/<username>"` i względny `message_link` (w `discussion-created`) albo pełny (w `quote-permalink`) [serwer].
- W wiadomości-cytacie `msg` zaczyna się od `"[ ](permalink)"` i `md` zawiera `LINK` z etykietą `" "`. Oficjalne klienty go ukrywają. Należy pomijać `LINK`, którego `label` to sama spacja, a `src` to permalink tego serwera [serwer], [niepotwierdzone: dokładna reguła web].

### 4.5 Typy wiadomości systemowych (`t`)

Lista typów: [kod: `IMessage.ts` `MessageTypes`]. Teksty: [kod: `server/packages/message-types/src/registrations/*.ts`]. Klucze i18n z `server/packages/i18n`. „Arg” = skąd wziąć parametr. **Zaobs.** = fixture `sys-<t>.json` z serwera.

| `t` | Klucz i18n | Arg | Zaobs. |
|---|---|---|---|
| `uj` | `User_joined_the_channel` | `user = u.username` | tak |
| `ul` | `User_left_this_channel` | — (autor w `u`) | tak |
| `ut` | `User_joined_the_conversation` | `u.username` | nie |
| `ujt` | `User_joined_the_team` | `u.username` | nie (`teams.create` z members go nie tworzy) |
| `ult` | `User_left_this_team` | — | tak |
| `au` | `User_added_to` | `user_added = msg` | tak |
| `ui` | `User_invited_to_room` | `user_invited = msg` | nie |
| `uir` | `User_rejected_invitation_to_room` | — | nie |
| `ru` | `User_has_been_removed` | `user_removed = msg` | tak |
| `r` | `Room_name_changed_to` | `room_name = msg` | tak |
| `wm` | `Welcome` | `u.username` | nie |
| `rm` | `Message_removed` / `message_removed` | — | nie (`Message_ShowDeletedStatus=false`) |
| `added-user-to-team` | `Added__username__to_this_team` | `user_added = msg` | tak |
| `removed-user-from-team` | `Removed__username__from_the_team` | `user_removed = msg` | tak |
| `user-converted-to-team` / `user-converted-to-channel` | `Converted__roomName__to_a_team` / `…_channel` | `roomName = msg` | nie |
| `user-removed-room-from-team` / `user-deleted-room-from-team` / `user-added-room-to-team` | `Removed__roomName__from_the_team` / `Deleted__roomName__room` / `added__roomName__to_this_team` | `roomName = msg` | nie (`teams.addRooms` nie utworzył go w pokoju zespołu ani dodanym) |
| `user-muted` / `user-unmuted` | `User_has_been_muted` / `…_unmuted` | `msg` | tak |
| `user-banned` / `user-unbanned` | `User_has_been_banned` / `…_unbanned` | `msg` | tak |
| `subscription-role-added` / `-removed` | `set__username__as__role_` / `removed__username__as__role_` | `username = msg`, `role = message.role` | tak |
| `room-archived` / `room-unarchived` | `This_room_has_been_archived` / `…unarchived` | — | tak |
| `room-set-read-only` / `room-removed-read-only` | `room_set_read_only_permission` / `room_removed_read_only_permission` | — | tak |
| `room-allowed-reacting` / `room-disallowed-reacting` | `room_allowed_reactions` / `room_disallowed_reactions` | — | tak (allowed) |
| `room_changed_privacy` | `room_changed_type` | `room_type = t(msg)`, `msg` = `"public"`/`"private"` | tak |
| `room_changed_topic` | `room_changed_topic_to` | `room_topic = msg \|\| "(none)"` | tak |
| `room_changed_description` / `room_changed_announcement` | `changed_room_description_to__room_description_` / `changed_room_announcement_to__room_announcement_` | `room_description`/`room_announcement` = `msg \|\| "(none)"` | tak |
| `room_changed_avatar` | `room_avatar_changed` | — | nie |
| `room_e2e_enabled` / `room_e2e_disabled` | `Enabled_E2E_Encryption_for_this_room` / `Disabled_…` | — | nie |
| `message_pinned` / `message_pinned_e2e` | `Pinned_a_message` | + załącznik z treścią (bez `md`) | tak (`message_pinned`) |
| `discussion-created` | (render specjalny) | `msg` = nazwa, `drid`, `dcount`, `dlm` | tak |
| `videoconf` | `Video_Conference` | blok `video_conf` w `blocks` [niepotwierdzone] | nie |
| `e2e` | (zaszyfrowana) | `content` | nie |
| `command` | [niepotwierdzone] | — | nie |
| `abac-removed-user-from-room` / `abac-removed-users-from-room` | `abac_removed_user_from_the_room` / `abac_removed_users_from_the_room {count: Number(msg)}` | | nie (EE) |
| `livechat-started`, `livechat-close` (`Conversation_closed {comment: msg}`), `livechat_video_call`, `livechat_navigation_history`, `livechat_transfer_history(_fallback)`, `livechat_transcript_history`, `omnichannel_placed_chat_on_hold`, `omnichannel_on_hold_chat_resumed`, `omnichannel_priority_change_history` (`priorityData`), `omnichannel_sla_change_history` (`slaData`) | [kod: `registrations/livechat.ts`, `omnichannel.ts`] | pola `transferData`, `navigation`, `requestData`, `comment` | nie |
| `new-moderator`, `moderator-removed`, `new-owner`, `owner-removed`, `new-leader`, `leader-removed`, `mute_unmute` | brak rejestracji renderu w 9.1.2; `mute_unmute` to tylko alias w `Hide_System_Messages` [kod: `server/lib/systemMessage/hideSystemMessage.ts`] | | nie |

Pułapki:
- Nieznany `t` renderować jako szary tekst `msg` (albo pomijać). Nigdy jako zwykłą wiadomość z `md`, bo `md` nie ma.
- Ukrywanie: globalne `Hide_System_Messages` (lista `t`) i per pokój `room.sysMes` (bool albo lista) [kod: `server/lib/systemMessage/hideSystemMessage.ts`, serwer: `rooms.get` ma `"sysMes": true`].
- `ul`, `uj`, `ru`: argument to username, nie imię. Przy `UI_Use_Real_Name=true` web pokazuje imię [niepotwierdzone].
- Lista typów w apps-engine (`server/packages/apps-engine/src/definition/messages/MessageType.ts`) zawiera typy historyczne. Za prawdziwe uznawać `core-typings`.

### 4.6 Bloki UiKit

Typy [kod: `server/packages/ui-kit/src/blocks/LayoutBlockType.ts`, `BlockElementType.ts`, `TextObjectType.ts`].

**Bloki layoutu (28)**: `section`, `divider`, `header`, `image`, `actions`, `context`, `input`, `markdown`, `rich_text`, `conditional`, `preview`, `video_conf`, `callout`, `tab_navigation`, `info_card`, `context_actions`, `video`, `table`, `file`, `task_card`, `plan`, `alert`, `card`, `carousel`, `data_table`, `data_visualization`, `container`, `layout`.

**Elementy (33; autor podał 34, weryfikacja policzyła 33 wartości w `BlockElementType.ts`)**: `button`, `channels_select`, `checkbox`, `checkboxes`, `conversations_select`, `datepicker`, `datetimepicker`, `external_select`, `file_input`, `icon`, `icon_button`, `image`, `linear_scale`, `multi_channels_select`, `multi_conversations_select`, `multi_external_select`, `multi_static_select`, `multi_users_select`, `overflow`, `plain_text_input`, `number_input`, `email_text_input`, `feedback_buttons`, `url_text_input`, `radio_button`, `radio_buttons`, `rich_text_input`, `static_select`, `tab`, `time_picker`, `timepicker`, `toggle_switch`, `users_select`.

**Obiekty tekstowe**: `{type:"plain_text", text, emoji?}` i `{type:"mrkdwn", text, verbatim?}`; oba mogą mieć `i18n` (WithTranslations).

Przykład z serwera (wysłany zwykłym `chat.sendMessage` przez zwykłego użytkownika, bo `blocks` jest dozwolone [kod: `server/apps/meteor/server/lib/messages/sendMessage.ts:142`], [serwer: `uikit-blocks`]):

```json
[{"type":"section","text":{"type":"mrkdwn","text":"*Ankieta*: wybierz opcję"},
  "accessory":{"type":"button","text":{"type":"plain_text","text":"Info"},"actionId":"info","blockId":"b1","appId":"fake-app","value":"x"}},
 {"type":"divider"},
 {"type":"context","elements":[{"type":"plain_text","text":"Kontekst"},{"type":"mrkdwn","text":"_mrkdwn_"}]},
 {"type":"actions","elements":[{"type":"button","text":{"type":"plain_text","text":"Tak"},"style":"primary","actionId":"yes","appId":"fake-app","blockId":"b2","value":"1"}]},
 {"type":"image","imageUrl":"https://example.com/i.png","altText":"obraz"}]
```

Oficjalny mobile renderuje podzbiór: Section, Actions, Button, Context, Divider, Image, Input, Select/MultiSelect, Overflow, DatePicker, RadioButton, Preview, InfoCard, VideoConferenceBlock, Icon/IconButton [kod: `mobile/app/containers/UIKit/`]. **Rekomendacja**: etap 3: `section`, `divider`, `context`, `actions` (tylko `button`), `image`, `header`, `preview`, `video_conf`; nieznany blok jako czysty tekst wyciągnięty z obiektów tekstowych albo pominięty. Interakcje i modale w etapie 4.

Interakcja (klik): `POST /api/apps/ui.interaction/<appId>` z nagłówkami auth, body jak w UIK-02. Serwer może odpowiedzieć lub wysłać przez DDP `stream-notify-user` `<uid>/uiInteraction` jedną z akcji: `modal.open|push|clear|update|close`, `banner.open|update|close`, `contextual_bar.open|update|close`, `errors` [kod: `ui-kit/src/interactions/ServerInteraction.ts`]. Bez zainstalowanych aplikacji nie da się tego przetestować na serwerze [serwer: `apps/installed` = `[]`].

### 4.7 REST a DDP

- Daty: REST to ISO string, DDP to `{"$date": <ms>}` [serwer: fixtures `ddp-*`]. Model musi obsłużyć oba.
- `stream-room-messages`: `args` ma jeden element (wiadomość), a każda zmiana wysyła całą wiadomość. Reakcja przychodzi jako pełny obiekt z nowym `_updatedAt` [serwer].
- `rooms-changed` zawiera `lastMessage` z `md` [serwer].
- Typing: `stream-notify-room` `<rid>/user-activity`, args `[username, ["user-typing"], {}]`; pusta lista = przestał pisać [serwer, pusta lista niepotwierdzona].
- Usunięcie: `stream-notify-room` `<rid>/deleteMessage`, args `[{"_id":"…"}]` [serwer].

---

## 5. Fixtures (`test/fixtures/md/`)

81 plików z serwera 9.1.2 (2026-12-22): 36× `md-*`, 6× `att-*`, 25× `sys-*`, 3× `thread-*`, 3× `ddp-*`, oraz `quote-permalink`, `edited`, `reactions-starred`, `pinned-original`, `uikit-blocks`, `url-preview`, `slash-shrug`, `slash-me`. Format i zasady w `test/fixtures/md/README.md`. Adres serwera zastąpiono `http://rc.test:3000`.

Proponowane użycie:
1. Testy deserializacji modelu `Message` (wszystkie pliki; REST i DDP).
2. Testy golden renderera AST (`md-*`, widget test z `matchesGoldenFile` albo porównanie drzewa `TextSpan`).
3. Po porcie parsera: `parse(input, opts)` musi dać `message.md` z `md-*` (opcje: `colors:true, emoticons:true, katex:{dollarSyntax:false, parenthesisSyntax:true}`).

Skrypty generujące (poza repo): `<katalog-roboczy>/features/` (`cases.py`, `send_md.py`, `upload.py`, `s_struct.py`, `sysmsg.py`, `build_fixtures.py`, `ddp_*.py`). Dane testowe na serwerze: użytkownicy `r-features-u1`, `r-features-u2`; pokoje `r-features-md`, `r-features-priv`, `r-features-team`, dyskusja `r-features-disc`.

---

## 6. Co jest potrzebne do codziennej pracy zespołu, a co pominąć

**Niezbędne (etapy 0–2):** F-01…F-07, KS-01…KS-06, KS-08, RL-01…RL-05, RL-07…RL-12, MSG-01…MSG-13, MSG-18…MSG-22, MSG-25, CMP-01…CMP-05, CMP-08, CMP-09, MED-01…MED-04, MED-06, MED-10, THR-01…THR-04, DSC-01, SRCH-01…SRCH-03, NOT-01, NOT-02, PRF-01, PRF-04, PRF-06, ADM-01, ADM-09, A11Y-01…A11Y-05, I18N-01…I18N-04, SYS-07. Uzasadnienie: zespół pisze, czyta i wyszukuje w kanałach, wątkach i DM, wymienia pliki i zrzuty ekranu, dostaje powiadomienia i widzi, kto jest dostępny.

**Wartościowe później (etap 3):** push mobilny (NOT-04: wymaga konfiguracji serwera i kluczy, więc to decyzja organizacyjna), tray i badge (SYS-01, SYS-02), deep linki (SYS-04), parser Darta (MSG-05), zespoły (TEAM-*), dyskusje z tworzeniem (DSC-02…04), komendy slash (CMP-10), preferencje powiadomień (NOT-05, NOT-06), edycja profilu i awatara, UiKit tylko do odczytu, nagrywanie głosu, auto-away.

**Eksperckie (etap 4):** E2EE (L, wymaga włączenia na serwerze), wideokonferencje (wymaga aplikacji-providera), interakcje UiKit i modale, OAuth/SAML, share extension, zarządzanie 2FA, ban/mute/archiwizacja, blokada ekranu, certyfikaty.

**Pominąć:** omnichannel (wyłączony, w mobile EE), livechat widget, read receipts (EE), własne kategorie (EE), VoIP i natywne rozmowy (EE), auto-tłumaczenie (wyłączone), panel admina workspace (odesłać do web), Outlook/telefonia/indeks E2EE desktop, auto-update desktop (zostawić sklepom/MSIX/Flatpak), web push (serwer go nie ma), lokalizacja, tokeny PAT, urządzenia (EE).

---

## 7. Proponowany podział na etapy (skrót do backlogu)

- **Etap 0, fundament**: F-01, F-02, F-03, F-04, F-07, KS-01, KS-02, KS-04.
- **Etap 1, MVP** (czytam i piszę w jednym serwerze): F-05, F-06, KS-03, KS-05, RL-01, RL-02, RL-03, RL-07, RL-08, RL-09, RL-12, MSG-01, MSG-02, MSG-03, MSG-04 (podzbiór: PARAGRAPH, PLAIN_TEXT, BOLD/ITALIC/STRIKE, INLINE_CODE, CODE, LINK, MENTION_*, EMOJI, BIG_EMOJI, QUOTE, listy, HEADING, LINE_BREAK; reszta jako `fallback`/tekst), MSG-06, MSG-07, MSG-08, MSG-19, MSG-21, MSG-25, CMP-01, SRCH-02, PRF-06, A11Y-01, A11Y-02, I18N-01, I18N-02.
- **Etap 2, codzienne użycie**: KS-06, KS-08, RL-04, RL-05, RL-10, RL-11, RL-13, MSG-04 (komplet węzłów: TABLE, SPOILER*, TIMESTAMP, KATEX jako kod lub `flutter_math_fork`, COLOR, TASKS, IMAGE, HR), MSG-09…MSG-13, MSG-18, MSG-20, MSG-22, CMP-02…CMP-05, CMP-08, CMP-09, MED-01…MED-04, MED-06, MED-10, THR-01…THR-04, DSC-01, SRCH-01, SRCH-03, NOT-01, NOT-02, PRF-01, PRF-04, ADM-01, ADM-09, A11Y-03…A11Y-05, I18N-03, I18N-04, SYS-07, F-08.
- **Etap 3, zaawansowane**: KS-07, KS-09, KS-12, RL-06, MSG-05, MSG-14, MSG-15, MSG-17, MSG-26, CMP-06, CMP-07, CMP-10, MED-05, MED-07, MED-09, THR-05, THR-06, DSC-02…DSC-04, TEAM-01…TEAM-04, TEAM-06, SRCH-04, NOT-04, NOT-05, NOT-06, PRF-02, PRF-03, PRF-05, ADM-02…ADM-04, UIK-01, UIK-05, A11Y-06, SYS-01, SYS-02, SYS-04, SYS-06.
- **Etap 4, eksperckie**: KS-10, KS-11, KS-13, KS-16, RL-15, MED-08, MED-11, SRCH-05, NOT-03, NOT-07, PRF-07, PRF-08, ADM-05, ADM-06, ADM-07, ADM-10, ADM-11, TEAM-05, E2E-01…E2E-05, CALL-01, UIK-02…UIK-04, SYS-03, SYS-05, SYS-08, SYS-10.

Kolejność zależności krytycznych: F-02 → RL-02/MSG-02 → MSG-04 → MED-02 (auth plików) → THR-* → NOT-01/02 → SYS-01/02 → NOT-04.

---

## 8. Pułapki i rozbieżności z dokumentacją

1. `rooms.upload/:rid` → **404** w 9.1.2 [serwer]. Docs opisują już `rooms.media` + `rooms.mediaConfirm` [dok: https://docs.rocket.chat/apidocs/upload-file-to-a-room]. Starsze poradniki i biblioteki używają `rooms.upload`.
2. `developer.rocket.chat` przekierowuje 301 na `docs.rocket.chat` [dok]. `https://docs.rocket.chat/docs/message-object` zwraca **404** [dok], więc schemat wiadomości trzeba brać z `core-typings` i fixtures.
3. Opis obrazka idzie do `image_alt` zamiast `description` [serwer, kod]. Klient pokazujący tylko `description` zgubi opis.
4. `licenses.isEnterprise` → 404 [serwer]. Używać `licenses.info`.
5. `groups.unarchive` jako właściciel → 403; admin dostaje `error-room-not-found`, bo nie jest członkiem grupy. Działa `rooms.changeArchivationState` [serwer].
6. Ponowne `chat.sendMessage` z istniejącym `_id` zwraca mylące `400 {"error":"Cannot read properties of undefined (reading 'u')"}` zamiast błędu duplikatu [serwer]. Retry z tym samym `_id` musi traktować ten błąd jako „prawdopodobnie już wysłane” i zweryfikować przez `chat.getMessage?msgId`. Ta sama pułapka dotyczy `docker/rocketchat/seed.py`, który oczekuje `duplicate key`.
7. Odpowiedzi w wątku bez `tshow` nie występują w `channels.history` [serwer], ale **występują** w `rooms.history` (domyślne `showThreadMessages=true`) i przychodzą w `stream-room-messages` pokoju [serwer: weryfikacja REST i DDP]. Lista główna musi je filtrować.
8. `Push_request_content_from_server` pokazuje `true`, ale w CE jest nieaktywne (EE `push-privacy`) [kod]. Klient nie może zakładać, że push nie zawiera treści.
9. Presence bez licencji wyłącza się powyżej 200 połączeń [kod]. UI musi znieść brak statusów (`offline` wszędzie).
10. `MENTION_USER`/`EMOJI` dla nieistniejących obiektów, `//domena` w `LINK`, paragraf na każdą linię, offsety UTF-16: patrz 4.2.
11. W `md` występuje `null` zamiast braku klucza [serwer].
12. Klucze i18n mają niespójne nazwy: `room_changed_topic_to` obok `changed_room_description_to__room_description_` [kod: `registrations/common.ts:212,219`]. Nie zgadywać ich z nazwy typu.
13. `Message_ShowEditedStatus`, `Jitsi_Enabled`, `Omnichannel_enabled`, `Apps_Framework_enabled` nie istnieją w 9.1.2 (400) [serwer]. Stare poradniki je wymieniają.
14. Domyślny awatar to zawsze SVG [serwer].
15. Ścieżka API eksperymentalnego to `/api/experimental/…`, a nie `/api/v1/experimental/…` [serwer].
16. (weryfikacja) Endpointy z `twoFactorRequired` (np. zmiana hasła/e-maila w `users.updateOwnBasicInfo`, `users.resetE2EKey`, `users.deleteOwnAccount`) przy `Accounts_TwoFactorAuthentication_Enforce_Password_Fallback=true` (tak jest na serwerze testowym) wymagają od użytkownika bez TOTP nagłówków `x-2fa-code: <sha256 hex hasła>` i `x-2fa-method: password`. Bez nich odpowiedź to 400 `totp-required` z `details.method`. Wyjątek: konto utworzone mniej niż `Accounts_TwoFactorAuthentication_RememberFor` (1800 s) temu i bez TOTP/e-mail 2FA, bo dla niego kontrola jest pomijana. Dlatego testy na świeżych użytkownikach `r-*` przechodzą bez 2FA, a na kontach seed nie przejdą [kod: `server/apps/meteor/server/lib/2fa/code/index.ts:81-130,196-245`], [serwer: ustawienia].

---

## 9. Niepotwierdzone / do zbadania

- Kształt `stream-notify-room` `<rid>/deleteMessageBulk` (czyszczenie historii). (Weryfikacja: `user-activity` z `[]` serwer przekazuje dalej jako `[username, [], {}]` [serwer]. Że oznacza to koniec pisania, wynika z semantyki klienta web, a nie z serwera.)
- Strumień i kształt zdarzeń presence w 9.x (`stream-user-presence`?): temat dla raportu o realtime.
- ~~Realtime odpowiedzi w wątku przez `stream-room-messages`~~: potwierdzone przez weryfikację [serwer].
- Render `videoconf` i blok `video_conf`: brak providera na serwerze.
- E2EE end-to-end: `E2E_Enable=false`, ustawień globalnych nie wolno zmieniać.
- UiKit interakcje i modale: brak aplikacji; prywatne aplikacje zablokowane (`privateApps.max=0`), marketplace wymaga rejestracji w chmurze.
- Push dla własnej aplikacji: czy przy wyłączonym gatewayu wymagana jest rejestracja w Cloud i czy własne FCM liczą się do limitu 10k [dok: strona sama tego nie rozstrzyga].
- ~~Nazwy preferencji użytkownika~~: potwierdzone w kodzie (CMP-01, RL-04, PRF-06). Pełna lista kluczy: `alsoSendThreadToChannel autoImageLoad collapseMediaByDefault convertAsciiEmoji desktopNotificationRequireInteraction desktopNotifications displayAvatars emailNotificationMode enableAutoAway hideRoles hideUsernames idleTimeLimit muteFocusedConversations newMessageNotification newRoomNotification notificationsSoundVolume pushNotifications saveMobileBandwidth sendOnEnter showThreadsInMainChannel sidebarDisplayAvatar sidebarGroupByType sidebarSectionsOrder sidebarShowFavorites sidebarShowUnread sidebarSortby sidebarViewMode themeAppearence unreadAlert useEmojis` (i inne) [kod: `accounts.ts`].
- ~~Endpointy `chat.ignoreUser`, `channels.convertToTeam`, `/api/apps/actionButtons`, `custom-sounds.list`, `rooms.autocomplete.channelAndPrivate`, `livechat/agent.status`~~: potwierdzone przez weryfikację (metody w tabelach). Nadal niepotwierdzone: `roles.list` jako źródło do bramkowania (endpoint działa [serwer]), `/emoji-custom/<name>.<ext>` (nieistniejąca nazwa i tak daje 200, więc nie da się nim sprawdzić istnienia emoji [serwer]).
- Składnia operatorów wyszukiwania `chat.search` w `defaultProvider`.
- Dokładna reguła ukrywania linku `[ ](permalink)` w cytatach (web/mobile).
- Wiadomości systemowe `ujt`, `user-added-room-to-team`, `wm`, `ut`: kiedy serwer 9.1.2 je tworzy (na żywo nie powstały).

---

## Weryfikacja (niezależna, 2026-12-22)

Metoda: własne wywołania na serwerze 9.1.2 (użytkownicy `r-verify-u1`, `r-verify-u2`, pokój `r-verify-md`, dyskusja `r-verify-disc`), własny klient DDP (Node, WebSocket), odczyt kodu `server/`, `mobile/` i pub.dev/docs. Skrypty leżą poza repo. Tokeny unieważnione (`logout`, `removeOtherTokens` tylko dla własnych `r-verify-*`).

**Potwierdzone (✔) / poprawione (✎):**
1. ✔ `licenses.info`: `activeModules:[]`, `hasValidLicense:false`, `privateApps.max=0`, `marketplaceApps.max=5`; zwykły użytkownik dostaje `limits:{}` [serwer].
2. ✔ `chat.getMessageReadReceipts`, `sessions/list`, `/api/experimental/rooms.setCategory` → 400 `error-action-not-allowed`; `/api/v1/experimental/...` → 404 [serwer].
3. ✔ `licenses.isEnterprise` → 404 [serwer].
4. ✔ 32 typy węzłów md = klucze `Types` w `definitions.ts` (12 bloków + 14 inline + 6 podrzędnych); ✎ dopisano martwy typ `BLOCKQUOTE` [kod].
5. ✔ Każda linia to osobny `PARAGRAPH`; `a\n\nb` → 1 `LINE_BREAK`, `a\n\n\nb` → 2 [serwer].
6. ✔ Offsety `fallback` w UTF-16: `"👨‍👩‍👧 ż <t:1700000000:R>"` → `[11,27]` [serwer].
7. ✔ Goła domena → `src:"//rocket.chat"`; e-mail → `mailto:` [serwer].
8. ✔ Nieistniejący `@user` i `:emoji:` to węzły `MENTION_USER`/`EMOJI` [serwer].
9. ✔ `CODE` bez języka → `language:"none"`; niedomknięty blok jest domykany w `msg` [serwer, kod `utils.ts:49`].
10. ✔ `#####` to tekst, `####` to `HEADING level 4`; `***` to tekst, `---` to `HORIZONTAL_RULE` z `fallback` [serwer].
11. ✔ `> - punkt` → `QUOTE` z tekstem `"- punkt"`; `:) <3` → `BIG_EMOJI`; 4 emoji → paragraf; `$y$` zostaje tekstem przy `Katex_Dollar_Syntax=false` [serwer].
12. ✔ ISO z `Z` w `<t:…>` nie jest rozpoznawane, ISO z offsetem tak [serwer].
13. ✎ `COLOR`: wyjaśniona reguła `!AnyText` (wcześniej „niewyjaśnione”) [kod, serwer].
14. ✎ `IMAGE.label` ma typ `Markup`; alt z markupem daje `LINK` zamiast `IMAGE` [kod, serwer].
15. ✔ Brak `md` w: pliku bez tekstu, `message_pinned` (i w jego załączniku), `discussion-created` (i w załączniku), E2EE; cytat z permalinku ma `attachments[0].md` [serwer].
16. ✔ `rooms.upload` → 404; `rooms.media` + `rooms.mediaConfirm` działa; opis obrazka → `image_alt`, opis pliku → `description` + `descriptionMd`, `format:"TXT"` [serwer].
17. ✔ Pliki: bez auth 403, nagłówki / query `rc_uid&rc_token` / cookie → 200; `?download` → `Content-Disposition: attachment` [serwer].
18. ✔ `/avatar/<user>?format=png` → `image/svg+xml` [serwer].
19. ✎ `rooms.history`: domyślne `showThreadMessages=true` zwraca odpowiedzi w wątku bez `tshow` [serwer, kod].
20. ✔ Odpowiedzi bez `tshow` nie występują w `channels.history` [serwer].
21. ✔ DDP: typing `[username, ["user-typing"], {}]`, `[]` jest przekazywane; `deleteMessage` `[{_id}]`; odpowiedź w wątku przez `stream-room-messages` z `tmid`; `<uid>/notification` z `title`, `text`, `payload` [serwer].
22. ✔ Duplikat `_id` → 400 `"Cannot read properties of undefined (reading 'u')"`; 5001 znaków → 400 `error-message-size-exceeded` [serwer].
23. ✔ Ustawienia z 2.2 (próbka 20 pozycji, m.in. `Katex_*`, `Unread_Count*`, `FileUpload_*`, `DirectMesssage_maxUsers=8`, `Message_QuoteChainLimit=2`); `Message_ShowEditedStatus`, `Jitsi_Enabled` → 400 [serwer].
24. ✔ `Push_request_content_from_server`: `enterprise:true, invalidValue:false, modules:['push-privacy']`, a odczyt daje `true` [kod `settings/push.ts:124-128`, serwer].
25. ✎ Limit 10 000 pushy dotyczy gatewaya; gateway wymaga `Register_Server && Cloud_Service_Agree_PrivacyTerms` [dok, kod].
26. ✔ Presence: `MAX_CONNECTIONS=200`, wyłączane bez `unlimited-presence` (lub `scalability`) [kod `ee/packages/presence/src/Presence.ts:17,188,438`].
27. ✔ Brak Web Push: `vapid`/`pushManager` nie występują w `server/` (jedyne trafienie to pole `webpush` w `fcm.ts`) [kod].
28. ✔ UiKit: 28 bloków; ✎ elementów jest 33, nie 34 [kod].
29. ✔ / ✎ Endpointy wcześniej [niepotwierdzone]: `chat.ignoreUser` (GET), `channels.convertToTeam` (POST), `/api/apps/actionButtons` (GET `[]`), `custom-sounds.list`, `rooms.autocomplete.channelAndPrivate`, `livechat/agent.status` (POST), `users.autocomplete`, `roles.list` [serwer]. ✎ `users.requestDataDownload` to GET.
30. ✔ Istnienie ok. 100 endpointów z tabel (`rooms.*`, `chat.*`, `teams.*`, `users.*`, `subscriptions.*`, `e2e.*`, `im.*`, `moderation.reportUser`, `loginCode.redeem`, invite) sprawdzone sondą: żaden poza `users.requestDataDownload` (POST) nie zwraca 404 [serwer].
31. ✎ `currentPassword` w `users.updateOwnBasicInfo` to SHA-256 hex [kod]; ✎ dodano pułapkę 16 o 2FA z hasłem.
32. ✔ `settings.public` = 370 pozycji, `commands.list` = 28 [serwer].
33. ✔ Moduły licencji w `LicenseModule.ts` (28 pozycji; tabela 2.1 nie wymienia m.in. `voip-enterprise`, `hide-watermark`, `scalability`, `teams-mention`. `teams-mention` występuje tylko w testach, a wzmianki zespołów działają w CE [kod: `server/lib/messaging/mentions/Mentions.ts`]) [kod].
34. ✔ Brak haseł i tokenów w `docs/` i `test/fixtures/`: hasła z `.env` nie występują, tokeny w fixtures to `<REDACTED>`/`<redacted>`, brak 43-znakowych tokenów RC, kluczy prywatnych PEM ani tokenów GitHub/Google [lokalny grep].

**Nie sprawdzone (pozostają jak u autora):** kształt `deleteMessageBulk`; strumień presence; `videoconf`/`video_conf` (brak providera); operatory `chat.search`; reguła ukrywania `[ ](permalink)` w web; kiedy powstają `ujt`, `user-added-room-to-team`, `wm`, `ut`; kolumny M/W/D (parytet z oficjalnymi klientami: tylko pojedyncze próbki kodu); trudności i etapy (to oceny, nie fakty); klucze i18n z 4.5 (sprawdzone wybiórczo przez fixtures `sys-*`, bez odczytu `registrations/*.ts` dla każdego typu); OAuth/SAML (`loginCode.redeem` tylko istnieje).
