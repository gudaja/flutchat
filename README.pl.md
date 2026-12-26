# flutchat

[English](README.md)

flutchat to **nieoficjalny** klient [Rocket.Chat](https://www.rocket.chat/) napisany we Flutterze.
Nie jest tworzony, zatwierdzany ani wspierany przez Rocket.Chat Technologies Corp. i nie ma z tą
firmą żadnego związku. Nazwy „Rocket.Chat” używamy tylko po to, żeby powiedzieć, z jakim serwerem
aplikacja się łączy.

Aplikacja łączy się z serwerem Rocket.Chat, którego już używasz (sprawdzana z Rocket.Chat 9.1.2
i w mniejszym zakresie 8.8.4), i trzyma własną kopię pokoi i wiadomości, więc szukanie i historia
działają też bez sieci.

| Komputer, motyw jasny | Telefon, motyw ciemny | Udostępnianie z innej aplikacji |
|---|---|---|
| ![Lista pokoi i rozmowa w oknie na komputerze](docs/zrzuty-aplikacji/komputer-rozmowa-jasny.png) | ![Rozmowa w oknie wielkości telefonu w motywie ciemnym](docs/zrzuty-aplikacji/telefon-rozmowa-ciemny.png) | ![Okno „Udostępnij” z odnośnikiem z innej aplikacji](docs/zrzuty-aplikacji/telefon-udostepnianie.png) |

Zrzuty pochodzą z testu na zmyślonych osobach i pokojach
(`test/zrzuty/zrzuty_aplikacji_golden_test.dart`).

**Stan:** wersja testowa (beta), w budowie. **Licencja:** [MIT](LICENSE).
Dołączane biblioteki, fonty i ikony mają własne licencje (lista na ekranie „O programie”;
biblioteki natywne: [docs/licencje-natywne.md](docs/licencje-natywne.md)).

## Pobieranie

Paczki testowe są na [stronie wydań](https://github.com/gudaja/flutchat/releases). To beta: spodziewaj się błędów i miej
pod ręką oficjalnego klienta.

| Paczka | Jak uruchomić |
|---|---|
| Android (`.apk`, 64-bitowy ARM, Android 7 lub nowszy) | Otwórz plik na telefonie i zezwól na instalowanie z tego źródła. Powiadomień push nie ma. |
| Ubuntu, Debian (`linux-amd64.deb`) | `sudo apt install ./flutchat-*-linux-amd64.deb` dociąga potrzebne pakiety systemowe, dodaje wpis w menu i obsługę linków `rocketchat://`. Sprawdzona na Ubuntu 24.04 i 26.04 oraz Debianie 13. Usuwa ją `sudo apt remove flutchat`. |
| Inny Linux (`linux-x64.tar.gz`) | Rozpakuj, zainstaluj [pakiety systemowe](#linux) z listy „do uruchamiania” i uruchom `flutchat`. Zbudowana na Ubuntu 26.04; starsze dystrybucje mogą nie mieć potrzebnych wersji bibliotek. |
| Windows 10, 64-bitowy (`windows-x64-setup.exe`) | Instaluje dla bieżącego użytkownika, bez uprawnień administratora, i obsługuje linki `rocketchat://`. Plik nie jest podpisany, więc Windows SmartScreen może ostrzegać. Sprawdzony na jednej maszynie wirtualnej z Windows 10 22H2, na Windows 11 nigdy. |
| Windows bez instalacji (`windows-x64.zip`) | Rozpakuj cały katalog i uruchom `flutchat.exe`. Też niepodpisany. |
| Web (`web.zip`) | Dla administratorów serwerów: wgraj pliki do katalogu głównego strony z HTTPS. Gdy jej adres jest inny niż adres serwera Rocket.Chat, zobacz [ustawienia CORS](#web). |

Paczek dla macOS i iOS nie ma, bo aplikacji nigdy tam nie uruchomiono. Sumy kontrolne plików są
w `SHA256SUMS`.

## Co działa

Wszystko poniżej sprawdzono na testowym serwerze Rocket.Chat 9.1.2, głównie na Linuksie i w
Chrome. Na Rocket.Chat 8.8.4 przechodzą automatyczne testy logowania, listy pokoi, historii,
wysyłki, wątków i plików, ale szyfrowania end-to-end tam nie próbowano, a aplikacja pokazuje
informację, że wersja serwera jest stara. Szczegóły są w raportach w [docs/raporty](docs/raporty) i na liście w
[docs/BACKLOG.md](docs/BACKLOG.md).

- Logowanie hasłem, kody dwuskładnikowe (TOTP), dostawcy OAuth ustawieni na serwerze, rejestracja,
  reset hasła, linki zaproszeń, kilka serwerów i kont naraz.
- Lista pokoi (kanały, grupy prywatne, rozmowy bezpośrednie, zespoły, dyskusje), katalog,
  informacje o pokoju i narzędzia moderacji dla właścicieli pokoi.
- Wiadomości: Markdown, kod, KaTeX, wzmianki, emoji, reakcje, wątki, cytaty, przekazywanie,
  edycja, usuwanie, przypięte, gwiazdki, podglądy linków, komendy `/`, bloki aplikacji
  Rocket.Chat (UIKit), szkice, kolejka wysyłki bez sieci. Potwierdzeń odczytu nie ma.
- Pliki: obrazy, odtwarzanie wideo i dźwięku, wiadomości głosowe, kolejka wysyłki, która przetrwa
  ponowne uruchomienie, wklejanie obrazów ze schowka, przeciąganie plików na komputerze. Na
  Androidzie i iOS także zdjęcie lub film z aparatu i wybór z galerii; pobrany plik można otworzyć
  w innej aplikacji.
- Podgląd plików w aplikacji: PDF, tekst i kod, Markdown, tabele (csv, xlsx, ods), dokumenty (docx,
  odt, rtf, epub), prezentacje (pptx, odp), zawartość archiwów (zip, tar, gz), modele 3D (stl, obj,
  ply, 3mf, step) i rysunki (dxf, dwg). Układ jest uproszczony. Lista pobrań pokazuje pobrania
  trwające, zakończone i nieudane.
- Szyfrowanie end-to-end (E2EE) wiadomości i plików w tym samym formacie co oficjalny klient web.
- Lokalne szukanie pełnotekstowe we wszystkich pokojach (także szyfrowanych i bez sieci) i
  opcjonalne lokalne archiwum, które zachowuje wiadomości usuwane przez serwer po terminie.
- Powiadomienia, gdy aplikacja działa (systemowe na Linuksie, Windowsie, Androidzie i w przeglądarce), licznik
  nieprzeczytanych, ikona w zasobniku na komputerze. Zamknięcie okna chowa aplikację do zasobnika
  (do wyłączenia), a aplikacja może startować z systemem.
- Blokada aplikacji kodem PIN z opcjonalnym odblokowaniem odciskiem palca lub twarzą (Android, iOS,
  macOS, Windows), motywy jasny, ciemny, wysokiego kontrastu i własne (także osobne dla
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
| Android | Wersja release uruchamiana na emulatorze Androida 14 (x86_64) i na jednym telefonie z Androidem 16. |
| Windows (x64) | Wersja release i instalator sprawdzone ręcznie na jednej maszynie wirtualnej z Windows 10 22H2. Windows 11 nie próbowano. |
| macOS | Wersja debug kompiluje się w CI. **Nigdy nie uruchomiona.** |
| iOS | Wersja debug kompiluje się w CI bez podpisu. **Nigdy nie uruchomiona.** |

Na platformach, na których aplikacji nie uruchomiono, niczego nie obiecujemy.

## Porównanie z innymi klientami

Stan na grudzień 2026: flutchat (to repozytorium, pierwsza beta), oficjalny klient web z
Rocket.Chat 9.1.2, oficjalna aplikacja na komputer 4.20.0 (Electron), oficjalna aplikacja mobilna
4.79.0 (React Native) i [Ruqola](https://apps.kde.org/ruqola/) 2.9 z projektu KDE (Qt). flutchat,
klient web, aplikację na komputer i Ruqolę uruchomiono na Linuksie; aplikacji mobilnej nie
uruchamiano, jej kolumna pochodzi z dokumentacji i kodu źródłowego. Jeśli coś się nie zgadza albo
jest nieaktualne, zgłoś to, proszę.

### Platformy

| | flutchat | Oficjalny web | Oficjalny na komputer | Oficjalny mobilny | Ruqola |
|---|---|---|---|---|---|
| Linux | tak | w przeglądarce | tak | – | tak |
| Windows | tak (sprawdzony na Windows 10) | w przeglądarce | tak | – | tak |
| macOS | kompiluje się, nigdy nie uruchomiony | w przeglądarce | tak | – | tak |
| Android | tak | – | – | tak | – |
| iOS | kompiluje się, nigdy nie uruchomiony | – | – | tak | – |
| Web | tak (próby w Chrome) | tak | – | – | – |
| Gotowe wydania | beta: Android, Linux, Windows, web | razem z serwerem | tak | sklepy z aplikacjami | tak |
| Licencja | MIT | MIT, część na licencji enterprise | MIT | MIT | GPL/LGPL |

### Funkcje

| | flutchat | Oficjalny web | Oficjalny na komputer | Oficjalny mobilny | Ruqola |
|---|---|---|---|---|---|
| Powiadomienia push przy zamkniętej aplikacji | **nie** | nie | nie | tak | nie |
| Rozmowy głosowe i wideo w aplikacji | **nie**, konferencje otwierają się w przeglądarce | tak¹ | tak¹, z udostępnianiem ekranu | tak¹ | konferencje otwierają się w przeglądarce |
| Potwierdzenia odczytu¹ | **nie** | tak | tak | tak | tak |
| Administracja serwerem | **nie** | tak | tak | w widoku strony | tak, częściowo |
| Omnichannel (obsługa czatu z klientami) | **nie** | tak | tak | tak¹ | nie |
| Szyfrowanie end-to-end | tak, bez audytu | tak | tak | tak | tak, od wersji 2.9 |
| Kilka serwerów naraz | tak | – | tak | tak | tak |
| Czytanie historii bez połączenia | tak | nie, strona się nie ładuje | nie, pokazuje błąd ładowania | to, co było wczytane | eksperymentalnie, włączane z menu |
| Szukanie w wiadomościach | na urządzeniu, we wszystkich pokojach naraz | na serwerze² | na serwerze² | na serwerze, w jednym pokoju | na serwerze, w jednym pokoju |
| Szukanie w pokojach szyfrowanych | tak, we wszystkich naraz | nie | nie³ | w jednym pokoju, w wiadomościach zapisanych na urządzeniu | nie |
| Zachowanie wiadomości, które serwer usuwa po terminie | do włączenia | nie | nie | nie | nie sprawdzono |
| Podgląd plików w aplikacji | obrazy, wideo, dźwięk, PDF, tekst i kod, tabele, dokumenty, prezentacje, zawartość archiwów, modele 3D, rysunki CAD | obrazy, wideo, dźwięk | obrazy, wideo, dźwięk, PDF, Markdown | obrazy, wideo, dźwięk; inne pliki przez system | obrazy, wideo, dźwięk |
| Blokada aplikacji | PIN, odcisk palca, twarz | – | nie | PIN, odcisk palca, twarz | nie |
| Motywy | jasny, ciemny, czarny, wysoki kontrast, własne, osobne dla serwera | jasny, ciemny, wysoki kontrast | jak w web | jasny, ciemny, czarny | schematy kolorów KDE |
| Sprawdzanie pisowni | **nie** | przez przeglądarkę | tak | przez klawiaturę telefonu | tak |
| Języki interfejsu | **2** (polski, angielski) | kilkadziesiąt | kilkadziesiąt | kilkadziesiąt | kilkadziesiąt |

¹ Zależnie od funkcji wymaga płatnej licencji albo dostawcy konferencji ustawionego na serwerze.<br>
² W jednym pokoju, chyba że administrator włączy szukanie globalne, które Rocket.Chat 9.1.2
oznacza jako beta i domyślnie ma wyłączone.<br>
³ Kod źródłowy aplikacji ma już lokalny indeks zaszyfrowanych wiadomości, ale wersja 4.20.0 go nie
zawiera.

### Pamięć i procesor

| | flutchat | Oficjalny web (Chrome) | Oficjalny na komputer | Ruqola |
|---|---|---|---|---|
| Pamięć po starcie, z listą pokoi | 188 MB (185–189) | 540 MB (539–540) | 564 MB (562–588) | 138 MB (137–139) |
| Pamięć po używaniu | 208 MB (200–209) | 559 MB (559–563) | 589 MB (587–609) | 160 MB (159–160) |
| Czas procesora na start (pierwsze 20 s) | 1,2 s | 4,4 s (4,2–4,7) | 8,6 s (8,2–8,7) | 1,9 s |
| Czas procesora na serię „używanie” | 5,8 s (5,7–6,1) | 12,9 s (12,7–13,4) | 12,1 s (11,4–12,1) | 0,9 s |
| Procesor w spoczynku, z listą pokoi | 0,0% | 3,4% (3,1–3,5) | 5,1% (4,9–5,5) | 0,1% (0,1–0,3) |
| Procesor w spoczynku, z otwartym pokojem | 1,9% | 3,1% (1,6–3,2) | 1,4% (1,3–1,5) | 0,1% |
| Liczba procesów | 1 | 12 | 8 | 1 |

Procent to udział jednego rdzenia.

Jak mierzono (25.12.2026): jeden komputer z Linuksem (AMD Ryzen 7, zintegrowana grafika Radeon,
Ubuntu 26.04, GNOME/Wayland, aplikacje X11 z akceleracją grafiki), lokalny serwer Rocket.Chat
9.1.2, to samo konto z około 100 pokojami, w tym jednym z 1500 wiadomościami i obrazami,
zmaksymalizowane okno 1280×800. Mediana z 3 przebiegów (w nawiasie zakres). Pamięć to PSS zsumowane
po wszystkich procesach klienta, więc wspólne biblioteki nie liczą się wielokrotnie; nie obejmuje
pamięci sterownika grafiki. „Używanie” to wszędzie ta sama seria kliknięć i ruchów kółka: otwarcie
długiego pokoju, przewijanie w górę, otwarcie 10 innych pokoi; ten sam ruch kółka przewija w każdym
kliencie inną odległość, więc ten wiersz jest tylko orientacyjny. Klient web działał we własnej
kopii Chrome 159 z jedną kartą, więc jego wynik obejmuje przeglądarkę. Na komputerze pracowały też
inne programy, a na innych systemach wyniki będą inne. Aplikacji mobilnych nie porównywano.

### Co wyróżnia flutchat

- **Jedna aplikacja na telefon, komputer i przeglądarkę.** Oficjalne klienty to trzy osobne
  projekty, a Ruqola jest tylko na komputery.
- **Szukanie na Twoim urządzeniu:** we wszystkich pokojach naraz, także szyfrowanych i bez sieci,
  po fragmentach słów i bez zważania na ogonki. Serwer nie widzi, czego szukasz.
- **Historia, która zostaje u Ciebie:** opcjonalne lokalne archiwum zachowuje wiadomości i pliki
  usuwane przez serwer po terminie i ma eksport zabezpieczony hasłem.
- **Podgląd plików bez innych programów,** także plików Word, Excel i PowerPoint, modeli STL, OBJ,
  PLY, 3MF i STEP oraz rysunków DXF i DWG. Układ jest uproszczony, a pliki nie trafiają do żadnej
  zewnętrznej usługi.
- **Przełączniki prywatności:** opcjonalne szyfrowanie lokalnej bazy i usuwanie położenia ze zdjęć
  przed wysłaniem.

### Kiedy lepszy będzie inny klient

Gdy potrzebujesz powiadomień push na telefonie, rozmów w aplikacji, administracji, omnichannel albo
potwierdzeń odczytu; gdy chcesz sprawdzonej, podpisanej aplikacji ze sklepu; albo gdy używasz
macOS lub iOS, gdzie flutchata nigdy nie uruchomiono. Wtedy wybierz oficjalne aplikacje
albo Ruqolę na pulpicie KDE, która była też najlżejsza w tym pomiarze.

## Znane ograniczenia

- **Brak powiadomień push.** Android i iOS dostają powiadomienia tylko, dopóki aplikacja ma
  połączenie z serwerem; nie ma Firebase ani APNs.
- **Baza na urządzeniu domyślnie nie jest szyfrowana.** Wiadomości, także odszyfrowana treść pokoi
  z E2EE, i indeks szukania leżą w zwykłych plikach SQLite, chyba że włączysz „Szyfruj bazę
  wiadomości” w Preferencjach. Przełącznik nie obejmuje pobranych plików, więc szyfrowanie całego
  dysku nadal warto mieć. Tokeny i klucze są w systemowym magazynie sekretów (zob.
  [docs/prywatnosc.md](docs/prywatnosc.md)).
- **E2EE** nie przeszło audytu poza projektem. Zgodność sprawdzono z formatem oficjalnego klienta
  web, z oficjalnymi aplikacjami mobilnymi nie.
- **SAML** w Rocket.Chat 9.1 wymaga licencji Enterprise na serwerze; stronę klienta sprawdzono
  tylko na atrapie serwera. **Logowania CAS** aplikacja nie obsługuje: serwer oddaje token tylko
  oknu przeglądarki, którego natywna aplikacja nie odbierze.
- Odblokowanie odciskiem palca lub twarzą nie zauważa, że ktoś dodał na urządzeniu nowy odcisk lub
  twarz. Na Linuksie i w przeglądarce jest tylko PIN.
- Nie ma natywnych rozmów audio i wideo; konferencje otwierają się w przeglądarce.
- Udostępnianie do aplikacji z innych aplikacji jest tylko na Androidzie (bez rozszerzenia iOS).
- Na Linuksie wiadomości głosowe wymagają programów `parecord` i `pactl` (`pulseaudio-utils`,
  działa też z PipeWire przez `pipewire-pulse`) oraz `ffmpeg`. Bez działającego Secret Service
  (GNOME Keyring, KWallet…) logowanie trwa tylko do zamknięcia aplikacji.
- Na emulatorze Androida wideo nie pokazywało obrazu (renderowanie programowe); dźwięk działa.
- Nie ma aplikacji w sklepach ani automatycznych aktualizacji, a paczki są tylko dla Androida,
  Linuksa, Windowsa i przeglądarki.

## Budowanie

### Flutter

Projekt przypina Flutter **3.50.3** w [`.fvmrc`](.fvmrc) (Dart 3.14). Z [FVM](https://fvm.app/):
`fvm install`. Skrypty w `tool/` biorą kopię z FVM, gdy jest zainstalowana
(`~/fvm/versions/3.50.3`), a w przeciwnym razie `flutter` z `PATH`; można też ustawić `FLUTTER`
i `DART`.

```bash
git clone https://github.com/gudaja/flutchat.git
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
tool/package_deb.sh dist           # .deb z tego wydania, do katalogu dist/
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

Wersję release podpisuje klucz opisany w `android/key.properties` (poza gitem: `storeFile`,
`storePassword`, `keyAlias`, `keyPassword`). Bez tego pliku dostaje klucz debug, dobry do prób u
siebie, ale nie do publikowania.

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

### Windows

Potrzebne jest Visual Studio z zestawem „Programowanie aplikacji klasycznych w języku C++”
i składnikiem C++ ATL. Przed pierwszym budowaniem **włącz tryb dewelopera** (Ustawienia → Dla
deweloperów): podgląd PDF (pdfrx) buduje PDFium przez hook natywnych zasobów, który tworzy
dowiązania symboliczne, i bez tego trybu budowanie kończy się błędem.

```powershell
flutter build windows --release
```

Wynik jest w `build\windows\x64\runner\Release`. `tool\package_windows.ps1 KATALOG` pakuje go do
zip, a gdy zmienna `ISCC` wskazuje `ISCC.exe` z Inno Setup, także do instalatora dla bieżącego
użytkownika (bez uprawnień administratora). Pliki nie są podpisane, więc Windows SmartScreen może
przed nimi ostrzegać.

### macOS, iOS

Zwykłe budowanie Fluttera (`flutter build macos|ios`). Kompiluje się w CI, ale nigdy nie było
uruchamiane; należy spodziewać się problemów. Pierwsze budowanie pobiera xcframework PDFium
z GitHuba (`espresso3389/pdfium-xcframework`) w trakcie `pod install`.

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
