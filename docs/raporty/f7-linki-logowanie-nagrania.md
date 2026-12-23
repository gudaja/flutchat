# f7-linki-logowanie-nagrania: linki systemowe, logowanie zewnętrzne, wersja serwera, nagrania głosowe

Gałąź `pc2/f7-linki-logowanie-nagrania`. Funkcje: SYS-04, KS-10, KS-11, KS-12, MED-07. Sama logika
bez wyglądu: nie ruszałem ekranów, `lib/src/app`, `session`, `login`, `room*`, `notifications`,
`desktop`, `lib/l10n` ani pakietów `rc_ui`, `rc_data`, `rc_e2ee`. Nowe katalogi: `lib/src/links`,
`lib/src/external_login`, `lib/src/server_support`, `lib/src/voice` i ich testy. Nowe pliki w
`rc_core` i `rc_rest` opisuje osobny blok na końcu. Pliki platform zmieniłem tylko dla linków,
powrotu logowania i mikrofonu.

Nowe zależności: `app_links` 7.2.2, `flutter_web_auth_2` 6.1.0, `record` 7.2.0 (dozwolone) oraz
`webcrypto` 0.6.4 w głównym `pubspec.yaml`. `webcrypto` to nie jest nowa biblioteka: używa jej już
przyjęty `rc_e2ee`. Zlecenie wymaga podpisu „tylko istniejącymi przyjętymi bibliotekami”, więc
dopisałem ją tylko jako bezpośrednią zależność aplikacji.

## Co zrobione

| Funkcja | Stan | Gdzie |
|---|---|---|
| SYS-04 linki `rocketchat://`, `go.rocket.chat`, adresy serwera | zrobione, zimny start i druga kopia sprawdzone na Linuksie | `lib/src/links/` |
| KS-10/KS-11 logowanie zewnętrzne (OAuth, SAML, CAS), 2FA, nazwa po pierwszym logowaniu | zrobione; pełna droga sprawdzona na atrapie dostawcy, powrót w oknie WebKitGTK na Linuksie | `lib/src/external_login/` |
| KS-12 `supportedVersions` z podpisem RS256 | zrobione, prawdziwy podpis z serwera testowego sprawdzony | `lib/src/server_support/` |
| MED-07 nagrania głosowe | zrobione; wysyłka m4a i webm sprawdzona na serwerze, sam mikrofon nie (brak urządzenia) | `lib/src/voice/` |

## Wyniki

- `tool/check.sh --live` (z `RC_URL=http://127.0.0.1:3000` i `RC_TEST_PASSWORD` z
  pliku `.env` serwera testowego): **wszystkie kroki OK** (format, analyze, testy 7 pakietów razem z live).
  Przy pierwszym przebiegu raz nie przeszedł `rc_data/test/live_limit_test.dart` (limit subskrypcji
  liczony w czasie, przy równoległym obciążeniu). Tego pakietu nie zmieniałem. Sam test przeszedł,
  a cały następny przebieg był czysty.
- `flutter build linux --debug`: OK. `flutter build web`: OK.
- Nowe testy: `test/links` 64, `test/external_login` 40 jednostkowych + 3 live,
  `test/server_support` 16, `test/voice` 31 jednostkowych + 1 live,
  `packages/rc_rest/test/external_auth_api_test.dart` 10. Wszystkie przechodzą.
- Sprawdzenia na własnym Xvfb (skrypty w `test/helpers/`, każdy ma własną aplikację testową):
  - `linux_links_check.sh` (aplikacja `linux_links_app.dart`): zimny start z linkiem w argumencie
    trafia do kolejki. Druga kopia z linkiem kończy się kodem 0, a link dochodzi do pierwszej kopii.
    Druga kopia bez linku też kończy się kodem 0. **5/5 OK.**
  - `linux_web_auth_check.sh` (aplikacja `linux_web_auth_app.dart`): `flutter_web_auth_2` otwiera
    okno WebKitGTK, strona przekierowuje skryptem do `rocketchat://auth`, aplikacja dostaje adres
    i składa `{resume}`. Token z atrapy nie pojawia się w wyjściu aplikacji. **3/3 OK.**
  - Istniejący `linux_single_instance_check.sh` po zmianie runnera Linuksa: **8/8 OK** (zasobnik,
    druga kopia, zamknięcie okna).
- Testy live:
  - `test/external_login/external_login_live_test.dart`:
    - `/api/info` serwera 9.1: podpis listy wersji przyjęty kluczem Rocket.Chat, wynik inny niż
      `unknown`;
    - `settings.oauth` czytelne (pusta lista, serwera nie konfigurowałem);
    - pełna droga OAuth: atrapa dostawcy i strony `/oauth` serwera, a `/api` idzie do prawdziwego
      serwera. Token wznowienia pochodzi z logowania hasłem. Na końcu wylogowanie i sprawdzenie, że
      token już nie działa.
  - `test/voice/voice_live_test.dart`: nagranie (atrapa silnika, pliki z `ffmpeg` w
    `test/fixtures/voice/`) idzie istniejącą wysyłką `UploadManager`. Serwer zwraca załącznik z
    `audio_url` i `audio_type` = `audio/mp4` (m4a) albo `audio/webm` (webm/opus). Dla obu
    formatów, we własnej grupie, która jest usuwana na końcu.

Testy, które zawiodłyby bez zmian (wybrane): token nie trafia do `toString` linku ani stanu, odrzucony
host w powrocie logowania, zmieniony JWT nie przechodzi podpisu, plik tymczasowy usunięty także po
błędzie odczytu i po przerwaniu, druga kopia przekazuje link (skrypt Xvfb).

## Decyzje (podjęte samodzielnie)

### Linki (SYS-04)
- **Schemat `rocketchat://` zarejestrowany na wszystkich platformach.** Serwer na sztywno przekierowuje
  do niego po logowaniu OAuth i SAML, więc innego wyboru nie ma. Skutek: konflikt z oficjalną aplikacją
  Rocket.Chat na tym samym urządzeniu (system zapyta, czym otworzyć).
- Jedna czysta funkcja `parseDeepLink` rozpoznaje wszystkie trzy formy. Zaproszenia korzysta z
  istniejącego `parseInviteLink` (`lib/src/account_access/invite_link.dart`), adresy pokoi z
  istniejącego `MessageLinks.parse`. Nie powstał drugi parser.
- Zasady zgody jak w RN (`parseDeepLinking` + potwierdzenia), tylko ostrzej:
  - `auth` zawsze wymaga potwierdzenia, także dla znanego serwera;
  - nieznany serwer zawsze wymaga zgody na dodanie;
  - `room` i `conference` czekają na zalogowanie na serwerze z linku;
  - `invite` nie czeka (zaproszenie obsługuje ekran zaproszenia).
- Kolejka ma limit 10 linków, a powtórzony link jest pomijany (obrona przed zalewem linków ze strony).
  Linki dłuższe niż 4096 znaków, z powtórzonymi parametrami, z hostem spoza ASCII, z danymi
  logowania w hoście lub z `..` są odrzucane.
- Stary link `oauth?credentialToken&credentialSecret` (Meteor sprzed 6.x) i `shareextension`: ignorowane.
- Android: `rocketchat://auth` obsługuje `CallbackActivity` z `flutter_web_auth_2`. Link `auth`
  przysłany bez trwającego logowania (np. ze strony) przepada, a do `app_links` nie trafia. Na Androidzie
  link `auth` z systemu nie działa więc w ogóle, i taki wybór uważam za bezpieczniejszy. Na pozostałych
  platformach idzie normalnie do kolejki i zawsze wymaga zgody.
- Linux: runner ma `G_APPLICATION_HANDLES_COMMAND_LINE | HANDLES_OPEN`, a `local_command_line`
  zwraca `FALSE`. Dzięki temu argumenty idą do pierwszej kopii przez D-Bus (wymóg `app_links`).
  Istniejąca obsługa jednej kopii (`FLUTCHAT_SINGLE_INSTANCE`, zasobnik) dalej działa, co pokazuje
  test. Plik `linux/packaging/io.github.gudaja.flutchat.desktop` rejestruje
  `x-scheme-handler/rocketchat` (`Exec=flutchat %u`). Instalację pakietu zostawiam etapowi publikacji.
- Windows: `SendAppLinkToInstance()` w gałęzi „mutex już istnieje” w `main.cpp`. Rejestracja schematu
  w rejestrze należy do instalatora (msix/inno) i jej nie robiłem. Budowania na Windows tu nie ma.

### Logowanie zewnętrzne (KS-10/KS-11)
- **RC 9.x prowadzi OAuth po stronie serwera** (Passport + PKCE):
  1. `{serwer}/oauth/{dostawca}?loginClient=desktop|mobile` → dostawca → `{Site_Url}/_oauth/{p}`;
  2. potem `/home?loginCode=…`: klient web wymienia kod i przekierowuje do
     `rocketchat://auth?host&token&userId`;
  3. aplikacja wymienia token przez `POST /api/v1/login {resume}` (ta sama droga co reszta logowania).

  Serwer sam pilnuje `state` i PKCE, więc klient nie ma własnego `state` do sprawdzenia. „Losowy
  state” ze zlecenia realizują dwie rzeczy:
  - powiązanie z próbą: wynik czeka na konkretne wywołanie `flutter_web_auth_2`, a odpowiedź
    przerwanej próby jest pomijana;
  - sprawdzenie, że host w linku powrotu to nasz serwer albo jego `Site_Url`. Token idzie zawsze
    pod adres serwera, nigdy pod adres z linku.

  Losowy `credentialToken` (`randomToken`, `Random.secure`) idzie tylko w SAML, w adresie
  `/_saml/authorize/{p}/{token}`. Serwer i tak wraca z własnym nowym tokenem.
- 2FA dla OAuth obsługuje formularz strony serwera. Krok `twoFactor` w cubicie dotyczy wymiany, która
  zwróci `totp-required` (SAML, link `auth`).
- CAS: strona `/_cas/` serwera nie wraca do aplikacji (postMessage do okna web). Używam `/home?loginClient=`,
  czyli strony logowania serwera, która po zalogowaniu przekierowuje do aplikacji. **Niesprawdzone.**
  `LoginService.browser` (każda metoda serwera w przeglądarce) działa tak samo.
- Nazwa użytkownika po pierwszym logowaniu: propozycja z `users.getUsernameSuggestion`, sprawdzenie
  wzoru (`ProfileRules`), `usernameAvailable` i zapis istniejącym `updateProfile(ProfileChange(username:))`.
  Rezygnacja i zamknięcie cubitu wylogowują sesję bez nazwy na serwerze.
- Web: logowanie zewnętrzne niedostępne (`isSupported == false`, problem `unsupported`). Okno z innej
  domeny nie odda wyniku, a serwer i tak wraca do `rocketchat://`.
- Pomijam `hideButtonOnMobile` i kolory przycisków z serwera, bo wygląd jest tylko z motywu.
  Usługa `ldap` nie jest logowaniem w przeglądarce, więc też ją pomijam.

### Wersja serwera (KS-12)
- Podpis RS256 sprawdza `webcrypto` (`RsassaPkcs1V15PublicKey.importSpkiKey`). Klucz publiczny
  Rocket.Chat jest wzięty z RN (`SIGNED_SUPPORTED_VERSIONS_PUBLIC_KEY`).
- Algorytm jak w RN `checkSupportedVersions`, plus próg ostrzeżenia 30 dni (`ending` z liczbą dni).
- Tylko lista z `/api/info`. Nie pobieram `releases.rocket.chat` (wysłałoby to identyfikator
  serwera) i nie wbudowuję listy, bo starzałaby się z aplikacją.
- Każdy błąd daje `unknown`: brak listy, zły podpis, inny `alg`, błąd sieci. To nigdy nie blokuje,
  tylko ewentualnie ostrzega.

### Nagrania (MED-07)
- **Format:**
  - natywnie m4a (AAC-LC, `audio/mp4`, 44,1 kHz, 64 kb/s, mono), jak RN (`.m4a`);
  - w przeglądarce webm/opus (`audio/webm`, Chrome/Firefox);
  - na końcu zapasowo wav.

  Wybór idzie przez `isEncoderSupported`. Serwer przyjął i oznaczył jako dźwięk zarówno m4a,
  jak i webm (test live). Oryginalny klient web nagrywa mp3 (lame), ale odtwarza wszystko, co
  odtworzy element `<audio>`. m4a odtwarza wszędzie, webm/opus nie odtworzy na starszym Safari.
- Plik tymczasowy powstaje w osobnym katalogu `flutchat-voice-*` i zawsze jest usuwany: po
  odczycie, po przerwaniu i po błędzie. Do tego `sweepVoiceTemp()` przy starcie usuwa resztki
  starsze niż godzina (np. po zabiciu procesu). Wynik trzymam w pamięci jako `BytesMediaSource`,
  bo przy limicie 10 minut to około 5 MB.
- Limity: 10 min (potem nagrywanie samo się kończy i wynik zostaje), minimum 1 s, rozmiar z
  `FileUpload_MaxFileSize` (zatrzymanie przy 95%).
- Tło aplikacji kończy nagranie, a wynik czeka na powrót. Zamknięcie pokoju (`close`) przerywa
  nagranie i usuwa plik.
- Trwała odmowa mikrofonu: `record` jej nie zgłasza. Przyjmuję ją, gdy odmowa przyszła szybciej niż
  300 ms (system nie pokazał okna) albo na iOS/macOS (drugi raz system już nie pyta).
  **To przybliżenie, niesprawdzone na urządzeniach.**

## Klasy dla autora ekranów

### Linki: `lib/src/links/`
- `parseDeepLink(String, {knownServers}) → DeepLink?`: rozpoznaje link. Klasy wyniku:
  - `AuthDeepLink`: `kind` (resume/saml), `userId`; sekret tylko przez `secret`;
  - `RoomDeepLink`: `kind`, `name`, `rid`, `messageId`, `threadId`;
  - `InviteDeepLink`: `invite`;
  - `ConferenceDeepLink`: `callId`, `url`.

  Każdy wynik ma `server`, `isKnownServer`, `knownServer` i `target`.
- `LinkQueueCubit(knownServers: () => …, loggedInServer:)`, metody:
  - `attach(AppLinksSource())`: wywołać jak najwcześniej, przed `runApp`;
  - `open(raw)`: dla wklejonego linku;
  - `confirm(id)`, `reject(id)`: odpowiedź na pytanie;
  - `complete(id)`: link obsłużony;
  - `sessionChanged(Uri?)`: po każdej zmianie konta.

  Stan: `prompt` (jest pytanie, jego `step`: `confirmServer` albo `confirmLogin`), `ready` (link do
  obsłużenia: nawigacja do pokoju, ekran zaproszenia, `ExternalLoginCubit.loginWithLink`, otwarcie
  `ConferenceDeepLink.url`), `invalid` (licznik odrzuconych, np. do krótkiego komunikatu).
- `KnownServer(baseUrl, siteUrl:)`, `sameServer`, `linkServer`: pomocniki adresów.

### Logowanie zewnętrzne: `lib/src/external_login/`
- `ExternalLoginCubit(api: DioExternalAuthApi(), authenticator: const FlutterWebAuthenticator(),
  baseUrl:, onSession: sessionCubit.signIn, restFor: DioRestApi.new, settings:)`, metody:
  - `loadServices()`: przyciski;
  - `start(service)`, `loginWithLink(link)`;
  - `submitCode(code)`: 2FA, sposób w `state.method`;
  - `submitUsername(name)`: podpowiedź w `state.usernameSuggestion`;
  - `cancel()`.

  `state`:
  - `step`: idle/loading/choosing/browser/exchanging/twoFactor/username/done;
  - `services`, `service`, `problem`, `failure`, `busy`.

  `isSupported`: na web ukryć przyciski.
- `LoginService`: `kind` (oauth/saml/cas/browser), `name`, `label` (tekst z serwera dla usług
  własnych), `custom`. Ikony wbudowanych dostawców (apple, github, gitlab, google, nextcloud) dobiera
  ekran po `name`.

### Wersja serwera: `lib/src/server_support/`
- `ServerSupportCubit(ServerSupportChecker(api: DioExternalAuthApi()))`, `check(baseUrl)` po
  połączeniu. Stan `VersionSupport`:
  - `status`: supported/ending/unsupported/unknown;
  - `remainingDays`, `expiration`;
  - `message` (tytuł, podtytuł, opis, link z serwera) i `text(key, language:, version:, domain:)`:
    tłumaczenia z podpisanej listy z podstawieniem `{{instance_version}}`, `{{instance_domain}}`
    i `{{remaining_days}}`.

  Baner tylko przy `ending` i `unsupported`, zawsze z możliwością zamknięcia.

### Nagrania: `lib/src/voice/`
- `VoiceRecorderCubit(RecordVoiceEngine(), limits: VoiceLimits.of(settings))`, metody:
  - `start()`, `stop()`, `cancel()`;
  - `take()`: zwraca `VoiceRecording` z `source` i `duration` i czyści wynik;
  - `discard()`;
  - `onAppLifecycle(state)`.

  `state`:
  - `step`: idle/requestingPermission/recording/finishing/recorded;
  - `elapsed`, `level` (0–1, do wskaźnika);
  - `problem`: permissionDenied/permissionPermanentlyDenied/unavailable/tooShort/tooLarge/
    interrupted/limitReached;
  - `recording`.
- `voiceRecordingAllowed(settings, direct:)`: czy pokazać przycisk (`Message_AudioRecorderEnabled`,
  `FileUpload_Enabled`, `FileUpload_Enabled_Direct`).
- `sweepVoiceTemp()`: raz przy starcie aplikacji.

## Teksty potrzebne w l10n (pl / en)

| Klucz (propozycja) | pl | en |
|---|---|---|
| linkConfirmServerTitle | Otworzyć link z innego serwera? | Open a link from another server? |
| linkConfirmServerBody | Link prowadzi do serwera {host}, którego nie ma na liście. Dodać go? | This link points to {host}, which is not on your list. Add it? |
| linkConfirmLoginTitle | Zalogować się z linku? | Sign in from a link? |
| linkConfirmLoginBody | Link zaloguje cię na {host}. Kontynuuj tylko, jeśli sam(a) go otworzyłeś(-aś). | This link will sign you in to {host}. Continue only if you opened it yourself. |
| linkWaitingForLogin | Zaloguj się na {host}, aby otworzyć link | Sign in to {host} to open the link |
| linkInvalid | Nieprawidłowy link | Invalid link |
| linkOpen / linkReject | Otwórz / Anuluj | Open / Cancel |
| externalLoginContinueWith | Kontynuuj przez {service} | Continue with {service} |
| externalLoginOtherMethod | Inna metoda logowania w przeglądarce | Other sign-in method in browser |
| externalLoginWaiting | Dokończ logowanie w oknie przeglądarki | Finish signing in in the browser window |
| externalLoginUnsupported | Logowanie przez zewnętrzne usługi nie jest dostępne w przeglądarce | Sign-in with external services isn't available in the browser |
| externalLoginServicesUnavailable | Nie udało się pobrać metod logowania | Couldn't load sign-in methods |
| externalLoginBrowserUnavailable | Nie można otworzyć okna logowania | Can't open the sign-in window |
| externalLoginCancelled | Logowanie przerwane | Sign-in cancelled |
| externalLoginInvalidCallback | Serwer zwrócił nieprawidłową odpowiedź | The server returned an invalid response |
| externalLoginHostMismatch | Odpowiedź przyszła z innego serwera i została odrzucona | The response came from a different server and was rejected |
| externalLoginRejected | Serwer odrzucił logowanie | The server rejected the sign-in |
| externalLoginSessionOpen | Nie udało się otworzyć konta | Couldn't open the account |
| usernameTitle | Wybierz nazwę użytkownika | Choose a username |
| usernameEmpty / usernameInvalid / usernameTaken | Podaj nazwę / Niedozwolone znaki w nazwie / Ta nazwa jest zajęta | Enter a username / Username contains invalid characters / This username is taken |
| serverSupportEnding | Wsparcie wersji serwera kończy się za {days, plural, one{# dzień} few{# dni} many{# dni} other{# dnia}} | Support for this server version ends in {days, plural, one{# day} other{# days}} |
| serverSupportUnsupported | Ta wersja serwera nie jest już wspierana. Poproś administratora o aktualizację. | This server version is no longer supported. Ask your administrator to update it. |
| serverSupportLearnMore | Więcej informacji | Learn more |
| voiceRecord / voiceStop / voiceCancel / voiceSend | Nagraj wiadomość głosową / Zatrzymaj / Anuluj / Wyślij | Record voice message / Stop / Cancel / Send |
| voicePermissionDenied | Potrzebny dostęp do mikrofonu | Microphone access is needed |
| voicePermissionPermanentlyDenied | Dostęp do mikrofonu jest wyłączony. Włącz go w ustawieniach systemu. | Microphone access is off. Turn it on in system settings. |
| voiceUnavailable | Nagrywanie niedostępne na tym urządzeniu | Recording isn't available on this device |
| voiceTooShort | Nagranie jest za krótkie | The recording is too short |
| voiceTooLarge / voiceLimitReached | Osiągnięto limit rozmiaru / Osiągnięto limit czasu nagrania | Size limit reached / Recording time limit reached |
| voiceInterrupted | Nagrywanie przerwane | Recording interrupted |

Opis mikrofonu w systemie (`NSMicrophoneUsageDescription` w iOS/macOS `Info.plist`) jest na razie
tylko po polsku („Flutchat używa mikrofonu do nagrywania wiadomości głosowych.”). Wersja angielska
(„Flutchat uses the microphone to record voice messages.”) trafi do `InfoPlist.strings` na etapie
publikacji. Nazwa pliku nagrania jest stała, polska (`nagranie-RRRR-MM-DD_GG-mm-ss.m4a`,
`voiceFileName`). Jeśli ma być tłumaczona, `voiceFileName` i cubit potrzebują parametru z
przedrostkiem (mała zmiana).

## Plan podłączenia

1. `main.dart`:
   - przed `runApp`: `final links = AppLinksSource();` i
     `LinkQueueCubit(knownServers: …z SessionStore…)..attach(links)`, bo zimny start daje link
     od razu;
   - też `unawaited(sweepVoiceTemp())`.
2. Kolejkę linków udostępnić w `FlutchatApp`:
   - przy każdej zmianie `SessionCubit` wywołać `queue.sessionChanged(session?.baseUrl)`;
   - nasłuch `prompt` pokazuje okno potwierdzenia;
   - nasłuch `ready` nawiguje albo woła `ExternalLoginCubit.loginWithLink`, a potem
     `queue.complete(id)`.
3. Ekran logowania: `ExternalLoginCubit` na serwer (jak `LoginCubit`), `loadServices()` po wejściu,
   a przy `done` nawigacja jak po zwykłym logowaniu (sesję otwiera `onSession`).
4. Po wejściu na konto: `ServerSupportCubit.check(baseUrl)` i baner w powłoce.
5. Pokój: `VoiceRecorderCubit` żyje razem z ekranem pokoju (zamknięcie przerywa nagrywanie), a
   `AppLifecycleListener(onStateChange: cubit.onAppLifecycle)`. Wysyłka:
   `uploadsCubit.add([recording.source])` (cubit wysyłek pokoju albo wątku).

## Pakiety systemowe (Linux)

- Budowanie:
  - `libwebkit2gtk-4.1-dev` i `libsoup-3.0-dev` (dla `desktop_webview_window`, z którego korzysta
    `flutter_web_auth_2`);
  - jak dotąd `libgtk-3-dev`.

  Tu zainstalowane: webkit2gtk-4.1 2.52.6, libsoup-3.0 3.6.6, gtk 3.24.52.
- Uruchamianie:
  - `libwebkit2gtk-4.1-0` (okno logowania);
  - dla nagrań `record` na Linuksie potrzebuje programów `parecord` i `pactl` (pakiet
    `pulseaudio-utils`, działa też z PipeWire przez `pipewire-pulse`) oraz `ffmpeg`.

  **`parecord` i `pactl` nie są tu zainstalowane**, więc nagrywania na Linuksie nie sprawdziłem.
  `record_linux` sprawdza kodeki bez uruchamiania programów i zawsze zgłasza zgodę na mikrofon.
  Brak `parecord` wychodzi więc dopiero przy starcie (`ProcessException`, z którego
  `RecordVoiceEngine` robi `unavailable`) albo jako zatrzymanie w trakcie (`interrupted`). Tego
  przypadku nie uruchamiałem. `ffmpeg` jest (8.0.1).
- Sprawdzenia: `Xvfb`, `dbus-run-session` (są).

## Czego nie zrobiono / nie sprawdzono

- Prawdziwy dostawca OAuth, SAML i CAS: nie konfigurowałem ich na serwerze testowym (zakaz zmian
  ustawień). Pełną drogę OAuth sprawdziła lokalna atrapa, która odtwarza trasy Passport serwera
  9.1.2. SAML: tylko jednostkowo (adres, wymiana `{saml: true, credentialToken}`). CAS:
  niesprawdzony.
- Powrót logowania na Androidzie (Auth Tab, `CallbackActivity`), iOS, macOS i Windows: tylko
  konfiguracja, bez uruchomienia (brak urządzeń i budowania). Na Linuksie sprawdzony na Xvfb.
- Zamknięcie okna logowania przez użytkownika (`PlatformException('CANCELED')` z
  `flutter_web_auth_2` → `WebAuthCancelled`): to mapowanie w `FlutterWebAuthenticator` nie ma testu,
  bo wtyczki nie da się podmienić bez jej pakietu interfejsu. Reakcję cubitu na `WebAuthCancelled`
  sprawdza test na atrapie.
- Mikrofon: żadna platforma nie nagrywała naprawdę (brak urządzenia, na Linuksie brak `parecord`).
  Uprawnienia, poziom, limity i pliki tymczasowe sprawdziłem na atrapie `AudioRecorder` z
  prawdziwymi plikami. Wykrywanie trwałej odmowy to przybliżenie.
- Web: `stop()` z `record` daje adres blob, który `voice_files_web.dart` czyta przez `fetch`.
  Skompilowane, ale nie uruchomione w przeglądarce.
- Rejestracja schematu na Windows (rejestr, instalator) i instalacja pliku `.desktop` na Linuksie:
  etap publikacji.
- Ponowne wysłanie kodu 2FA e-mailem przy SAML: nieobsługiwane (wymiana nie ma hasła do ponowienia).

## Blok `rc_core` / `rc_rest`

- `packages/rc_core/lib/src/contracts/external_auth.dart` (nowy) i eksport w `rc_core.dart`.
  Kontrakt `RcExternalAuthApi`:
  - `serverInfo(baseUrl)`: `/api/info`;
  - `loginServices(baseUrl)`: `settings.oauth`;
  - `loginWithCredential(baseUrl, credential, {twoFactorCode})`: `POST login` z
    `{resume}` / `{saml, credentialToken}` i ewentualnym `code`;
  - `usernameSuggestion(session)`.

  Osobny kontrakt zamiast metod w `RcServerApi`, żeby nie zmieniać istniejących klas i ich atrap.
- `packages/rc_rest/lib/src/external_auth_api.dart` (nowy) i eksport `DioExternalAuthApi`:
  - implementacja na istniejącym `RcHttp` (te same błędy, 429, 2FA);
  - `me` bez `username` daje pustą nazwę, co uruchamia krok wyboru nazwy;
  - błąd 400 propozycji nazwy daje `null`.

  Testy: `packages/rc_rest/test/external_auth_api_test.dart` (10).
