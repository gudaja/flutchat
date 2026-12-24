# f32-blokada-i-logowanie-firmowe: blokada aplikacji PIN, SAML i CAS na żywo, nazwy emoji, licencje

Gałąź `pc2/f32-blokada-i-logowanie-firmowe`. Główny punkt to PRF-08 (blokada aplikacji kodem PIN)
i PUB-06 (ekran „O programie” z licencjami). NAP-43 (nazwy emoji) i KS-10 (SAML i CAS na żywo)
robili podagenci w tym samym worktree; ich zmiany są w osobnych commitach i opisane niżej.

## Commity

| Commit | Punkt |
|---|---|
| `e2f2f1a` Blokada aplikacji: skrót kodu PIN, zapis w magazynie haseł i zasady blokady | PRF-08 |
| `18ff54f` Nazwy emoji: zasób z emojibase (pl, en) i wczytanie przy pierwszej potrzebie | NAP-43 |
| `8a12e42` Reakcje: czytnik dostaje nazwę emoji w języku aplikacji | NAP-43 |
| `8b3440a` Emoji: szukanie po polskiej i angielskiej nazwie w wyborze i podpowiedziach | NAP-43 |
| `ad26d57` Wybór emoji: komórka czytana nazwą emoji, nie kodem | NAP-43 |
| `097fb1c` Blokada aplikacji: ekran blokady nad całą aplikacją | PRF-08 |
| `72a9066` Logowanie SAML: atrapa odpowiedzi Rocket.Chat 9.1 i dostawca SAML/CAS do prób | KS-10 |
| `32f210f` Logowanie CAS: informacja zamiast przycisku, który nie mógł zadziałać | KS-10 |
| `1602b09` Próby na żywo SAML i CAS z własnym dostawcą | KS-10 |
| `2b584f0` Blokada aplikacji: sekcja w preferencjach i goldeny ekranów | PRF-08 |
| `cd98276` O programie: wersja, serwer, nieoficjalny klient i licencje | PUB-06 |
| `0509a07` Testy O programie: zbędny import i odnośnik w komentarzu | PUB-06 |
| `e165757` Blokada: po złym kodzie i po przerwie kursor wraca do pola PIN | PRF-08 (z próby na żywo) |
| `463524d` O programie: licencja Unicode CLDR dla nazw emoji | PUB-06 / NAP-43 |

## PRF-08: jak działa blokada

Kod: `lib/src/app_lock/`, podłączenie w `lib/main.dart` i `lib/src/app/app.dart`, sekcja
w `lib/src/preferences/app_lock_section.dart`.

- **Domyślnie wyłączona.** Włącza się ją w Preferencje → „Blokada aplikacji”: kod ma 6 cyfr
  (jak w aplikacji mobilnej), trzeba go wpisać dwa razy. Sekcja zaczyna się zwykłym opisem tego,
  przed czym kod chroni, a przed czym nie (niżej).
- **Kod nigdy nie jest zapisany jawnie.** Zapisujemy losową sól (16 bajtów) i PBKDF2-HMAC-SHA256
  z webcrypto (600 000 przebiegów, 32 bajty), porównanie w stałym czasie. Rekord (skrót, sól,
  liczba przebiegów, wybrany czas, licznik złych prób, czas ostatniej złej próby) leży
  w `flutter_secure_storage` pod jednym kluczem. Sprawdzenie kodu trwa ok. 50 ms na szybkim
  procesorze stacjonarnym (pomiar w `flutter test`, natywne BoringSSL); na słabym telefonie
  będzie to kilkaset ms, co przy jednym sprawdzeniu na odblokowanie nie przeszkadza.
- **Kiedy blokuje.** Po starcie, jeśli kod jest ustawiony. Po wybranym czasie w tle albo bez
  użycia: od razu, 1, 5, 15, 30 min (domyślnie) lub 1 h, jak w aplikacji mobilnej. „Bez użycia”
  to brak klawisza, wskaźnika i dotyku w oknie. Czas mierzymy zegarem ściennym i monotonicznym
  (dłuższy wygrywa), więc ani uśpienie komputera, ani cofnięcie zegara nie przedłuża sesji.
  Licznik czasu Darta stoi w czasie uśpienia (jak zegar monotoniczny), więc zegar ścienny
  sprawdzamy co 15 s, a pierwszy ruch po wybudzeniu blokuje, zamiast liczyć czas od nowa.
  Na pulpicie blokuje też skrót Ctrl+Shift+L (Cmd+Shift+L na Apple), przycisk „Zablokuj teraz”
  w sekcji preferencji i pozycja „Zablokuj teraz” w menu konta (tylko gdy kod jest ustawiony).
- **Wymóg serwera.** `Force_Screen_Lock` i `Force_Screen_Lock_After` są publiczne w 9.1
  (sprawdzone: `/api/v1/settings.public`), więc czytamy je z ustawień każdego otwartego konta.
  Zasady jak w aplikacji mobilnej: przy wymogu blokady nie da się wyłączyć, a bez kodu zaraz po
  zalogowaniu pojawia się ekran „Serwer wymaga blokady aplikacji” z ustawieniem kodu, bez
  przycisku pominięcia.
  `Force_Screen_Lock_After` > 0 ogranicza czas: wybór użytkownika jest przycinany, w preferencjach
  dłuższe opcje znikają, a opcja równa limitowi ma dopisek „(wymóg serwera)”. Gdy serwer przestanie
  wymagać, blokada zostaje włączona (jak w oryginale), tylko da się ją już wyłączyć. Przy kilku
  kontach obowiązuje najsurowszy wymóg.
- **Złe kody.** 4 próby bez przerwy, potem 30 s, 1 min, 5 min, 15 min i dalej po 1 h. Licznik
  i czas ostatniej próby są w zapisanym rekordzie, więc restart nie zeruje przerwy. Ekran pokazuje
  liczbę prób i odliczanie (obszar na żywo dla czytnika). Czas próby z przyszłości (zegar cofnięty
  po próbie) zastępujemy bieżącym, więc przerwa nie trwa, aż zegar dogoni.
- **Zasłona.** Ekran blokady leży w `MaterialApp.builder` nad Navigatorem, więc zakrywa wszystkie
  trasy, okna dialogowe, menu, podgląd mediów i banery powiadomień w aplikacji. Drzewo pod spodem
  zostaje zbudowane (stan i przewinięcie wracają po odblokowaniu), ale jest
  w `Offstage` + `ExcludeFocus` + `TickerMode(enabled: false)`: niewidoczne, bez węzłów
  dostępności, bez fokusu i animacji. Ekran blokady ma własny Navigator, więc okno „Nie pamiętam
  kodu” otwiera się nad zasłoną, a nie pod nią. Na Androidzie i iOS, gdy aplikacja nie jest
  na pierwszym planie, w miejscu treści jest pusta zasłona (miniatura w przełączniku aplikacji).
  Systemowe „wstecz” przy zasłonie zamyka okno ekranu blokady albo zostawia aplikację, ale nie
  cofa ekranów pod spodem. Pliki przeciągnięte z systemu na zablokowane okno nie trafiają do
  rozmowy (`AppLockScope.covers` wyłącza cele `desktop_drop`, które nie sprawdzają trafienia).
- **Treść, która mogłaby wyjść poza zasłonę.**
  - Powiadomienia systemowe przy blokadzie wymuszają „ukryj treść” (`_LockAwareOptions`
    w `app_notifications.dart`): tytuł to nazwa pokoju, treść „Nowa wiadomość”. Nowe
    powiadomienia nie mają wtedy pola odpowiedzi, a odpowiedź z powiadomienia sprzed blokady
    niczego nie wysyła, tylko otwiera pokój po odblokowaniu.
  - Ogłoszenia nowych wiadomości dla czytnika w otwartym pokoju są przy blokadzie pomijane
    (`room_timeline.dart`).
  - Linki (`flutchat://`, `https://…` z systemu) czekają w `HeldLinkSource` i otwierają się
    po odblokowaniu. Kliknięte powiadomienie czeka w kolejce `whenUnlocked`.
- **Nie pamiętam kodu.** Okno mówi wprost, co zniknie z urządzenia: lokalna historia (także
  wiadomości, których serwer już nie ma), kopie plików, a przy niewysłanych wiadomościach,
  wysyłanych plikach i niezapisanym haśle E2E osobne ostrzeżenia z liczbami. Wiadomości na serwerze
  zostają. Dopiero potwierdzenie wylogowuje po kolei wszystkie konta (tą samą ścieżką co zwykłe
  wylogowanie) i kasuje kod. Nic nie dzieje się po cichu. Gdy któreś konto zostało na liście
  (jego wylogowanie zaczęte przed blokadą jeszcze trwa), kod zostaje.
- **Biometria.** `LockScreen` ma miejsce `alternativeUnlock` na przycisk odblokowania inną metodą.
  Bez nowej zależności nic tam dziś nie trafia.
- **Brak Secret Service.** Gdy bezpieczny magazyn jest niedostępny, przełącznik jest wyłączony
  z wyjaśnieniem, bo kodu nie byłoby gdzie bezpiecznie trzymać. Uszkodzony rekord daje na ekranie
  blokady komunikat i drogę przez „Nie pamiętam kodu”, a nie odblokowanie. Zapis blokady, sesje,
  klucze E2E i certyfikaty dostają jeden wynik sprawdzenia magazynu na całe uruchomienie, więc
  wolno wstający Secret Service nie daje sesji z magazynu przy „niedostępnym” kodzie.

### Czego blokada nie chroni (to samo, krócej, jest w sekcji preferencji)

- **Baza i pliki nie są szyfrowane.** Historia wiadomości (SQLite), kopie plików i pamięć podręczna
  leżą na dysku jawnie. Kto ma dostęp do plików konta systemowego albo kopii zapasowej, czyta je
  bez kodu. Kod chroni tylko przed osobą, która siada przy odblokowanym urządzeniu.
- **Kod da się zgadywać poza aplikacją.** Kto odczyta bezpieczny magazyn (np. z odblokowaną sesją
  systemu), może sprawdzić milion kodów u siebie: przy 50 ms na próbę to ok. 14 h na jednym rdzeniu,
  przy wielu rdzeniach mniej niż godzina. Może też wyzerować licznik prób w rekordzie. Przerwy
  po złych kodach działają tylko w aplikacji.
- **Zegar systemowy.** Przerwa po złych kodach liczy się od zapisanego czasu ostatniej próby, więc
  przestawienie zegara do przodu ją skraca. Czas blokady w tle nie da się w ten sposób wydłużyć.
- **Android.** Nie ustawiamy `FLAG_SECURE` (`android/**` jest poza zakresem tego zlecenia). Zasłona
  pojawia się przy stanie „inactive”, ale system może zrobić miniaturę do przełącznika, zanim
  Flutter narysuje klatkę. Zrzuty ekranu i nagrywanie nie są blokowane.
- **Pulpit.** Utrata fokusu okna nie zasłania treści (przełączanie okien to codzienność), więc
  podglądy okien w systemie (przegląd GNOME, miniatura na pasku Windows) pokazują odblokowaną
  aplikację do czasu blokady. Osobne okna systemowe są poza zasłoną: okno logowania WebKitGTK,
  systemowe okna wyboru plików. W menu w zasobniku można zmienić status i widać liczbę
  nieprzeczytanych, nie ma tam pozycji „Zablokuj” (`lib/src/desktop` poza zakresem).
- **Dźwięk i licznik.** Odtwarzany dźwięk gra dalej po blokadzie, dźwięk powiadomień też.
  Licznik nieprzeczytanych na ikonie aplikacji zostaje (jak w aplikacji mobilnej).
- **Pokazane wcześniej powiadomienia** nie są wycofywane w chwili blokady. Nowe przychodzą już bez treści.

## Próba na żywo PRF-08

Linux, własny Xvfb, sesja z `test/helpers/linux_live_session.sh` (gnome-keyring, atrapa szyny
pulpitu z dziennikiem powiadomień, drugi raz z `A11Y=1`), serwer główny 3000, konto alice.
Do powiadomień własna prywatna grupa `f32-blokada-proba` (bob pisze), na koniec usunięta.

- Sekcja „Blokada aplikacji” w preferencjach, włączenie i dwa razy kod: działa, domyślnie 30 min.
- Ctrl+Shift+L i „Zablokuj teraz” w menu konta zakrywają całe okno. Po odblokowaniu wraca
  ten sam widok (preferencje rozwinięte w tym samym miejscu).
- Zły kod: „Zły kod PIN. Jeszcze 3 próby bez przerwy.” **Znaleziony błąd**: po złym kodzie
  kursor nie wracał do pola i trzeba było klikać. Przyczyna: prośba o fokus szła, zanim pole przestało
  być wyłączone. Poprawka i dwa testy w `e165757` (po złym kodzie i po końcu przerwy).
- Powiadomienie systemowe (okno odmapowane, więc aplikacja nie jest aktywna). Przy blokadzie:
  `summary: "#f32-blokada-proba", body: "Nowa wiadomość"`. Ta sama próba po odblokowaniu:
  `body: "bob: TAJNA-TRESC-… @alice odblokowana"`. Przy aktywnym oknie aplikacja pokazuje baner
  w aplikacji, a ten jest pod zasłoną.
- Restart aplikacji: od razu ekran blokady, kod z gnome-keyring działa.
- AT-SPI przy blokadzie: w drzewie są tylko nagłówek „Aplikacja zablokowana”, opis, pole
  `password text "Kod PIN"` (z fokusem) i dwa przyciski. Wyszukanie „general” (pokój z listy) nic
  nie znajduje. Tab krąży po polu i dwóch przyciskach, Ctrl+K (szukanie pokoju) nic nie otwiera.
- „Nie pamiętam kodu PIN”: okno z ostrzeżeniem nad zasłoną (pod spodem dalej nic nie widać),
  „Wyloguj konto” wylogowuje i kasuje kod: następny ekran to logowanie, bez blokady.

## KS-10: SAML i CAS na żywo

Robił podagent. Szczegóły w commitach `72a9066`, `32f210f`, `1602b09`.

- **Dostawca do prób:** `test/helpers/fake_saml_cas_idp.py` (sama biblioteka standardowa Pythona
  + `openssl` do podpisu i certyfikatów). Obsługuje SAML 2.0 (HTTP-Redirect/POST, podpisana
  odpowiedź) i CAS 1/2/3 (`/login`, `/serviceValidate`, `/p3/serviceValidate`), opcjonalnie TLS
  i automatyczne logowanie. Ma `--self-test`.
- **SAML na serwerze 9.1.2 jest za licencją Enterprise** (`ee/server/lib/saml/*`). Na serwerze
  jednorazowym (3200) po włączeniu ustawień SAML: `settings.oauth` nie ma wpisu saml, `/_saml/*`
  zwraca 404, `login {saml}` zwraca 401, `licenses.info` pokazuje puste `activeModules`. Licencji
  nie obchodziliśmy. Cała ścieżka klienta (przycisk, okno, `credentialToken`, `login {saml}`)
  sprawdzona na atrapie odpowiedzi Rocket.Chat 9.1 (`test/helpers/fake_saml_server.dart`,
  `test/external_login/saml_flow_test.dart`). Na serwerze z licencją przycisk pojawi się sam,
  bo bierzemy go z `settings.oauth`.
- **CAS w 9.1 nie da się dokończyć w natywnym kliencie.** Serwer (`middleware.ts`) oddaje token
  tylko przez `window.opener.postMessage`, token w adresie jest ignorowany, a CAS wymaga https
  z zaufanym certyfikatem. W oknie WebKitGTK nic nie wraca do aplikacji (sprawdzone na żywo
  skryptem `test/helpers/linux_cas_check.sh`). „Zaloguj w przeglądarce” też nie pomoże, bo ta sama
  strona kończy się `postMessage` do okna, którego nie ma. **Decyzja:** zamiast przycisku CAS
  ekran logowania pokazuje informację, że logowania CAS ta aplikacja nie obsługuje, z odesłaniem
  do administratora. `createLoginAttempt` dla CAS rzuca `ArgumentError`, więc żadna ścieżka
  nie zacznie próby, która nie może się udać.
- **Testy na żywo:** `test/external_login/saml_cas_live_test.dart` z `RC_SSO_SETTINGS=1` (2/2).
  Wszystkie 41 ustawień `SAML_*` i `CAS_*` na serwerze 3200 przywrócone do stanu sprzed prób,
  kont nie tworzono.

## NAP-43: nazwy emoji

Robił podagent. Commity `18ff54f`, `8a12e42`, `8b3440a`, `ad26d57`.

- **Zasób:** `assets/emoji/names_pl.txt` (145 488 B, po gzip -9 27 700 B) i `names_en.txt`
  (133 047 B, gzip 25 485 B), z emojibase-data 18.0.0 `compact.json`, przycięte do nazw. Format
  `znak<TAB>nazwa`, 3998 wierszy, wariant koloru skóry jako `~…` zaraz po swoim emoji. Generator
  `tool/gen_emoji_names.py` z `--check` (porównuje z plikiem w repozytorium).
- **Wczytywanie leniwe:** `EmojiNames.instance` czyta plik dopiero przy pierwszym pytaniu
  (`rootBundle.load`), potem powiadamia słuchaczy.
- **Czytnik ekranu:** reakcje (przycisk i opis wiadomości), komórki wyboru emoji i podpowiedzi
  po `:` czytają nazwę w języku aplikacji zamiast kodu.
- **Szukanie:** wybór emoji i podpowiedzi szukają też po polskiej i angielskiej nazwie, bez
  znaków diakrytycznych. Najpierw trafienia w kodzie, potem w nazwie.
- **Licencja:** nazwy pochodzą z adnotacji Unicode CLDR, więc obok emojibase (MIT) w „O programie”
  jest wpis „Unicode CLDR” z licencją Unicode V3 (`463524d`).
- Niezrobione: emoji wewnątrz tekstu wiadomości czytnik czyta sam (zna znaki). Listy, które już
  się zbudowały przed wczytaniem nazw, nie przebudowują się same.

## PUB-06: „O programie” i licencje

Kod: `lib/src/about/`. Wejście: Preferencje → przycisk „O programie” (trasa `/konto/o-programie`).

- Wersja z `PackageInfo`, adres serwera aktywnego konta i jego wersja, tekst o nieoficjalnym
  kliencie (nazwa Rocket.Chat tylko wskazuje serwer, projekt nie jest związany z Rocket.Chat
  Technologies Corp.).
- „Licencje pakietów” otwiera `showLicensePage`, czyli `LicenseRegistry`: wszystkie pakiety Darta,
  silnik Fluttera i jego biblioteki zewnętrzne.
- „Zasoby dołączone do programu”: każdy zasób z repozytorium z licencją i przyciskiem, który
  pokazuje jej pełny tekst. Lista `bundledResources` w `bundled_resources.dart` jest jedynym
  źródłem: z niej powstaje też `assetLicenses` (dopisywanie do `LicenseRegistry`).
- **Test pilnujący:** `test/about/bundled_resources_test.dart` zbiera zasoby, które trafiają do
  programu (zadeklarowane w pubspec fonty i katalogi zasobów, `assets/`, `web/`, zasoby Androida
  poza XML, katalogi xcassets iOS i macOS) i odrzuca każdy plik bez wpisu. Sprawdza też, że każdy
  wpis obejmuje istniejący plik i że tekst licencji da się wczytać.
- Goldeny „O programie” we wszystkich motywach, w obu profilach i RTL. Ekran jest w teście
  dostępności ekranów.

### Zasoby w repozytorium

| Zasób | Licencja | Pliki |
|---|---|---|
| Inter | OFL-1.1 | `packages/rc_ui/fonts/Inter-*.ttf` |
| Rocket.Chat Icons (fuselage) | MIT | `packages/rc_ui/fonts/RocketChatIcons.ttf` |
| emojibase | MIT | `emoji_data.g.dart`, `assets/emoji/**` |
| Unicode CLDR | Unicode-3.0 | `assets/emoji/**` (nazwy) |
| Noto Color Emoji | OFL-1.1 | `web/fonts/notocoloremoji/**` |
| Roboto | Apache-2.0 | `web/fonts/roboto/**` |
| Flutter (szablon) | BSD-3-Clause | ikony web/Android/iOS/macOS, `flutter_bootstrap.js` |
| sqlite3 (pakiet) | MIT (SQLite: domena publiczna) | `web/sqlite3.wasm` |
| drift (pakiet) | MIT | `web/drift_worker.js` |
| flutchat | brak licencji projektu | `assets/badge/*.ico` |

### Zależności (pubspec.lock, licencje z plików LICENSE w pub-cache)

223 pakiety: 142 BSD-3-Clause, 60 MIT, 15 Apache-2.0, 2 MPL-2.0, 2 BSD-2-Clause, 2 z kilkoma
licencjami. Żaden pakiet Darta nie jest na GPL ani LGPL.

| Bezpośrednia zależność | Wersja | Licencja |
|---|---|---|
| app_badge_plus | 1.4.0 | MIT |
| app_links | 7.2.2 | Apache-2.0 |
| bloc_concurrency | 0.3.2 | MIT |
| connectivity_plus | 7.3.2 | BSD-3 |
| desktop_drop | 0.8.0 | Apache-2.0 |
| drift, drift_flutter | 2.36.0, 0.3.1 | MIT |
| file_picker | 13.6.3 | MIT |
| flutter_bloc | 9.1.4 | MIT |
| flutter_local_notifications | 23.2.0 | BSD-3 |
| flutter_secure_storage | 11.2.0 | BSD-3 |
| flutter_svg | 2.6.0 | MIT |
| flutter_web_auth_2 | 6.1.0 | MIT |
| go_router | 18.2.1 | BSD-3 |
| intl | 0.20.3 | BSD-3 |
| material_ui | 1.14.0 | BSD-3 |
| media_kit, media_kit_video, media_kit_libs_video | 1.2.6, 2.0.1, 1.0.7 | MIT (same wiązania, zob. libmpv) |
| package_info_plus | 10.2.2 | BSD-3 |
| pasteboard | 0.6.2 | Apache-2.0 |
| re_highlight | 0.0.3 | MIT |
| record | 7.2.0 | BSD-3 |
| shared_preferences | 2.5.6 | BSD-3 |
| tray_manager | 0.9.2 | MIT |
| url_launcher | 6.3.3 | BSD-3 |
| webcrypto | 0.6.4 | Apache-2.0 (+ BoringSSL, zob. niżej) |
| window_manager | 0.7.2 | MIT |
| windows_taskbar | 1.1.2 | MIT |

Przechodnie, które warto znać: `dbus` 0.8.1 i `nm` 0.6.0 (MPL-2.0: copyleft na poziomie pliku,
łączy się z każdą licencją projektu, zmiany w tych plikach trzeba udostępnić), `recase`
i `timezone` (BSD-2), `node_preamble` (BSD-3 + MIT), `sqlcipher_flutter_libs` 0.7.0+eol (pusty
pakiet „end of life”, Apache/BSD/MIT).

### Biblioteki natywne

| Biblioteka | Skąd | Licencja | Uwagi do publikacji |
|---|---|---|---|
| **libmpv** (odtwarzacz) | Linux: systemowa, ładowana dynamicznie. Windows, Android, macOS, iOS: gotowe binaria z `media-kit/libmpv-*-build`, dołączane do aplikacji | mpv: GPL-2+ lub LGPL-2.1+ zależnie od budowania. Debian i Ubuntu budują wersję GPL (ich `copyright`: binaria są GPL-3+ przez libsmbclient) | **Do decyzji.** Z systemową libmpv na Linuksie aplikacja jej nie rozpowszechnia. Dla Windows, Androida i Apple trzeba sprawdzić, czy binaria media-kit są budowane jako LGPL (`-Dgpl=false`), i dołączyć źródła lub ofertę źródeł. Wersja GPL wymusza licencję projektu zgodną z GPL |
| **FFmpeg** (w libmpv) | jak wyżej | LGPL-2.1+, z opcjonalnymi częściami GPL-2+ (systemowy Debian/Ubuntu: z częściami GPL) | jak libmpv: LGPL wymaga możliwości podmiany biblioteki (łączenie dynamiczne) i udostępnienia źródeł. Gotowe binaria media-kit niesprawdzone |
| **WebKitGTK** (okno logowania na Linuksie, `desktop_webview_window`) | systemowa, ładowana dynamicznie | LGPL-2.1+ i BSD | zgodna z każdą licencją przy łączeniu dynamicznym z biblioteką systemu |
| GTK, GLib, libsecret | systemowe | LGPL-2.1+ | jak wyżej |
| SQLite (`libsqlite3.so` w paczce, `sqlite3.wasm`) | budowane przez pakiet sqlite3 | domena publiczna | bez ograniczeń |
| BoringSSL (`libbssl_dart.so`, webcrypto) | w paczce | starszy kod na licencji OpenSSL/SSLeay, nowszy ISC i Apache-2.0 | stara licencja OpenSSL ma klauzulę reklamową **niezgodną z GPL-2** (z GPL-3 też sporną). Przy GPL projektu potrzebny wyjątek dla OpenSSL albo sprawdzenie, czy cały użyty kod jest już Apache-2.0 |
| Silnik Fluttera (Skia, ICU, HarfBuzz, FreeType…) | w paczce | BSD/MIT/Apache/ICU/FTL; teksty w `LicenseRegistry` | bez ograniczeń przy dołączeniu tekstów (robi to `showLicensePage`) |
| Android WebView, WKWebView, Windows WebView2 | systemowe | dostawcy systemu | nie są rozpowszechniane |

Licencji projektu nie wybierałem. Z tabeli wynika tylko tyle: z licencjami permisywnymi
(MIT/BSD/Apache) wszystko jest zgodne, poza libmpv/FFmpeg w wersji GPL, jeśli dołączymy je
do paczki. Przy GPL projektu trzeba rozwiązać sprawę BoringSSL.

## Decyzje

- **6 cyfr** jak w aplikacji mobilnej Rocket.Chat. PBKDF2 600 000 przebiegów (zalecenie OWASP dla
  SHA-256). Liczba przebiegów jest w rekordzie, więc da się ją później zmienić bez utraty kodów.
- **Najkrótszy czas wygrywa**: wybór użytkownika przycinany do `Force_Screen_Lock_After`;
  przy kilku serwerach najsurowszy.
- **Zmiany poza zakresem plików**, bez których funkcja nie działałaby albo zostawiałaby
  wyciek treści:
  - `lib/src/room/room_timeline.dart`: pominięcie ogłoszeń dla czytnika przy blokadzie
    (jeden warunek);
  - `lib/src/rooms/room_list_top_bar.dart`: pozycja „Zablokuj teraz” w menu konta
    (zlecenie: „ręcznie z menu”);
  - NAP-43: wybór emoji, podpowiedzi i reakcje leżą w `lib/src/room/` (`composer/emoji_picker.dart`,
    `composer/suggestions.dart`, `composer_bar.dart`, `content/message_meta.dart`,
    `text/message_texts.dart`, `timeline_tiles.dart`), nie w `lib/src/emoji`; zmiany są tylko
    w etykietach i szukaniu;
  - nowe zasoby `assets/emoji/`, `assets/licenses/`, generator `tool/gen_emoji_names.py`
    i ich wpisy w `pubspec.yaml` (bez zmian zależności).
- **Ikony licznika `assets/badge/*.ico`** oznaczone jako zasób projektu (pochodzenie nieznane,
  brak wpisu w repozytorium). Do uzupełnienia, gdy projekt wybierze licencję.
- **Test zasobów** obejmuje też zasoby Androida spoza XML, więc nowa grafika w `android/res`
  bez wpisu zatrzyma testy. To celowe.
- **Powiadomienie przy blokadzie zostawia nazwę pokoju w tytule**, jak istniejące „ukryj treść”.
  Zlecenie mówi o treści. Tytuł z nazwą rozmowy prywatnej to nazwisko nadawcy, co jest do
  przemyślenia, jeśli ma być surowiej.
- **CAS ukryty z informacją**, a nie przekierowany do przeglądarki, bo tam też by nie zadziałał
  (szczegóły w KS-10).

## Co można odhaczyć w BACKLOG

- **PRF-08**: tak (PIN), z zastrzeżeniami z sekcji „Czego blokada nie chroni”. Biometria: jest
  tylko miejsce w interfejsie, bez zależności.
- **NAP-43**: tak.
- **PUB-06**: tak. Do zrobienia przy wyborze licencji projektu: libmpv/FFmpeg na Windows, Androidzie
  i Apple, BoringSSL przy GPL, pochodzenie ikon licznika.
- **KS-10**: nie w całości. OAuth był wcześniej. SAML sprawdzony do końca tylko na atrapie, bo
  serwer 9.1 bez licencji EE go nie obsługuje. CAS ukryty, bo 9.1 nie oddaje tokenu natywnemu
  klientowi.

## Czego nie sprawdziłem

- Innych platform niż Linux: Android (miniatura w przełączniku, brak `FLAG_SECURE`), iOS, macOS,
  Windows. Kod blokady jest wspólny, ale nie uruchamiałem.
- Zasłony w przełączniku aplikacji na telefonie na żywo (jest test widżetu).
- Wymuszenia blokady przez serwer na żywo: na serwerze głównym nie wolno zmieniać ustawień,
  a na 3200 wolno tylko SAML i CAS. Jest test widżetu z ustawieniami z atrapy.
- Działania przy braku Secret Service na żywo (jest test).
- SAML na serwerze z licencją EE.
- Licencji gotowych binariów libmpv/FFmpeg z media-kit (Windows, Android, Apple): ich README nic
  o tym nie mówią, a repozytoriów budujących nie przeglądałem.

## Bramka

`tool/check.sh --golden` i `tool/check.sh --live` (z `RC_URL` głównego serwera testowego
i serwerem E2E): wszystkie kroki OK, po ostatniej zmianie kodu.
