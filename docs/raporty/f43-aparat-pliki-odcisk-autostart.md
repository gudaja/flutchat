# f43: aparat i galeria, otwieranie plików, odcisk palca, autostart i zasobnik

Gałąź `pc2/f43-aparat-pliki-odcisk-autostart`. Cztery zaakceptowane biblioteki (`image_picker`,
`open_filex`, `local_auth`, `launch_at_startup`), każda za własnym małym interfejsem; innych
bezpośrednich zależności nie dodałem.

## Co zrobione

### 1. Aparat i galeria (MED-10, MED-08)

- Interfejs `DeviceCamera` (`lib/src/media/device_camera.dart`), implementacja na `image_picker`
  (`device_camera_picker.dart`), atrapa `NoDeviceCamera` na komputery, web i testy.
- Spinacz na Androidzie i iOS otwiera menu „Zrób zdjęcie”, „Nagraj film”, „Zdjęcia i filmy”,
  „Pliki” (`lib/src/room/composer/attach_menu.dart`); na komputerach i w przeglądarce od razu
  wybór plików, jak dotąd. Wynik trafia do istniejącego okna wysyłki.
- Odmowa dostępu do aparatu albo zdjęć i brak aparatu: komunikat z podpowiedzią, gdzie to
  zmienić (`attachCameraDenied`, `attachPhotosDenied`, `attachNoCamera`).
- Nazwy plików: `IMG_rrrrMMdd_GGmmss.jpg` / `VID_…`; pliki z galerii zachowują nazwę po
  `safeFileName`.
- Pliki z aparatu są przenoszone do własnego katalogu `flutchat-capture-…` w katalogu
  tymczasowym (`temp_files_io.dart`). Usuwamy je po wysłaniu (kolejka wysyłek, `release`),
  po rezygnacji w oknie wysyłki, po usunięciu pozycji z okna i przy starcie (te starsze niż 7 dni).
  Pliki wybrane z dysku nigdy nie są usuwane.
- Odzyskiwanie po zamknięciu przez Androida (`retrieveLostData`): przed otwarciem aparatu pole
  wiadomości zapisuje w preferencjach konto, pokój i wątek (`CaptureRecovery`). Po ponownym
  starcie aplikacja otwiera ten pokój (`app.dart`, gdy konto jest otwarte i po odblokowaniu),
  a pole pokazuje okno wysyłki. Bez zapisanego pola odzyskany plik jest usuwany, a nie wysyłany.
- Opisy w `Info.plist`: `NSCameraUsageDescription`, `NSFaceIDUsageDescription`, rozszerzony
  `NSMicrophoneUsageDescription` (dźwięk filmów). Projekt nie ma tłumaczeń plist
  (`InfoPlist.strings`), więc tylko po polsku, jak istniejące wpisy.
- **GPS:** oryginał (Rocket.Chat.ReactNative, `useChooseMedia` + `react-native-image-crop-picker`)
  ma `includeExif: true`. Zdjęcia z aparatu przechodzą tam przez przycinanie i `forceJpg`,
  a pliki z galerii idą bez zmian; położenia nie usuwa celowo. U nas zdjęcia idą bez zmian (bez
  kompresji, `requestFullMetadata: false` na iOS), nie deklarujemy `ACCESS_MEDIA_LOCATION` ani
  `CAMERA`. Android usuwa położenie ze zdjęć z galerii aplikacjom bez tego uprawnienia; zdjęcie
  z aplikacji aparatu ma położenie, jeśli aparat je zapisuje. Opisałem to w
  `docs/prywatnosc.md` i `docs/privacy.md`, razem z ustawieniem serwera, które usuwa metadane.

### 2. Otwieranie plików (MED-06, część NAP-44)

- Interfejs `FileOpener` (`lib/src/media/file_opener.dart`).
  - Android i iOS: kanał `open_file`, czyli natywna część `open_filex`.
  - Komputery: `url_launcher` z `file://`.
  - `OpenFilex.open` z Darta celowo nie jest wołane: o gałęzi decyduje tam prawdziwy system
    (`Platform.isAndroid`), a na Windows uruchamia `cmd /c start <ścieżka>`, gdzie `&` i `|`
    w nazwie od nadawcy są poleceniami. Na Linuksie woła `xdg-open`.
- Telefon: przy pliku są „Otwórz plik” (pobranie do `cache/flutchat-open/<pid>-…/<nazwa>`
  i otwarcie w innej aplikacji) oraz „Pobierz” (systemowe okno zapisu, czyli „Zapisz jako”).
- Android: dostawca `com.crazecoder.openfile.FileProvider` z biblioteki ma nadpisane ścieżki
  (`tools:replace`). Zamiast `root-path "."` (cały dysk) udostępnia tylko
  `<cache-path path="flutchat-open/">`. Inna aplikacja dostaje `content://` z prawem tylko do
  odczytu (`grantUriPermissions`, bez eksportu).
- Pliki wykonywalne: `isProgramFile` sprawdza też nazwę po `safeFileName`. Dla programu nie ma
  „Otwórz”, zostaje „Pobierz” (telefon) albo „Pokaż w folderze” z ostrzeżeniem (komputer).
- Traversal, podwójne rozszerzenia, RTL: nazwa idzie przez `safeFileName`, który usuwa znaki
  sterujące i kierunku tekstu (U+202E…) i zamienia `/`, `\` i inne znaki. `createOpenTarget`
  dodatkowo odrzuca `/`, `\`, `..` i pustą nazwę; „..” dostaje nazwę `file`. `faktura.pdf.exe`
  to program, a `zdjęcie‮exe.jpg` naprawdę jest `.jpg` (testy w `test/media/file_open_test.dart`).
- Plik z pokoju szyfrowanego leży odszyfrowany w `cache/flutchat-open` aplikacji (prywatny
  katalog, wyłączony z kopii). Usuwamy go przy wylogowaniu (`AccountMedia.wipe` →
  `deleteOpenedFiles`) i przy następnym starcie (`sweepOpenedFiles`, pomija katalogi
  działającego procesu); system może usunąć go wcześniej. Aplikacja, która plik otworzyła, może
  zrobić własną kopię, nad którą nie mamy kontroli. Opisane w dokumentach prywatności.
- Brak aplikacji do typu pliku: status `contentFileNoApp` z podpowiedzią „Pobierz”.

### 3. Odcisk palca / twarz (reszta PRF-08)

- Interfejs `BiometricAuth` (`lib/src/app_lock/biometric_auth.dart`) na `local_auth`.
  `platformBiometrics()` zwraca null na web i Linuksie, więc tam opcja jest ukryta.
- Przełącznik w „Blokada aplikacji” (`biometric_unlock_section.dart`): domyślnie wyłączony,
  widoczny tylko przy ustawionym PIN-ie. Jest nieaktywny z wyjaśnieniem, gdy urządzenie nie ma
  czytnika albo nic nie zarejestrowano. Włączenie wymaga PIN-u, a potem udanego sprawdzenia
  odcisku; wyłączenie nie wymaga PIN-u.
- Ekran blokady: przycisk przez `LockScreen.alternativeUnlock`; PIN zawsze działa obok. Na
  telefonie okno odcisku otwiera się samo raz na zablokowanie.
- Bezpieczeństwo:
  - anulowanie, `lockedOut`, błąd i brak czytnika nie odblokowują;
  - udany odcisk nie zeruje licznika złych PIN-ów (osobna ścieżka w kontrolerze);
  - uszkodzony albo nieczytelny zapis blokady nie da się ominąć odciskiem.
- Zmiana zarejestrowanych odcisków: `local_auth` jej nie wykrywa. Wykrycie wymagałoby klucza
  Keystore/Keychain unieważnianego przy zmianie odcisków, czyli natywnego kodu poza zakresem.
  Opisałem to w README („Known limitations”).
- Android: `MainActivity` dziedziczy po `FlutterFragmentActivity`. Motywy zmieniłem na
  `Theme.AppCompat…`, bo okno biometrii na Androidzie ≤ 8 tego wymaga; do tego jawna zależność
  `androidx.appcompat:appcompat:1.6.1` (ta sama wersja przychodzi z `open_filex`).
  Udostępnianie (`ShareActivity` → `onNewIntent`) i linki (`intent-filter` w manifeście) się nie
  zmieniły; test manifestu to pilnuje.
- Okno systemowe Androida ma domyślny angielski tytuł biblioteki: `AndroidAuthMessages` nie jest
  eksportowane z `local_auth` 3.0.4, więc nie da się podać polskiego tekstu bez sięgania do
  pakietu platformowego (nowa bezpośrednia zależność).

### 4. Autostart i zasobnik (SYS-10)

- Interfejs `LaunchAtLoginPort` i model `DesktopStartup` (`lib/src/desktop/autostart.dart`),
  implementacja `NativeLaunchAtLogin` na `launch_at_startup` 0.6.0 (`autostart_native.dart`).
- Sekcja preferencji „Okno i uruchamianie” (`desktop_startup_section.dart`):
  - „Zamykaj do zasobnika” z opisem (przeniesione z „Powiadomień”);
  - „Uruchamiaj razem z systemem”, domyślnie wyłączone; stan zawsze czytany z systemu;
  - „Po uruchomieniu z systemem tylko ikona w zasobniku” (gdy jest zasobnik i autostart włączony).
- Linux: plik `$XDG_CONFIG_HOME/autostart/io.github.gudaja.flutchat.desktop`.
  - Wpis wyłączony w środowisku (`Hidden=true`, `X-GNOME-Autostart-enabled=false`) liczy się
    jako wyłączony.
  - Przy AppImage `Exec` wskazuje plik obrazu (`$APPIMAGE`), a nie katalog `/tmp/.mount_…`.
  - Przy każdym starcie włączony wpis jest zapisywany od nowa z bieżącą ścieżką (przeniesiony
    obraz, nowa wersja).
  - W Flatpaku i Snapie opcja jest ukryta (zapis trafiłby do piaskownicy).
- Start w zasobniku: argument `--start-in-tray`. Na Linuksie runner (`my_application.cc`) w ogóle
  nie pokazuje okna, gdy zasobnik działa. Na Windows okno chowa Dart po starcie, więc może
  mignąć. Bez zasobnika okno się pokazuje. Zapamiętane położenie okno dostaje przy pierwszym
  pokazaniu; do tego czasu położenie nie jest nadpisywane.
- macOS: `SMAppService` (macOS 13+) uruchamia aplikację bez argumentów, więc nie ma startu
  w zasobniku. Gdy system czeka na zgodę, pokazujemy podpowiedź (Ustawienia systemowe →
  Ogólne → Rzeczy otwierane podczas logowania). Żadnych zmian natywnych wymagających konta Apple.
- Zamykanie do zasobnika jest teraz **domyślnie włączone** (zlecenie: „zamknięcie okna chowa do
  zasobnika, gdy zasobnik działa”). Za pierwszym razem pojawia się powiadomienie systemowe
  „flutchat działa dalej w zasobniku” z informacją, gdzie to wyłączyć. Bez zasobnika okno
  zamyka się jak dotąd.

### 5. Dokumentacja

README (funkcje, uprawnienia, tabela funkcja × platforma, ograniczenie odcisku),
`docs/prywatnosc.md` i `docs/privacy.md` (pliki z aparatu, pliki do otwarcia z odszyfrowanymi,
wpis autostartu, położenie w zdjęciach, biometria, uprawnienia Androida i iOS). „O programie”
bez zmian: licencje nowych pakietów (BSD-3 i MIT) Flutter dodaje sam z ich plików `LICENSE`.

## Funkcja × platforma

| Funkcja | Linux | Android | iOS | Windows | macOS | Web |
|---|---|---|---|---|---|---|
| Menu aparatu, filmu, galerii | n/d (wybór plików) | **na żywo** (emulator, przegląd); film tylko testy | tylko testy | n/d | n/d | n/d |
| Odzyskanie zdjęcia po zamknięciu | n/d | **na żywo** (emulator, przegląd) | n/d | n/d | n/d | n/d |
| Otwieranie pobranego pliku | **na żywo** | **na żywo po poprawce** (emulator, przegląd) | tylko testy | tylko testy | tylko testy | n/d (pobieranie przeglądarki) |
| Odcisk palca / twarz | n/d (ukryte) | **na żywo po poprawce** (emulator, przegląd) | tylko testy | tylko testy | tylko testy | n/d |
| Uruchamiaj razem z systemem | **na żywo** | n/d | n/d | tylko testy | tylko testy | n/d |
| Start tylko z ikoną w zasobniku | **na żywo** | n/d | n/d | tylko testy | n/d | n/d |
| Zamykanie do zasobnika + powiadomienie | **na żywo** | n/d | n/d | tylko testy | tylko testy | n/d |

## Próba na żywo (Linux)

Wydanie (`flutter build linux --release`) na własnym Xvfb, z własną szyną sesji
(`test/helpers/linux_live_session.sh`, konfiguracja `linux_session_bus.conf`), odizolowanymi
`HOME`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_RUNTIME_DIR` i atrapą zasobnika i powiadomień
(`fake_desktop_bus.py`). Okno zapisu obsłużyła mała atrapa portalu `FileChooser.SaveFile`, a za
domyślną aplikację dla `text/plain` służyła atrapa zapisująca ścieżkę; oba narzędzia trzymałem
poza repozytorium. Konto i pokój utworzyłem na serwerze testowym i na koniec usunąłem
(z sierotą po pierwszej nieudanej próbie wysłania pliku).

- Pobranie pliku z pokoju przez okno zapisu, potem „Otwórz plik”: domyślna aplikacja dostała
  ścieżkę zapisanego pliku.
- Autostart:
  - domyślnie wyłączony, katalogu `autostart` nie było;
  - włączenie tworzy `.desktop` z `Exec=<bundle>/flutchat`, a „tylko ikona w zasobniku” dopisuje
    `--start-in-tray`;
  - wpis ręcznie przestawiony na `Hidden=true` po restarcie: przełącznik pokazuje „wyłączone”,
    a plik nie jest nadpisywany;
  - ponowne włączenie zapisuje `Hidden=false`, wyłączenie usuwa plik;
  - z `APPIMAGE=…/Flutchat-x86_64.AppImage` wpis ma `Exec=<plik AppImage> --start-in-tray`.
- Zasobnik:
  - zamknięcie okna (WM_DELETE_WINDOW) chowa okno, proces działa i pojawia się jedno
    powiadomienie;
  - po przywróceniu kliknięciem ikony (StatusNotifierItem.Activate) i drugim zamknięciu
    powiadomienia już nie ma.
- Start z `--start-in-tray`: przez 11 s żadne okno nie było widoczne, ikona była zarejestrowana.
  Kliknięcie ikony pokazało okno z zapamiętanym rozmiarem 1400×900.
- W logach aplikacji nie było wyjątków (tylko ostrzeżenia Mesa i brak ustawień portalu z atrapy).

## Wyniki testów i budowania

- `tool/check.sh --golden`: wszystkie kroki OK (format, analyze, testy flutchat i wszystkich
  pakietów, goldeny).
- Nowe testy:
  - `test/media/capture_files_test.dart` (15);
  - `test/media/file_open_test.dart` (7);
  - `test/app_lock/biometric_unlock_test.dart` (10);
  - `test/desktop/autostart_test.dart` (15);
  - grupa „aparat na telefonie” w `test/room/composer_bar_test.dart` (6);
  - „start z systemem w zasobniku” w `test/desktop/desktop_shell_test.dart` (6);
  - trzy testy f43 w `test/android/manifest_test.dart` (uprawnienia, dostawca plików,
    FragmentActivity + AppCompat, Info.plist).
- Zmienione testy:
  - `attachments_test.dart`: telefon otwiera przez kanał `open_file`, nie przez `url_launcher`;
  - `desktop_parts_test.dart`: domyślne zamykanie do zasobnika;
  - kompozytor: harnessy podają `NoDeviceCamera`, bo testy działają jako Android.
- Goldeny: 65 obrazów (`device_files`, `komendy`, `listy`, `pliki`, `podglad`, `tresc`) ma
  przy pliku przycisk „Otwórz plik” obok „Pobierz”, bo testy działają jako Android. Obejrzałem
  `pliki/light_touch` i `komendy/lista_light_desktop`; program (`instalator.exe`) ma tylko
  „Pobierz”.
- Budowanie: `flutter build linux --release` OK, `flutter build web --release` OK,
  `tool/build.sh apk-release` OK (48 MB).

## Biblioteki

| Biblioteka | Wersja | Licencja | Pakiety pośrednie (nowe) | Do manifestu Androida dopisuje | Co zrobiłem |
|---|---|---|---|---|---|
| image_picker | 1.2.4 | BSD-3 | image_picker_android 0.8.13+26, _ios 0.8.13+16, _for_web 3.1.1, _linux 0.2.2, _macos 0.2.2+1, _windows 0.2.2, _platform_interface 2.11.2, file_selector_linux 0.9.4+1 / _macos 0.9.5+2 / _windows 0.9.3+6 / _platform_interface 2.7.0, flutter_plugin_android_lifecycle 2.0.35 | dostawca `ImagePickerFileProvider` (cache), usługa photo pickera (moduł Play) | zostawione (potrzebne); `CAMERA` nie deklarujemy |
| open_filex | 5.0.0 | BSD-3 | brak nowych Dartowych; Android: androidx.appcompat 1.6.1 | `READ_EXTERNAL_STORAGE` (≤32), `READ_MEDIA_IMAGES/VIDEO/AUDIO`, dostawca z `root-path "."`; w starszych wersjach też `REQUEST_INSTALL_PACKAGES` | uprawnienia usunięte (`tools:node="remove"`), także `READ_MEDIA_VISUAL_USER_SELECTED` i `REQUEST_INSTALL_PACKAGES` na zapas; ścieżki dostawcy zawężone do `cache/flutchat-open` |
| local_auth | 3.0.4 | BSD-3 | local_auth_android 2.4.0 (androidx.biometric 1.1.0, fragment), _darwin 2.2.0, _windows 2.0.2, _platform_interface 1.1.0 | `USE_BIOMETRIC`, `USE_FINGERPRINT` (z androidx.biometric) | zostawione; `FlutterFragmentActivity`, motyw AppCompat |
| launch_at_startup | 0.6.0 | MIT | brak nowych: nativeapi / nativeapi_flutter / cnativeapi 0.6.3 były już w zależnościach (window_manager, tray_manager) | nic | brak dużej biblioteki natywnej, więc nie było powodu cofać wersji |

Wszystkie wersje działają z Flutterem 3.50.3 (analyze i testy bez ostrzeżeń, wydania się
budują). Scalony manifest sprawdziłem w APK (`aapt2 dump`): usunięte uprawnienia nie
występują, dostawca `open_filex` wskazuje `xml/flutchat_open_paths`.

## Decyzje (bez możliwości zapytania)

- Zmiany poza dosłownym zakresem plików, każda jak najmniejsza:
  - `lib/main.dart`: sprzątanie plików przy starcie, biometria, odzyskanie zdjęcia, argument
    `--start-in-tray`, powiadomienie o zasobniku;
  - `lib/src/app/app.dart`: otwarcie pokoju z odzyskanym zdjęciem;
  - `lib/src/room/composer_bar.dart`: menu spinacza (`lib/src/room/composer` to katalog obok,
    a sam pasek jest plikiem nad nim);
  - `lib/src/room/content/file_download.dart`: wstawki `FileOpener`, `openHere`, `noApp`,
    przycisk na telefonie;
  - testy kompozytora i załączników, `test/helpers/desktop_fakes.dart` (`deferShow`).
- Etykieta przycisku zapisu na telefonie została „Pobierz” (nie „Zapisz jako…”); komunikat
  braku aplikacji wskazuje ten przycisk.
- Zamykanie do zasobnika domyślnie włączone, z jednorazowym powiadomieniem i wyłącznikiem
  w preferencjach.
- Odcisk palca działa także w czasie przerwy po złych PIN-ach: przerwa chroni przed zgadywaniem
  PIN-u, a odcisk jest osobnym czynnikiem; licznik złych PIN-ów zostaje.
- Windows Hello może przyjąć PIN Windows Hello zamiast odcisku (tak działa system);
  `biometricOnly` jest tam niedostępne.
- Plik do otwarcia trafia do katalogu z numerem procesu, żeby sprzątanie przy starcie drugiej
  kopii (Linux) nie usunęło plików działającej.

## Czego nie zrobiono / nie sprawdzono

- **Android na żywo:** SDK nie ma obrazu systemu (`system-images`), a zlecenie zabrania
  instalowania. Aparat, galeria, odzyskanie zdjęcia, FileProvider w innej aplikacji i okno
  biometrii są sprawdzone tylko testami i analizą scalonego manifestu APK.
- **iOS, macOS, Windows:** nie da się ich zbudować ani uruchomić na Linuksie, więc tylko testy.
  Nie sprawdzone: Face ID/Touch ID, Windows Hello, wpis `Run` w rejestrze, `SMAppService`,
  mignięcie okna przy starcie w zasobniku na Windows.
- Linux bez zasobnika przy `--start-in-tray` (runner pokazuje okno) jest sprawdzony tylko testem
  powłoki; na żywo próbowałem tylko z atrapą zasobnika.
- Wykrywanie zmiany zarejestrowanych odcisków (wymaga natywnego klucza) i polski tytuł okna
  biometrii na Androidzie: opisane wyżej.
- `Exec` w pliku autostartu: `nativeapi` dodaje cudzysłowy przy spacjach i `"`/`\`, ale nie
  podwaja `%` (specyfikacja XDG). Ścieżka z `%` jest mało prawdopodobna; nie poprawiałem
  biblioteki.

## Przegląd

Niezależny przegląd zmiany (`b7d130f..d83f9b5`): kod, wydanie x86_64 na jednorazowym emulatorze
(`system-images;android-34;google_apis;x86_64`, obraz był w SDK; punkt „Android na żywo” wyżej
jest nieaktualny) i krótko Linux na Xvfb. Konta, pokój i AVD były jednorazowe i zostały usunięte.

### Poprawione

Każda poprawka w osobnym commicie; test bez niej nie przechodzi albo błąd był widoczny na
emulatorze.

| Błąd | Dowód | Poprawka |
|---|---|---|
| Android: „Otwórz plik” zawsze kończył się „Nie udało się otworzyć pliku”. `Directory.systemTemp` to na Androidzie `code_cache`, a dostawca plików zna tylko `cache` (`cache-path`), więc `FileProvider.getUriForFile` rzucał `IllegalArgumentException` | logcat: „Failed to find configured root that contains …/code_cache/flutchat-open/…” | katalog `flutchat-open` w `cache` aplikacji (`openFilesRoot`, z `appStoragePaths`); test w `test/media/file_open_test.dart` sprawdza też ścieżki z `flutchat_open_paths.xml` |
| Android (i iOS): udany odcisk palca niczego nie odblokowywał, ani z przycisku, ani z okna pokazanego samo. Okno systemu przełącza aplikację w `inactive`, a zasłona zastępowała wtedy ekran blokady: przycisk znikał razem z oczekującym wynikiem | emulator: `adb emu finger touch` zarejestrowanym palcem, ekran blokady zostaje; test „okno systemu przełącza aplikację w tło” | przy zablokowanej aplikacji zostaje ekran blokady (treści na nim nie ma); test, że spóźniony wynik nie odblokowuje następnego zablokowania |
| Android: treść udostępniona przy zimnym starcie przepadała. `FlutterFragmentActivity` konfiguruje silnik dopiero po `onCreate`, więc kanału udostępniania jeszcze nie było | emulator: `SEND` do `ShareActivity` po `force-stop`, po odblokowaniu brak okna „Udostępnij”; po poprawce okno jest i tekst trafia do pokoju | intencja obsługiwana w `configureFlutterEngine` (raz, nie przy odtworzeniu aktywności) |
| Wylogowanie zostawiało zdjęcia z aparatu czekające w kolejce wysyłek (do 7 dni) | test „wylogowanie usuwa zdjęcie czekające w kolejce” | `UploadManager.releaseAll` w `AccountMedia.wipe` |
| Lista programów bez „Otwórz” nie miała m.in. `.settingcontent-ms`, `.library-ms`, `.xll`, `.pyw`, `.sct`, `.appinstaller` (Windows), `.fileloc`, `.mpkg` (macOS), `.xapk`, `.apks` (Android), `.flatpakref` (Linux) | test „typowe programy systemów” | rozszerzenia dopisane |

### Sprawdzone na emulatorze (Android 14, po poprawkach)

- Spinacz: menu „Zrób zdjęcie”, „Nagraj film”, „Zdjęcia i filmy”, „Pliki”. Zdjęcie aplikacją
  aparatu bez pytania o uprawnienia, okno wysyłki z `IMG_…jpg`; rezygnacja usuwa katalog
  `flutchat-capture-…`, wysłanie też.
- Galeria (systemowy wybór dokumentów): dwa pliki naraz, wysłane, katalogi usunięte.
- Brak aplikacji aparatu (`pm disable-user`): „Na tym urządzeniu nie ma aplikacji aparatu”.
  Odmowy uprawnień na Androidzie nie ma: aplikacja nie deklaruje `CAMERA` ani uprawnień do
  pamięci, więc nic nie pyta.
- Zabicie procesu w czasie aparatu (`am kill`), potem „Gotowe”: nowy proces pokazuje okno wysyłki
  w tym samym pokoju; także z blokadą (najpierw odcisk palca, potem okno). Zapis pola znika.
- Otwieranie: `.txt` → wybór aplikacji, `content://…/open/<pid>-…/notatka.txt` z prawem tylko do
  odczytu tego jednego pliku dla aplikacji docelowej (`dumpsys activity permissions`: `mode=0x1`);
  plik bez znanego typu → `*/*`; `.zip` bez aplikacji → „Żadna aplikacja … Pobierz”; `.apk` ma
  tylko „Pobierz”. W scalonym manifeście dostawca `exported=false`, ścieżki tylko
  `flutchat_open_paths`. Wylogowanie usuwa `cache/flutchat-open`, start sprząta katalogi
  poprzedniego procesu.
- Typ z serwera inny niż rozszerzenie (`paczka.zip` wysłany jako
  `application/vnd.android.package-archive`): do kanału idzie typ z rozszerzenia
  (`application/x-zip-compressed`), instalator się nie otwiera.
- Odcisk palca (PIN urządzenia, palec zapisany przez `adb emu finger touch`): włączenie wymaga
  kodu (zły kod: „Zły kod PIN”) i palca (anulowanie: nie włącza); po zablokowaniu okno samo,
  zły palec nie odblokowuje, dobry odblokowuje; aplikacja w tle w trakcie okna nie odblokowuje;
  pięć złych palców: „Za dużo prób…”, kod PIN działa dalej.
- Udostępnianie z działającej aplikacji i z zimnego startu (przez ekran blokady), linki
  `rocketchat://room` z zimnego startu i z tła, obrót ekranu (bez powtórnego okna udostępniania),
  ekran startowy w jasnym i ciemnym motywie systemu.

### Linux (Xvfb, bez zasobnika)

`--start-in-tray` bez usługi zasobnika: okno się pokazuje. Zamknięcie (`WM_DELETE_WINDOW`) przy
domyślnie włączonym zamykaniu do zasobnika kończy proces (kod 0), okno nie zostaje schowane.

### Otwarte

- **Położenie w zdjęciach z galerii:** na emulatorze wybór szedł przez systemowe okno dokumentów
  (`image_picker` bez photo pickera), a plik w katalogu `flutchat-capture-…` miał nietknięte GPS
  z EXIF. Zdanie w `docs/prywatnosc.md` i `docs/privacy.md`, że Android usuwa położenie ze zdjęć
  z galerii, w tej ścieżce nie jest prawdą; do poprawienia w dokumentach albo do decyzji
  o usuwaniu metadanych.
- **Film z aparatu:** aplikacja aparatu emulatora (AOSP Camera2) pada przy zapisie filmu
  z intencji (`NullPointerException` w `VideoModule.saveVideo`); flutchat wraca bez okna i bez
  pliku. Nagranie filmu trzeba sprawdzić na telefonie.
- `image_picker` zostawia w `cache` puste katalogi po przeniesionych plikach i pusty `.mp4` po
  nieudanym filmie; nie są nasze (`flutchat-capture-…`), więc ich nie sprzątamy. Mało miejsca,
  system czyści `cache` sam.
- Odzyskane zdjęcie dla konta, które przed otwarciem zostało wylogowane, czeka do sprzątania
  po 7 dniach (prywatny katalog).
- Okno odcisku palca na Androidzie ma tytuł „Authentication required” (opisane wyżej);
  ekran startowy w ciemnym motywie ma teraz szare tło AppCompat zamiast czarnego.
- `%` w ścieżce autostartu na Linuksie (opisane wyżej): GLib usuwa `%x` przed podziałem `Exec`,
  więc wpis by nie zadziałał; `$` i cudzysłowy są bezpieczne (GLib nie rozwija zmiennych).
  Wpis po usuniętej aplikacji zostaje i przy logowaniu po prostu się nie uruchamia.
- Nie sprawdzone na żywo: pliki z pokoju E2EE otwierane w innej aplikacji, dwa konta naraz
  z plikami do otwarcia (wylogowanie jednego usuwa pliki do otwarcia z całego procesu),
  iOS, Windows, macOS.
