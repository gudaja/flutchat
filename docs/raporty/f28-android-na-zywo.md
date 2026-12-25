# f28-android-na-zywo: pierwsza próba aplikacji na Androidzie (emulator)

Wersja release (R8, x86_64) na własnym AVD `system-images;android-34;google_apis;x86_64`
(Pixel 6, 1080×2400, 3 GB RAM, bez okna, `swiftshader_indirect`). Serwery 3000 i 3100
przez `adb reverse`, do testu sieci 3000 przez `10.0.2.2`. Konta i pokój z
`test/helpers/rc_fixture.py` (jednorazowe, usunięte na koniec), emulator zatrzymany,
AVD usunięty.

## 1. Narzędzie

`test/helpers/android_live_session.sh` (opis w nagłówku): `create`, `start`, `install`,
`reverse`, `launch [URI]`, `force-stop`, `kill`, `pid`, `log`, `clear-data`, `shot`, `tree`
(węzły `tekst|opis|flagi|prostokąt` z `uiautomator dump`), `find`, `wait`, `gone`, `tap`,
`tap-text NAPIS [N]`, `long`, `long-text`, `swipe`, `text`, `key`, `back`, `back-gesture`,
`rotate 0|1|2|3|auto`, `size`, `sh`, `adb`, `stop`, `delete`. Wszystko w `SESSION_DIR`
(własne `ANDROID_AVD_HOME`, `ANDROID_USER_HOME`), własny port emulatora i serwera adb.

Uwagi z użycia:
- `start` robi `adb root` od razu: później `adb root` restartuje adbd i kasuje `adb reverse`.
- Polecenie czyszczenia danych nazywa się `clear-data` (pierwotnie `clear`; raz wyczyściłem
  nim przez pomyłkę dane aplikacji zamiast logu).
- `adb reverse` idzie pętlą zwrotną urządzenia, więc `svc wifi/data disable` go nie zrywa.
  Do prób sieci trzeba adresu `http://10.0.2.2:PORT`.

## 2. Wyniki na emulatorze

| Funkcja | Wynik | Uwagi |
|---|---|---|
| Start release (R8) | OK | zimny start `am start -W` 300–800 ms (p. 5) |
| Adres `http://` | OK | Dart nie podlega polityce cleartext Androida; ostrzeżenie o http w UI. Bez `usesCleartextTraffic` (oryginał RN go ma, bo wymaga go OkHttp) |
| Logowanie, prośba o powiadomienia (Android 13+) | OK | prośba po zalogowaniu; Allow/Don't allow |
| Dwa konta | OK | drugie (3100) przez „Add account”; przełącznik kont |
| Lista, rozmowa, wysyłka, odbiór | OK | odbiór na żywo z REST drugiego konta |
| Edycja, reakcja, wątek, cytat | OK | Enter na klawiaturze ekranowej = nowa linia, wysyłka przyciskiem |
| Szukanie lokalne (FTS5) | OK | „Results from this device” |
| Preferencje, motyw | OK | Dark; System + `cmd uimode night yes` → ciemny |
| Wylogowanie | OK | powrót do logowania, magazyn sesji pusty; baza konta pusta, ale plik zostaje (p. 6) |
| Sesja po zabiciu procesu (`kill -9`) i po aktualizacji APK | OK | |
| Wstecz: szuflada, panel, pokój, okno, wyjście | OK po poprawce | strony konta i szukania zamykały aplikację (`c280f71`) |
| Gest wstecz | OK | predykcyjnego „wstecz” (animacja podglądu) nie sprawdzałem |
| Klawiatura ekranowa | OK po poprawce | w niskim oknie zasłaniała pole (`48c7da0`) |
| Obrót, zmiana rozmiaru okna, szkic | OK | szkic przetrwał obrót, `wm size`, reinstalację. Prawdziwego podziału ekranu (multi-window) nie sprawdzałem |
| Pasek stanu, wycięcie | OK po poprawkach | przełącznik kont pod paskiem stanu (`c09c846`), ciemne ikony na ciemnym nagłówku (`64b7912`); w poziomie czarny pas przy wycięciu (tryb domyślny). Edge-to-edge: p. 4 |
| Duży tekst (font_scale 2.0) | OK | tekst rośnie, ikony nie |
| Język systemu | OK | język aplikacji z ustawień systemu po `1a72045` (localeConfig), zmiana na żywo |
| Wybór pliku | OK | DocumentsUI (SAF), bez uprawnień do pamięci |
| Nagranie głosu: odmowa / zgoda | OK | odmowa → „Microphone access is needed”, ponowna prośba → zgoda → nagrywanie, m4a wysłane i odtworzone |
| Obraz, dźwięk | OK | |
| Wideo | częściowo | dźwięk i postęp działają, klatek brak: `EGL_BAD_ATTRIBUTE` w media_kit na swiftshader (emulator, „Enforcing S/W rendering”). Do sprawdzenia na telefonie |
| Zapis pliku | OK | SAF, „Saved” |
| Otwarcie zapisanego pliku | nie działa → przycisk ukryty (`e0a6a49`) | file_picker zwraca ścieżkę bez schematu, a nie URI z uprawnieniem; do otwarcia potrzeba URI dokumentu albo `open_filex` (nowa zależność) |
| Powiadomienie lokalne | OK | jedno powiadomienie na wzmiankę, akcja „Reply”, kliknięcie otwiera pokój (także z listy) i czyści powiadomienie |
| Link `rocketchat://room` | OK | zimny start i z tła (ten sam proces) otwierają pokój |
| E2EE (webcrypto) | OK | pokój zaszyfrowany, hasło E2EE, wiadomość `t=e2e` na serwerze, odszyfrowana po restarcie |
| Lokalne archiwum i szukanie (SQLite + FTS5) | OK | |
| Tło: powrót po minucie | OK | powiadomienie po >1 min w tle przychodzi od razu |
| Tło: `deviceidle force-idle` | OK (3 z 4) | wiadomość z czasu uśpienia: powiadomienie 8–13 s po wybudzeniu. W pierwszej próbie powiadomienia nie było wcale, choć wiadomość dotarła; tuż przed nią wołałem `service call notification 1`, więc mogłem sam zakłócić próbę. Kolejne próby bez tego przeszły |
| Zerwana sieć, aplikacja na wierzchu | OK | pasek „No connection…”, po włączeniu sieci wiadomość z przerwy od razu |
| Zerwana sieć, aplikacja w tle | częściowo | połączenie wraca samo, pokój oznaczony wzmianką, ale wiadomość z czasu bez sieci nie daje powiadomienia (powiadomienia idą tylko ze zdarzeń na żywo; uzupełnia to dopiero push, NOT-04) |
| Odświeżenie statusu po powrocie | nie sprawdzałem | |
| Podwójne powiadomienia | brak | w każdej próbie najwyżej jedno powiadomienie na wiadomość |
| Kopia systemu | OK po poprawce | przed `932b194` kopia zawierała bazę, magazyn sesji i klucze (p. 3) |

## 3. Poprawione błędy

Każdy w osobnym commicie, z testem, który bez poprawki nie przechodzi.

| Commit | Błąd | Test |
|---|---|---|
| `c280f71` | „Wstecz” na stronie preferencji, szukania wiadomości itp. zamykał aplikację zamiast wrócić do listy | `test/app/app_test.dart` (wąski i szeroki układ) |
| `932b194` | Kopia systemu (bmgr LocalTransport, także przeniesienie na nowe urządzenie) zawierała `app_flutter/konto_*.sqlite`, `FlutterSecureStorage.xml`, klucze. Teraz `allowBackup="false"` i `dataExtractionRules` wykluczające wszystkie domeny; sprawdzone: „Backup is not allowed”, przeniesienie odrzucone | `test/android/manifest_test.dart` |
| `1a72045` | Brak `localeConfig`: język aplikacji niedostępny w ustawieniach Androida 13+ | `test/android/manifest_test.dart` (lista = pliki `lib/l10n/app_*.arb`) |
| `c09c846` | Nagłówek i pasek kont pod paskiem stanu (bez `SafeArea`) | `test/app/multi_account_test.dart` |
| `48c7da0` | W niskim oknie (poziomo) klawiatura zasłaniała pole wiadomości; teraz górne paski chowają się, gdy zabrakłoby miejsca (bez utraty stanu), a przy szukaniu pasek zostaje | `test/app/app_test.dart` |
| `64b7912` | Ciemne ikony paska stanu na ciemnym nagłówku listy | `test/app/app_test.dart` (`SystemChrome.latestStyle`) |
| `e0a6a49` | Po zapisie pliku przycisk „Otwórz plik” zawsze kończył się błędem (ścieżka bez schematu z file_picker) | `test/room/content/attachments_test.dart` |
| `6f969ed` | `tool/build.sh apk-release` (arm64) pakował `libmpv` także do `lib/armeabi-v7a` i `lib/x86_64` bez `libflutter.so`: +28 MB, a urządzenie, które wybrałoby taki katalog, nie uruchomi aplikacji. Filtr ABI z `target-platform`: 74 MB → 47 MB | `test/android/manifest_test.dart` (konfiguracja); APK sprawdzony: tylko `lib/arm64-v8a`; x86_64 na emulatorze uruchamia się |

## 4. Decyzje

- **http bez `usesCleartextTraffic`:** ruch idzie przez `dart:io`, a nie przez stos Androida,
  więc polityka cleartext go nie blokuje. Flaga nic by nie zmieniła poza WebView logowania
  zewnętrznego.
- **Uprawnienia** (manifest po scaleniu): `INTERNET`; `POST_NOTIFICATIONS` (powiadomienia,
  Android 13+); `RECORD_AUDIO` (nagrania głosowe, prośba przy pierwszym nagraniu);
  `ACCESS_NETWORK_STATE` (connectivity_plus: ponowne połączenie po zmianie sieci); `VIBRATE`
  (powiadomienia); `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (androidx); uprawnienia
  launcherów Samsung, HTC, Sony, Huawei, Honor, Vivo, Apex, Solid z `app_badge_plus`
  (licznik na ikonie, używany na Androidzie): zostają. Bez uprawnień do pamięci: pliki
  przez SAF.
- **Eksportowane komponenty:** `MainActivity` (launcher, `rocketchat://room|invite|conference`,
  `https://go.rocket.chat`), `CallbackActivity` z flutter_web_auth_2 (`rocketchat://auth`),
  `ProfileInstallReceiver` (chroniony `DUMP`). Odbiorniki powiadomień, WebView i
  `InitializationProvider` nieeksportowane.
- **Kopia systemu wyłączona w całości** zamiast wybiórczej: sesja, klucze E2EE i baza to
  prawie całe dane aplikacji, a ustawienia są per konto.
- **Edge-to-edge wycofane:** próba (`SystemChrome` edge-to-edge, przezroczyste paski,
  `shortEdges`) poprawnie wypełniała wycięcie, ale pas paska nawigacji zostawał czarny mimo
  przezroczystego koloru; przyczyny nie znalazłem. targetSdk 36 wymusza edge-to-edge na
  Androidzie 15+, a obrazu API 35+ nie ma, więc tam do sprawdzenia (aplikacja ma już
  `SafeArea` na górnych paskach po `c09c846`).
- **„Otwórz plik” ukryty**, gdy file_picker nie zwraca URI (na Androidzie zawsze), zamiast
  dodawać `open_filex`.
- **Ikona i nazwa:** etykieta „flutchat”, ikona domyślna Fluttera (PUB-07). Ikona
  powiadomień to `@mipmap/ic_launcher` (kolorowa); w szufladzie wygląda dobrze, na pasku
  stanu Android robi z niej sylwetkę, więc warto dodać osobną białą ikonę razem z PUB-07.

## 5. Rozmiar, start, pamięć

**APK** (`tool/build.sh apk-release`, arm64, po `6f969ed`): 47 MB, prawie wszystko to
biblioteki natywne (przechowywane bez kompresji):

| Część | MB |
|---|---|
| `libapp.so` (Dart AOT) | 17,7 |
| `libmpv.so` (media_kit: wideo i dźwięk) | 12,4 |
| `libflutter.so` | 11,3 |
| `libsqlite3.so` | 1,7 |
| `libcnativeapi.so` | 1,5 |
| `libbssl_dart.so` (webcrypto) | 0,7 |
| pozostałe `.so` | 0,5 |
| dex, zasoby, `flutter_assets` | 2,3 |

Wnioski: `libmpv` to jedna czwarta APK; to koszt wideo przez media_kit. Wersja z trzema
ABI (domyślny `flutter build apk`) ma ok. 75 MB, więc do sklepu AAB albo `--split-per-abi`.

**Zimny start** (`am start -W`, release x86_64, emulator na obciążonym komputerze): 300–800 ms
do pierwszej klatki aktywności (5 prób: 812, 625, 434, 325, 414 ms), pierwsze uruchomienie po
instalacji ok. 1,5 s. Czasu do gotowej listy pokoi nie mierzyłem dokładnie (lista widoczna
w ciągu kilku sekund, zrzuty co kilka sekund).

**Pamięć** (`dumpsys meminfo`): po starcie z listą 127 MB PSS (natywna sterta 33 MB, kod
41 MB, „Private Other” 44 MB), po otwarciu kilku pokoi z katalogu, przewijaniu historii z
obrazami i wideo 139 MB PSS (natywna 36 MB). Grafika 0 MB, bo swiftshader liczy się
gdzie indziej; na telefonie dojdzie pamięć GPU.

## 6. Inne spostrzeżenia (bez poprawek)

- Wylogowanie czyści bazę konta, ale plik `konto_*.sqlite` zostaje (usuwanie pliku jest
  tylko w przeglądarce, `Account.deleteDatabase`); tak samo na Linuksie.
- Pamięć mediów leży w `code_cache/flutchat/media` (`Directory.systemTemp` na Androidzie),
  który system czyści przy aktualizacji aplikacji (obszar `lib/src/media`, innego agenta).
- Na telefonie widać skróty klawiszowe: „Search rooms (Ctrl+K)”, „Keyboard shortcuts”.
- Serce w szybkich reakcjach jest czarne (prawdopodobnie brak VS16 w znaku).
- Pole szukania wiadomości nie dostaje fokusu po otwarciu.
- Kafle serwerów dla `127.0.0.1` pokazują „0” i „1”.

## 7. Co można odhaczyć

W BACKLOG nie ma osobnych punktów dla tej próby. Wyniki potwierdzają na Androidzie m.in.
wybór plików przez system (część MED-10 bez aparatu i galerii), powiadomienia lokalne i
linki `rocketchat://`. Nadal otwarte: NOT-04 (push), PUB-07 (ikona), PUB-10 (podpis),
SYS-05 (udostępnianie), aparat/galeria (`image_picker`).

## 8. Czego nie da się sprawdzić bez telefonu

- Wideo z GPU (na emulatorze bez klatek).
- Push (brak w aplikacji, NOT-04) i zachowanie przy prawdziwym uśpieniu i oszczędzaniu
  baterii producentów (Samsung, Xiaomi), które zabijają procesy w tle.
- Edge-to-edge na Androidzie 15+ (brak obrazu API 35+ na tym komputerze).
- Predykcyjne „wstecz” (animacja podglądu), prawdziwy podział ekranu.
- Otwieranie plików w innych aplikacjach (wymaga URI z uprawnieniem albo `open_filex`).
- Licznik na ikonie (launchery producentów).
- Aparat i galeria (`image_picker`, nowa zależność).

## 9. Wyniki testów

- `tool/check.sh --golden`: OK (pub get, format, analyze, testy 7 pakietów).
- `tool/check.sh --live` (serwer 3000, serwer E2EE 3100, Node 22): OK.
- Obie bramki przeszły przed `6f969ed`; ten commit zmienia tylko `build.gradle.kts` i
  `test/android/manifest_test.dart` (3/3 OK, `flutter analyze` bez uwag), po nim ponownie
  `tool/build.sh apk` i `apk-release`: OK.
- `tool/build.sh apk`: OK; `tool/build.sh apk-release`: OK (47 MB po `6f969ed`).
- Nowe i zmienione testy: `test/app/app_test.dart`, `test/app/multi_account_test.dart`,
  `test/android/manifest_test.dart`, `test/room/content/attachments_test.dart`; każdy
  sprawdzony jako nieprzechodzący bez swojej poprawki.
