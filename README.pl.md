# flutchat

[English](README.md)

flutchat to **nieoficjalny** klient [Rocket.Chat](https://www.rocket.chat/) napisany we Flutterze.
Nie jest tworzony, zatwierdzany ani wspierany przez Rocket.Chat Technologies Corp. i nie ma z tą
firmą żadnego związku. Nazwy „Rocket.Chat” używamy tylko po to, żeby powiedzieć, z jakim serwerem
aplikacja się łączy.

Aplikacja łączy się z serwerem Rocket.Chat, którego już używasz (sprawdzana z Rocket.Chat 9.1.2),
i trzyma własną kopię pokoi i wiadomości, więc szukanie i historia działają też bez sieci.

| Komputer, motyw jasny | Telefon, motyw ciemny | Udostępnianie z innej aplikacji |
|---|---|---|
| ![Lista pokoi i rozmowa w oknie na komputerze](docs/zrzuty-aplikacji/komputer-rozmowa-jasny.png) | ![Rozmowa w oknie wielkości telefonu w motywie ciemnym](docs/zrzuty-aplikacji/telefon-rozmowa-ciemny.png) | ![Okno „Udostępnij” z odnośnikiem z innej aplikacji](docs/zrzuty-aplikacji/telefon-udostepnianie.png) |

Zrzuty pochodzą z testu na zmyślonych osobach i pokojach
(`test/zrzuty/zrzuty_aplikacji_golden_test.dart`).

**Stan:** w budowie, bez wydanych wersji. **Licencja:** [MIT](LICENSE).
Dołączane biblioteki, fonty i ikony mają własne licencje (lista na ekranie „O programie”;
biblioteki natywne: [docs/licencje-natywne.md](docs/licencje-natywne.md)).

## Co działa

Wszystko poniżej sprawdzono na testowym serwerze Rocket.Chat 9.1.2, głównie na Linuksie i w
Chrome. Szczegóły są w raportach w [docs/raporty](docs/raporty) i na liście w
[docs/BACKLOG.md](docs/BACKLOG.md).

- Logowanie hasłem, kody dwuskładnikowe (TOTP), dostawcy OAuth ustawieni na serwerze, rejestracja,
  reset hasła, linki zaproszeń, kilka serwerów i kont naraz.
- Lista pokoi (kanały, grupy prywatne, rozmowy bezpośrednie, zespoły, dyskusje), katalog,
  informacje o pokoju i narzędzia moderacji dla właścicieli pokoi.
- Wiadomości: Markdown, kod, KaTeX, wzmianki, emoji, reakcje, wątki, cytaty, przekazywanie,
  edycja, usuwanie, przypięte, gwiazdki, podglądy linków, komendy `/`, bloki aplikacji
  Rocket.Chat (UIKit), szkice, kolejka wysyłki bez sieci. Potwierdzeń odczytu nie ma.
- Pliki: obrazy, odtwarzanie wideo i dźwięku, wiadomości głosowe, kolejka wysyłki, która przetrwa
  ponowne uruchomienie, wklejanie obrazów ze schowka, przeciąganie plików na komputerze.
- Szyfrowanie end-to-end (E2EE) wiadomości i plików w tym samym formacie co oficjalny klient web.
- Lokalne szukanie pełnotekstowe we wszystkich pokojach (także szyfrowanych i bez sieci) i
  opcjonalne lokalne archiwum, które zachowuje wiadomości usuwane przez serwer po terminie.
- Powiadomienia, gdy aplikacja działa (systemowe na Linuksie, Androidzie i w przeglądarce), licznik
  nieprzeczytanych, ikona w zasobniku na komputerze.
- Blokada aplikacji kodem PIN, motywy jasny, ciemny, wysokiego kontrastu i własne (także osobne dla
  serwera), obsługa klawiaturą, opisy dla czytnika ekranu, języki pisane od prawej do lewej.
  Języki aplikacji: polski i angielski.
- Android: aplikacja jest na systemowej liście „Udostępnij” dla tekstu, linków i plików.
- Wideokonferencje przez dostawcę ustawionego na serwerze (Jitsi, Pexip, BigBlueButton…);
  rozmowa otwiera się w przeglądarce.

## Platformy

| Platforma | Stan |
|---|---|
| Linux (x64) | Główna platforma. Budowana i uruchamiana na Ubuntu, na niej idą próby na żywo. |
| Web | Budowana (JavaScript i WebAssembly). Uruchamiana tylko w Chrome; Firefoksa i Safari nie próbowano. |
| Android | Wersja release uruchamiana na emulatorze Androida 14 (x86_64). Nigdy na fizycznym telefonie. |
| Windows | Wersja debug kompiluje się w CI. **Nigdy nie uruchomiona.** |
| macOS | Wersja debug kompiluje się w CI. **Nigdy nie uruchomiona.** |
| iOS | Wersja debug kompiluje się w CI bez podpisu. **Nigdy nie uruchomiona.** |

Na platformach, na których aplikacji nie uruchomiono, niczego nie obiecujemy.

## Znane ograniczenia

- **Brak powiadomień push.** Android i iOS dostają powiadomienia tylko, dopóki aplikacja ma
  połączenie z serwerem; nie ma Firebase ani APNs.
- **Baza na urządzeniu nie jest szyfrowana.** Wiadomości, także odszyfrowana treść pokoi z E2EE, i
  indeks szukania leżą w zwykłych plikach SQLite. Używaj szyfrowania całego dysku. Tokeny i
  klucze są w systemowym magazynie sekretów (zob. [docs/prywatnosc.md](docs/prywatnosc.md)).
- **E2EE** nie przeszło audytu poza projektem. Zgodność sprawdzono z formatem oficjalnego klienta
  web, z oficjalnymi aplikacjami mobilnymi nie.
- **SAML** w Rocket.Chat 9.1 wymaga licencji Enterprise na serwerze; stronę klienta sprawdzono
  tylko na atrapie serwera. **Logowania CAS** aplikacja nie obsługuje: serwer oddaje token tylko
  oknu przeglądarki, którego natywna aplikacja nie odbierze.
- Nie ma odblokowania odciskiem palca ani twarzą, tylko PIN.
- Nie ma natywnych rozmów audio i wideo; konferencje otwierają się w przeglądarce.
- Udostępnianie do aplikacji z innych aplikacji jest tylko na Androidzie (bez rozszerzenia iOS).
- Na Linuksie wiadomości głosowe wymagają programów `parecord` i `pactl` (`pulseaudio-utils`,
  działa też z PipeWire przez `pipewire-pulse`) oraz `ffmpeg`. Bez działającego Secret Service
  (GNOME Keyring, KWallet…) logowanie trwa tylko do zamknięcia aplikacji.
- Na emulatorze Androida wideo nie pokazywało obrazu (renderowanie programowe); dźwięk działa.
- Nie ma podpisanych wydań ani aplikacji w sklepach.

## Budowanie

### Flutter

Projekt przypina Flutter **3.50.3** w [`.fvmrc`](.fvmrc) (Dart 3.14). Z [FVM](https://fvm.app/):
`fvm install`. Skrypty w `tool/` biorą kopię z FVM, gdy jest zainstalowana
(`~/fvm/versions/3.50.3`), a w przeciwnym razie `flutter` z `PATH`; można też ustawić `FLUTTER`
i `DART`.

```bash
git clone <adres-repozytorium> flutchat
cd flutchat
flutter pub get
```

### Linux

Pakiety w Ubuntu 26.04 (w innych dystrybucjach nazwy mogą się różnić):

```bash
# do budowania
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev \
  libsecret-1-dev libmpv-dev libwebkit2gtk-4.1-dev libsoup-3.0-dev libx11-dev libxi-dev
# do uruchamiania (większość przychodzi z pakietami -dev powyżej)
sudo apt install libmpv2 libwebkit2gtk-4.1-0 libsecret-1-0 gnome-keyring \
  xdg-desktop-portal xdg-desktop-portal-gtk pulseaudio-utils ffmpeg
```

Do czego są: GTK (sam Flutter), `libsecret` (magazyn tokenów i kluczy), `libmpv` (dźwięk i wideo
przez media_kit), WebKitGTK i libsoup (okno logowania OAuth/SAML), X11/Xi (okno i zasobnik),
portal XDG (okna wyboru plików), `pulseaudio-utils` i `ffmpeg` (nagrywanie). SQLite nie wymaga
pakietu systemowego.

```bash
flutter build linux --release      # build/linux/x64/release/bundle/flutchat
flutter run -d linux               # uruchomienie w trybie debug
```

### VS Code

Raz uruchom w katalogu projektu `fvm use` (albo podlinkuj swój Flutter SDK jako `.fvm/flutter_sdk`),
otwórz katalog i naciśnij F5. Pierwsza konfiguracja uruchamia wersję na Linuksa; pozostałe w panelu
„Run and Debug” używają Chrome albo urządzenia wybranego na pasku stanu.

### Android

Android SDK z platformą 37, NDK w wersji, o którą prosi Flutter, i JDK 17 albo 21 (pełny JDK z
`javac`; gdy `java` z `PATH` to samo JRE, ustaw `JAVA_HOME`, a `tool/build.sh` robi to sam).
Pierwsze budowanie pobiera z GitHuba biblioteki libmpv z media_kit.

```bash
flutter build apk --release
```

Wersja release jest podpisana kluczem debug; podpisywania wydań jeszcze nie ma.

### Web

```bash
flutter build web --release
flutter build web --release --wasm --output build/web-wasm
```

Gdy aplikacja web jest pod innym adresem (źródłem) niż serwer, ustawienia CORS serwera muszą ją
dopuszczać:

- W administracji Rocket.Chat (Ustawienia → Ogólne → REST API) włącz `API_Enable_CORS` i ustaw
  `API_CORS_Origin` na adres aplikacji albo `*`. Bez tego przeglądarka odrzuca zapytania wstępne
  (preflight) zalogowanych żądań (nagłówki `X-User-Id` i `X-Auth-Token`).
- Rocket.Chat 9.1 nie dodaje nagłówków CORS do odpowiedzi `/api/apps/*` (przyciski aplikacji
  serwera i ich etykiety), niezależnie od tych ustawień. Z innego źródła te zapytania zawsze
  zawodzą, więc przycisków aplikacji nie ma; aplikacja pyta raz na sesję konta i nie ponawia.
  Żeby je mieć, udostępnij aplikację pod adresem serwera albo dodaj nagłówek
  `Access-Control-Allow-Origin` do odpowiedzi `/api/apps/` w serwerze pośredniczącym.

Szyfrowanie, mikrofon i powiadomienia wymagają bezpiecznego kontekstu (`https://` albo
`localhost`).

### Windows, macOS, iOS

Zwykłe budowanie Fluttera (`flutter build windows|macos|ios`). Kompiluje się w CI, ale nigdy nie
było uruchamiane; należy spodziewać się problemów.

- **Windows: włącz tryb dewelopera** (Ustawienia → System → Dla deweloperów) i uruchom komputer
  ponownie przed pierwszym budowaniem. Podgląd PDF (pdfrx) buduje PDFium przez hook natywnych
  zasobów, który tworzy dowiązania symboliczne; bez trybu dewelopera budowanie kończy się błędem.
- macOS i iOS: pierwsze budowanie pobiera xcframework PDFium z GitHuba
  (`espresso3389/pdfium-xcframework`) w trakcie `pod install`.

### PDFium (podgląd PDF)

Na Linuksie, Androidzie i Windowsie pierwsze budowanie pobiera gotowe PDFium
(`bblanchon/pdfium-binaries`, chromium/8125) z GitHuba; sumy SHA-256 są wpisane w pakiecie
`pdfium_dart`. Sieć jest potrzebna raz, potem budowanie korzysta z pamięci w `.dart_tool/`. Na
webie PDFium działa jako WebAssembly z zasobów samej aplikacji (`assets/packages/pdfrx/assets/`),
nigdy z CDN. Licencje PDFium i jego składników są w `assets/licenses/LICENSE-PDFium.txt` i na
ekranie „O programie”.

### Skrypt pomocniczy

`tool/build.sh [linux|web|wasm|apk|apk-release|all]` buduje kilka celów równolegle (debug, poza
`apk-release`) i pokazuje tabelę wyników.

## Testy i bramka jakości

```bash
tool/check.sh            # pub get, format, analyze (infa są błędem), testy wszystkich pakietów
tool/check.sh --golden   # dodatkowo testy zrzutów (golden)
tool/check.sh --live     # dodatkowo testy na żywym serwerze (niżej)
```

`tool/check.sh` to jedna bramka dla ludzi i CI. Testy z tagami `live`, `live-e2e` i `golden` są
pomijane, dopóki się o nie nie poprosi. Testy na żywo biorą adres serwera i hasło testowe ze
zmiennych środowiskowych, np. `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… tool/check.sh --live`;
testy szyfrowania potrzebują jeszcze `RC_E2E_URL`, `RC_E2E_ADMIN_USER` i `RC_E2E_ADMIN_PASSWORD`
dla serwera z `E2E_Enable=true`, a bez nich same się pomijają.

Wzorcowe zrzuty powstały na przypiętej wersji Fluttera na Linuksie; na innych systemach tekst może
się minimalnie różnić.

### Serwer testowy w Dockerze

W [`docker/rocketchat`](docker/rocketchat) jest jednorazowy zestaw Rocket.Chat 9.1.2 + MongoDB +
Mailpit (Docker Compose) ze skryptem, który zakłada testowych użytkowników, pokoje i wiadomości.
Tylko do testów: ma wyłączone limity żądań.

```bash
cd docker/rocketchat
cp .env.example .env       # ustaw RC_ADMIN_PASSWORD i RC_TEST_PASSWORD
RC_SSH= ./rc.sh up         # puste RC_SSH = Docker na tym komputerze
./rc.sh seed
```

Serwer jest wtedy pod `http://localhost:3000`, z emulatora Androida pod `http://10.0.2.2:3000`.

## Układ repozytorium

| Ścieżka | Zawartość |
|---|---|
| `lib/` | Aplikacja: ekrany i stan (`lib/src/<funkcja>`), nawigacja, tłumaczenia (`lib/l10n`, wzorcem jest `app_pl.arb`) |
| `packages/rc_core` | Modele, błędy i interfejsy wspólne dla reszty (czysty Dart) |
| `packages/rc_rest` | Klient REST Rocket.Chat |
| `packages/rc_realtime` | Klient czasu rzeczywistego Rocket.Chat (DDP przez WebSocket) |
| `packages/rc_data` | Lokalna baza (drift/SQLite), repozytoria, synchronizacja |
| `packages/rc_e2ee` | Szyfrowanie end-to-end (klucze, pokoje, wiadomości, pliki), bez wyglądu |
| `packages/rc_ui` | Motyw, komponenty i renderer wiadomości |
| `test/`, `packages/*/test` | Testy jednostkowe, widżetów, zrzutów i na żywo; w `test/helpers` atrapy i skrypty prób na żywo |
| `integration_test/` | Sprawdzenia na komputerze i w przeglądarce, które wymagają prawdziwej platformy |
| `android/`, `ios/`, `linux/`, `macos/`, `windows/`, `web/` | Projekty platform |
| `tool/` | Bramka jakości, skrypt budowania, generatory motywu, ikon i danych emoji |
| `docker/rocketchat` | Serwer testowy |
| `docs/` | Plan, backlog, badania i raporty z prac, prywatność, licencje |

Pakiety tworzą [pub workspace](https://dart.dev/tools/pub/workspaces); jedno `flutter pub get` w
katalogu głównym obejmuje wszystkie.

## Forki: własny identyfikator aplikacji

Aplikacja przedstawia się jako `io.github.gudaja.flutchat`. Jeśli publikujesz własną wersję,
zmień identyfikator, żeby nie kolidowała z tą (na telefonie nie da się zainstalować obok siebie
dwóch aplikacji o tym samym identyfikatorze, a na komputerze dzieliłyby ustawienia, blokadę
jednej kopii i tożsamość powiadomień). Identyfikator występuje w:

- `android/app/build.gradle.kts` (`applicationId`, `namespace`) i pakiecie Kotlina
  `android/app/src/main/kotlin/io/github/gudaja/flutchat/` (także napis `ACTION_SHARE` w
  `ShareInChannel.kt`)
- `ios/Runner.xcodeproj/project.pbxproj` i `ios/Runner/Info.plist`
- `macos/Runner/Configs/AppInfo.xcconfig`, `macos/Runner.xcodeproj/project.pbxproj` i
  `macos/Runner/Info.plist`
- `linux/CMakeLists.txt` (`APPLICATION_ID`), `linux/runner/my_application.cc`,
  `linux/packaging/io.github.gudaja.flutchat.desktop` (zmień też nazwę pliku)
- `windows/runner/main.cpp`, `windows/runner/flutter_window.cpp`,
  `lib/src/notifications/local_notifications_platform.dart` (`windowsAppUserModelId`)
- testach i skryptach, które go sprawdzają (`git grep io.github.gudaja.flutchat`)

Użyj też własnej nazwy i ikony, żeby użytkownicy odróżniali aplikacje.

## Współpraca, bezpieczeństwo, prywatność

- [CONTRIBUTING.md](CONTRIBUTING.md): styl kodu, bramka jakości, zasady motywu i dostępności.
- [SECURITY.md](SECURITY.md): jak prywatnie zgłosić lukę.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- [docs/prywatnosc.md](docs/prywatnosc.md): co aplikacja przechowuje i z jakimi adresami się łączy.
- [docs/licencje-natywne.md](docs/licencje-natywne.md): licencje dołączanych bibliotek natywnych.
