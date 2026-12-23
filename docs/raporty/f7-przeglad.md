# f7-przeglad: przegląd linków, logowania zewnętrznego, wersji serwera i nagrań

Gałąź `pc2/f7-przeglad`. Przegląd scalenia „Linki systemowe, logowanie zewnętrzne, wersja serwera
i nagrania głosowe (logika)” (raport autora: `f7-linki-logowanie-nagrania.md`). Sprawdzałem kod,
źródła Rocket.Chat 9.1.2, aplikacji mobilnej (gałąź główna z 2026-12-22) i desktopowej, kod
wtyczek z pamięci podręcznej pub oraz żywy serwer testowy. Każdy błąd ma własny commit, a w nim
test, który bez poprawki nie przechodził (sprawdzone dla każdego).

## Wyniki

- `tool/check.sh --live` (`RC_URL` serwera testowego, hasło z jego `.env`): **wszystkie kroki OK**
  (format, analyze, testy 7 pakietów razem z testami live).
- Testy obszaru po przeglądzie: `test/links` 73 (było 64), `test/external_login` 48 + 3 live
  (było 40), `test/server_support` 26 (było 16), `test/voice` 39 + 1 live (było 31).
- Test losowy parsera (`test/links/deep_link_fuzz_test.dart`): 20 000 linków (szablony z
  podmienionymi hostami i parametrami, mutacje poprawnych linków, losowe znaki, w tym NUL, U+202E,
  kropki pełnej szerokości, linki na granicy 4096 znaków). Sprawdza, że parser nie rzuca, nie uznaje
  obcego hosta za znany i nie pokazuje tokenu w `toString`. Drugi test zalewa kolejkę 40 000
  linkami. Oba trwają poniżej sekundy.
- Sprawdzenia na żywo:
  - **Linux, Xvfb** (`test/helpers/linux_web_auth_check.sh`, rozszerzone): okno WebKitGTK,
    powrót `rocketchat://auth`, brak tokenu w wyjściu aplikacji. Nowy krok szuka tokenu strony
    serwera w profilu WebKit, także w UTF-16. Przed poprawką token był w `localstorage`, po niej
    **3/3 OK** (4/4 kroki w każdym przebiegu).
  - **Web, Chrome bez okna, sztuczny mikrofon** (nowe `test/helpers/web_voice_check.sh` i
    `web_voice_app.dart`): `record_web` nagrywa przez `RecordVoiceEngine` i `VoiceRecorderCubit`,
    treść jest czytana z adresu `blob:`. Wynik **8/8 OK**: webm/opus, nagłówek EBML, ok. 3 KB za
    1,5 s, dokładnie jeden adres `blob:`, zwolniony po odczycie, przerwanie wraca do początku.
  - **Linux bez `parecord`** (tu go nie ma; jednorazowy test z prawdziwym `RecordLinux` jako
    platformą `record`, plik usunięty po sprawdzeniu, bo wymaga importu pakietu spoza zależności):
    `VoiceRecorderCubit.start()` kończy się stanem `idle` z problemem `unavailable`, wyjątek
    silnika to `VoiceRecorderException: start nagrywania: PlatformException`, a w katalogu
    tymczasowym nie zostaje żaden katalog `flutchat-voice-*`.
  - **Dowiązania w `sweepVoiceTemp`** (doświadczenie w katalogu tymczasowym):
    - `Directory.list()` zgłasza dowiązanie do katalogu jako `Directory`;
    - `delete(recursive: true)` usuwa wtedy samo dowiązanie, a pliki celu zostają.

## Znalezione i poprawione

| # | Commit | Obszar | Błąd | Waga |
|---|---|---|---|---|
| 1 | `Linki: %ff…` | parser | `Uri.parse` przepuszcza `%ff`, a `queryParametersAll`/`pathSegments` rzucają `FormatException`. Link ze strony z takim parametrem wyrzucał wyjątek z `parseDeepLink`, a w nasłuchu `app_links` był to nieobsłużony błąd strumienia. Znalazł go test losowy. | średnia |
| 2 | `Linki auth: Site_Url…` | linki + logowanie | **Kradzież tokenu.** `Site_Url` podaje sam serwer. Serwer z listy z `Site_Url` = adres banku przejmował link `rocketchat://auth?host=bank…`: `knownServer` i `target` wskazywały na niego, a `loginWithLink` przyjmował link przez `matchesServer(siteUrl)`. Token banku szedł więc do złośliwego serwera, choć okno zgody pokazywało host banku. Taki link może wywołać dowolna strona: RC 9.1.2 (`useShareSessionWithOtherClients.ts`) na każdej stronie z `loginClient=desktop` sam przekierowuje do `rocketchat://auth` z tokenem zalogowanej przeglądarki. | wysoka |
| 3 | `Kolejka linków: zimny start…` | kolejka | `SecureSessionStore.readAll()` jest asynchroniczne, a link z zimnego startu był rozpoznawany raz, przy pustej liście serwerów. Skutki: znany serwer pytał o dodanie, a link z `secure=no` miał cel `http` zamiast zapisanego `https`. | średnia |
| 4 | `Logowanie zewnętrzne: rezygnacja…` | logowanie | Dwa wyścigi przy pierwszym logowaniu: (a) `cancel()` w trakcie pobierania propozycji nazwy, po czym spóźniona propozycja przywracała krok `username` (bez sesji, ekran utykał); (b) `cancel()` w trakcie `submitUsername`: sesja wylogowana, a cubit i tak zmieniał nazwę i otwierał sesję z unieważnionym tokenem. | średnia |
| 5 | `Nagrania: błąd startu…` | nagrania | Wyjątek spoza `VoiceRecorderException` (pełny dysk przy `createVoiceTarget`, `MissingPluginException` z `requestPermission`) zostawiał stan `requestingPermission`, w którym `start()` jest już zawsze pomijany. | średnia |
| 6 | `Nagrania: krótkie puste…` | nagrania | Szybkie dotknięcie (pusty plik z kodera) dawało `unavailable` („nagrywanie niedostępne na tym urządzeniu”) zamiast `tooShort`. | niska |
| 7 | `Nagrania: nowy start czeka…` | nagrania | `cancel()` w trakcie startu i od razu ponowny `start()`. Spóźnione `engine.cancel()` pierwszego startu zatrzymywało drugie nagranie: cubit pokazywał nagrywanie, nagrywarka stała, a plik pierwszego startu zostawał na dysku. | średnia |
| 8 | `Nagrania: zamknięcie cubitu zwalnia…` | nagrania | Nikt nie wołał `engine.dispose()` (silnik powstaje razem z cubitem), więc `AudioRecorder` wtyczki zostawał po każdym pokoju, w którym nagrywano. | niska |
| 9 | `Wersja serwera: niepodpisane dane…` | wersja | Ładunek JWT jest rozkładany przed sprawdzeniem podpisu, a parser robił `as String?`. Pole liczbowe zamiast tekstu dawało `TypeError`, `remainingDays` = 1e400 `UnsupportedError`, a zbyt długa wersja z `/api/info` `FormatException` w `int.parse`. `check()` kończył się wtedy nieobsłużonym błędem zamiast `unknown`. | średnia |
| 10 | `Wersja serwera: zmiana konta…` | wersja | Przy zmianie konta spóźniona odpowiedź poprzedniego serwera nadpisywała wynik nowego, a do tego czasu wisiał baner starego serwera. | niska |
| 11 | `Logowanie na Linuksie: token…` | logowanie | **Wyciek na dysk.** Okno logowania (`desktop_webview_window`) używa trwałego profilu WebKitGTK w katalogu danych aplikacji. Klient web RC zapisuje tam w `localStorage` token sesji, ten sam co w linku powrotu, więc token zostawał jawnie poza bezpiecznym magazynem. Następne logowanie przez stronę serwera (CAS, „inna metoda”) oddawało zapisaną sesję bez formularza. Pamięć podręczna HTTP trzymała adresy stron (po 2FA RC przechodzi na `/home?resumeToken=…`), a serwer nie wysyła `Cache-Control`. Poprawka: `clearAll` w kanale `desktop_webview_window` po każdej próbie i drugi raz po 3 s, bo WebKit dopisuje pamięć podręczną z opóźnieniem (sprawdzone na Xvfb). | wysoka |
| 12 | `Nagrania: stop w trakcie pytania…` | nagrania | `stop()` w trakcie pytania o zgodę był pomijany (np. puszczony przycisk „przytrzymaj”), a po zgodzie mikrofon nagrywał bez nikogo, kto by go zatrzymał. | średnia |
| 13 | `Nagrania: przejście w tło…` | nagrania | Przejście w tło w trakcie startu nie przerywało go, więc mikrofon włączał się w tle. | średnia |

Do tego commit `Sprawdzenie nagrania w przeglądarce…` (same narzędzia sprawdzenia).

Zmieniony istniejący test: `deep_link_test.dart` „host = Site_Url innego adresu znanego serwera”
oczekiwał, że link `auth` z hostem `Site_Url` loguje na tamtym serwerze. To właśnie błąd 2. Test
oczekuje teraz traktowania takiego linku jak obcego serwera (zgoda na dodanie).

## Zmiany w klasach dla autora ekranów

- **`LinkQueueCubit`**:
  - nowa metoda `serversChanged()`: wywołać po wczytaniu listy serwerów przy starcie i po każdym
    dodaniu albo usunięciu serwera;
  - `sessionChanged(...)` robi to samo.

  Link z zimnego startu może więc najpierw mieć krok `confirmServer`, a po wczytaniu listy
  przejść od razu do `ready` albo `waitingForLogin`. Okno zgody trzeba pokazywać dla bieżącego
  `state.prompt`, nie dla zapamiętanego linku.
- **Okno zgody `confirmLogin`**: pokazywać `request.link.target`, bo tam pójdzie token. Pokazać
  host z portem i podścieżką, punycode bez zamiany na Unicode. Dla `auth` `target` jest teraz
  zawsze hostem z linku albo znanym serwerem o tym samym adresie konta, nigdy aliasem `Site_Url`.
- **`findKnownServer(server, known, {siteUrl = true})`**: najpierw adresy kont wszystkich
  serwerów, potem `Site_Url`. Linki `auth` używają `siteUrl: false`.
- **`ExternalLoginCubit.loginWithLink`**: przyjmuje tylko link do adresu tego serwera, bez
  `Site_Url`. Link do innego hosta kończy się `hostMismatch`. Ekran powinien tworzyć cubit dla
  `link.target`, a nie podawać linku cubitowi bieżącego serwera.
- **`FlutterWebAuthenticator({clearAgainAfter = 3 s})`**: dalej `const`. Na Linuksie po każdej
  próbie czyści dane stron okna logowania (cookies, `localStorage`, pamięć podręczna).
- **`ServerSupportCubit.check`**: od razu przywraca `VersionSupport.unknown`, czyli chowa baner
  poprzedniego serwera. Wynik starszego sprawdzenia jest pomijany.
- **`VoiceRecorderCubit`**:
  - **jest właścicielem silnika**: `close()` woła `engine.dispose()`. Nie współdzielić jednego
    silnika między cubitami;
  - `stop()` w kroku `requestingPermission` przerywa start i daje problem `tooShort`;
  - `onAppLifecycle(paused|hidden|detached)` w tym kroku przerywa start i wraca do `idle`, bez
    problemu;
  - każdy błąd startu nagrywarki daje `unavailable`.

## Odrzucone albo niezmienione (z uzasadnieniem)

- **Podsunięcie odpowiedzi w trakcie logowania na Androidzie.** `CallbackActivity`
  (`flutter_web_auth_2`) jest eksportowana i oddaje trwającemu `authenticate` każdy adres
  `rocketchat://auth`. Może go wysłać inna aplikacja albo strona w innej przeglądarce. Cubit
  sprawdza host (ten serwer albo jego `Site_Url`), więc obcy serwer odpada. Zostaje
  zalogowanie na konto atakującego na tym samym serwerze, jeśli trafi w okno czasu logowania.
  - RC 9.1.2 nie odsyła żadnej wartości od klienta (`buildAuthDeeplinkURL.ts`: tylko host,
    token, userId), więc aplikacja nie ma czym powiązać odpowiedzi z próbą. „Serwer sam pilnuje
    `state`” chroni tylko drogę dostawca → serwer, nie serwer → aplikacja.
  - Oficjalna aplikacja (`openAuthSessionAsync`) ma tę samą lukę.
  - Na Linuksie, iOS i macOS odpowiedź odbiera okno uruchomione przez aplikację, więc tej luki
    tam nie ma.
  - Propozycja dla ekranu: po logowaniu zewnętrznym pokazać, na kogo zalogowano.
- **Wylogowanie sesji z wymiany, która skończyła się po anulowaniu.** Napisałem test i poprawkę,
  potem je wycofałem. Na Linuksie i Windows okno WebView oddaje token zapisanej sesji. Jeśli to
  konto jest już otwarte w aplikacji, to ten sam token (logowanie `{resume}` zwraca go bez zmian),
  więc wylogowanie zamknęłoby istniejące konto. Osierocony token zostaje ważny na serwerze, jak
  zwykła sesja przeglądarki.
- **`cancel()` w trakcie `onSession`**: stan przechodzi na `done` po `choosing`. Bez zmian, bo to
  prawda: sesja została otwarta, a cofnąć tego się nie da.
- **Lista wersji innego serwera** (wyjątki z `domain`/`uniqueId`), **przestawiony zegar**, **wiek
  listy**, **link z komunikatu**:
  - ocena tylko ostrzega, a serwer i tak może je wyłączyć, nie wysyłając listy;
  - `link` pochodzi z podpisanej części;
  - zegar urządzenia i brak sprawdzania `domain` są jak w aplikacji mobilnej
    (`checkSupportedVersions.ts`);
  - inny `alg`, brak podpisu i zmieniony ładunek dają `unknown` (testy autora i moje).

  Drobna różnica wobec aplikacji mobilnej: przy wyjątku bez komunikatów tamta sięga po
  komunikaty wersji, a ta nie. Wpływa to tylko na tekst, nie na status, więc tego nie zmieniałem.
- **Linki czekające na logowanie nie wygasają.** Ekran może je usunąć przez `reject(id)`.
  To decyzja projektowa autora, bez zmian.
- **Windows: profil WebView2.** `flutter_web_auth_2` ustawia `userDataFolder` na katalog
  tymczasowy i nie pozwala go zmienić. Natywne `clearAll` na Windows tylko zamyka okna (dane
  kasuje Dart, usuwając cały folder), a usuwać `%TEMP%` nie wolno. Sesja strony serwera zostaje
  więc w profilu WebView2. Wymaga decyzji: własny folder profilu (zmiana w wtyczce albo
  bezpośrednia zależność `desktop_webview_window` i jej `WebviewWindow.clearAll`).
- **iOS, macOS i Android: wspólna przeglądarka systemowa.** `ASWebAuthenticationSession` bez
  `preferEphemeral` i Custom Tabs współdzielą sesje przeglądarki. Jeśli przeglądarka jest
  zalogowana na serwer, strona `/home?loginClient=…` od razu oddaje jej sesję, a aplikacja i
  przeglądarka mają wtedy ten sam token. `preferEphemeral: true` by to zmieniło, ale każde
  logowanie SSO wymagałoby ponownego podania hasła u dostawcy. Zostawiam do decyzji (ekran
  albo produkt).
- **Serwery w podkatalogu**: RC buduje `host` z `window.location.origin`, bez ścieżki. Link
  `auth` z systemu dla serwera `https://host/chat` nie trafi w znany serwer i jest traktowany jak
  nowy serwer `https://host`. Powrót z okna logowania działa, bo `matchesServer` pomija ścieżkę.
  To błąd sprzed przeglądu, zapisuję jako ograniczenie.
- **Argumenty procesu i D-Bus (Linux), WM_COPYDATA (Windows)**: link z zewnątrz trafia do
  argumentów drugiej kopii, które widzą inni użytkownicy komputera (`/proc`). Własne drogi
  logowania aplikacji nie używają argumentów (okno WebView przechwytuje powrót w procesie),
  więc tak przechodzą tylko linki z zewnątrz. Bez zmian.
- **`sweepVoiceTemp`**:
  - dowiązanie: usuwa samo dowiązanie (sprawdzone);
  - cudze katalogi w `/tmp`: bit sticky, wyjątek łapany;
  - nagranie drugiej kopii: najwyżej 10 min wobec progu 1 h.

  Ryzyko zostaje tylko przy skoku zegara o ponad godzinę, bez zmian.
- **Wyciek przez logi i stan**: `toString` linków, `LinkRequest`, stanów cubitów,
  `ExternalLoginAttempt`, `WebAuthUnavailable` i wyjątków `RcHttp` nie zawiera tokenu,
  `credentialToken` ani kodu 2FA.
  - `POST login` nie idzie za przekierowaniami.
  - Token zawsze idzie pod adres serwera cubitu, a po poprawce 2 nigdy pod adres z aliasu.
  - Dodałem test, że `WebAuthUnavailable` nie zawiera adresu z komunikatu wtyczki.
- **Pliki platform**: zgodne z README użytych wersji:
  - `CallbackActivity` z `exported` i `taskAffinity=""`, filtr zawężony do `rocketchat://auth`;
  - `flutter_deeplinking_enabled=false` / `FlutterDeepLinkingEnabled=false` dla `app_links`;
  - `CFBundleURLTypes` na iOS i macOS;
  - `NSMicrophoneUsageDescription`;
  - entitlements macOS: `audio-input` i `network.client` w Debug i Release;
  - `SendAppLinkToInstance()` z C API `app_links` 7.2.2 (szuka okna po klasie i ścieżce exe);
  - runner Linuksa z `HANDLES_COMMAND_LINE | HANDLES_OPEN`.

  Pierwszego uruchomienia z `return FALSE` w `local_command_line` nie zmieniałem (sprawdzenie
  autora 5/5 i 8/8).

## Czego nie sprawdzono

- Prawdziwe urządzenia: Android (Auth Tab, `CallbackActivity`, mikrofon), iOS, macOS, Windows
  (budowanie, WebView2, `SendAppLinkToInstance`). Na Windows także powrót logowania w WebView2.
- Prawdziwy mikrofon na Linuksie (brak `parecord`/`pactl`). Sprawdziłem tylko ścieżkę braku
  programu.
- Prawdziwi dostawcy OAuth, SAML i CAS (zakaz zmiany ustawień serwera testowego).
- Czy WebKit nie zapisuje pamięci podręcznej później niż po 3 s. Na Xvfb drugie czyszczenie
  wystarczało za każdym razem, ale zamknięcie aplikacji w ciągu tych 3 s może zostawić wpis.
- Wykrywanie trwałej odmowy mikrofonu (przybliżenie autora, tylko na atrapie).
- `RecordVoiceEngine.stop()`, gdy `recorder.stop()` rzuca (np. Android przy bardzo krótkim
  nagraniu): wtedy nie ma `cancel()`, a nie sprawdzałem, czy wtyczka sama zwalnia mikrofon.
