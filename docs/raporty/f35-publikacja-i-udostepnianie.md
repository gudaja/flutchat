# f35-publikacja-i-udostepnianie: dokumenty do publikacji, licencje natywne, udostępnianie na Androidzie

Zakres: PUB-05, PUB-08, PUB-09 (dokumenty), PUB-14 (licencje bibliotek natywnych), SYS-05
(udostępnianie z innych aplikacji, część Android). Gałąź `pc2/f35-publikacja-i-udostepnianie`.

## Commity

| Commit | Co |
|---|---|
| `59bb3533` Android: cel „Udostępnij” z aktywnością pośrednią i kanałem kopiującym pliki | SYS-05 |
| `cfd26f4e` Udostępnianie: bezpieczne nazwy i typy plików z obcej aplikacji | SYS-05 |
| `871223c9` Udostępnianie: skrzynka czeka na odblokowanie i sprząta kopie plików | SYS-05 |
| `212799ae` Udostępnianie: okno wyboru pokoju z podglądem i wysyłką kolejką konta | SYS-05 |
| `73f34829` Udostępnianie: kopia wysyłki wznowionej po restarcie znika po jej końcu | SYS-05 (błąd znaleziony na emulatorze) |
| `1e4d7945` Zrzuty aplikacji do README z testu golden na zmyślonych danych | PUB-05 |
| `8b1da5d5` Udostępnianie: „Brak plików” zamiast samego słowa w liczbie mnogiej zero | SYS-05 (błąd znaleziony na czystym klonie) |
| `b02e2846` README po angielsku i polsku | PUB-05 |
| `fd8b82af` CONTRIBUTING, SECURITY, kodeks postępowania i szablony zgłoszeń | PUB-08 |
| `bb51623b` Polityka prywatności po polsku i angielsku | PUB-09 |
| `48039213` Licencje bibliotek natywnych: libmpv i FFmpeg z media_kit, BoringSSL, porównanie licencji | PUB-14 |

## 1. Dokumenty (PUB-05, PUB-08, PUB-09)

Nowe pliki: `README.md` (zastąpił szablon Fluttera), `README.pl.md`, `CONTRIBUTING.md`,
`SECURITY.md`, `CODE_OF_CONDUCT.md`, `.github/ISSUE_TEMPLATE/{bug_report,feature_request,config}.yml`,
`.github/pull_request_template.md`, `docs/privacy.md`, `docs/prywatnosc.md`,
`docs/zrzuty-aplikacji/*.png`. Przepływów Actions nie ruszałem. Pliku `LICENSE` nie ma; README
mówi, że licencja jest jeszcze niewybrana.

- **README:** nieoficjalny klient bez związku z Rocket.Chat Technologies Corp.; co działa (z
  BACKLOG i raportów); tabela platform zgodna ze stanem (Linux i Chrome na żywo, Android tylko
  emulator, Windows/macOS/iOS tylko kompilacja w CI, „nigdy nieuruchomione”); znane ograniczenia
  (brak push, baza bez szyfrowania z odszyfrowaną treścią E2EE, E2EE bez audytu, SAML tylko na
  atrapie i za licencją EE, CAS niemożliwy, PIN bez biometrii, brak natywnych rozmów, brak
  rozszerzenia iOS, wideo na emulatorze bez obrazu); budowanie każdej platformy; Flutter 3.50.3;
  testy i bramka; serwer w Dockerze; układ pakietów; lista miejsc z identyfikatorem aplikacji dla
  forków (z `git grep`). Potwierdzeń odczytu w README nie obiecuję (są poza zakresem backlogu).
- **Pakiety Linuksa** sprawdzone z kodem i dokumentami: `docs/research/04-stos-flutter.md` §3.5,
  raport f7, tekst `voiceUnavailableLinux`, `.github/workflows/bramka.yml`, `ldd` zbudowanej paczki
  (`libmpv.so.2`, `libwebkit2gtk-4.1.so.0`, `libsoup-3.0.so.0`, `libsecret-1.so.0`, `libgtk-3.so.0`,
  `libXi`). Lista do budowania i osobno do uruchamiania (`libmpv2`, `pulseaudio-utils`, `ffmpeg`,
  `xdg-desktop-portal`, Secret Service).
- **Zrzuty:** trzy PNG, razem 186 990 B, z testu `test/zrzuty/zrzuty_aplikacji_golden_test.dart`
  (tag `golden`, więc bramka `--golden` pilnuje ich zgodności z wyglądem). Osoby zmyślone (Zofia
  Przykładowa, Marek Testowy, Anna Nowak), adresy `example.com`. Dwa znaki, których nie ma w
  czcionkach testów (emoji z „:)” i „✕” w etykiecie wybranego pokoju), usunąłem ze scen, bo w
  zrzucie byłyby prostokątami. Zrzutów oryginalnego klienta nie ma.
- **SECURITY:** tylko prywatne zgłoszenia GitHuba, bez adresów e-mail, z zakresem (serwer i
  biblioteki zgłaszać u nich).
- **Kodeks:** pełny tekst Contributor Covenant 2.1 (z lokalnej kopii wzorca); jako kontakt prywatne
  zgłoszenie GitHuba albo kontakt z opiekunem przez GitHub, bez e-maila; komentarz dla właściciela.
- **Prywatność:** audyt połączeń i danych w kodzie (podagent, wyrywkowo sprawdzone przeze mnie:
  `allowBackup`, podglądy linków, `isTrusted` w `rc_rest/media.dart`, rozwijanie jednego słowa do
  `*.rocket.chat`, uprawnienia ze scalonego manifestu, magazyn Windows w
  `flutter_secure_storage_windows` 4.2.2, nazwy ustawień z ARB). Najważniejsze ustalenie:
  **obrazki podglądów linków, obrazki załączników z obcych adresów, ikony autorów, bloki UIKit i
  podglądy komend ładują się automatycznie z obcych stron** (bez danych logowania, ale z adresem
  IP). Brak analityki, reklam, zgłaszania awarii i push (grep `pubspec.lock`). Miejsca do
  uzupełnienia oznaczone `[DO UZUPEŁNIENIA PRZEZ WŁAŚCICIELA]` / `[OWNER TO FILL IN]`.

### Sprawdzenie na czystym klonie

`git clone --branch pc2/f35-publikacja-i-udostepnianie` do katalogu tymczasowego (ten sam
komputer, wspólna pamięć podręczna pub i Gradle):

| Polecenie z README | Wynik |
|---|---|
| `flutter pub get` | OK |
| `tool/check.sh` | **pierwszy raz BŁĄD**: `test/l10n/arb_keys_test.dart` — w `shareFiles` gałąź `=0{Pliki}`/`=0{Files}` test brał za parametr. Poprawione (`Brak plików`/`No files`), po poprawce na nowym klonie wszystkie kroki OK |
| `flutter build linux --release` | OK (52 s); start paczki na własnym Xvfb z własną szyną: działa 12 s bez błędu |
| `flutter build web --release` | OK |
| `flutter build web --release --wasm --output build/web-wasm` | OK |
| `flutter build apk --release` | OK z `JAVA_HOME` na JDK 21 (domyślne `java` to JRE 25 bez `javac`; README to opisuje) |

Nie sprawdzone: `apt install` (bez `sudo`; wszystkie pakiety poza `pulseaudio-utils` są
zainstalowane, wersje w notatkach), `fvm install`, `docker/rocketchat` (`rc.sh up` uruchomiłby
drugi zestaw kontenerów na porcie 3000), budowanie Windows/macOS/iOS.

## 2. Licencje bibliotek natywnych (PUB-14)

Pełny opis ze źródłami: [docs/licencje-natywne.md](../licencje-natywne.md). W skrócie:

- **Android** (libmpv-android-video-build v1.1.7), **iOS i macOS** (libmpv-darwin-build v0.6.0):
  przepisy budowania jawne, mpv `-Dgpl=false`, FFmpeg `--disable-gpl --disable-nonfree
  --enable-version3` → **LGPL** (FFmpeg LGPL-3.0+, mpv LGPL-2.1+). Android statycznie w jednym
  `libmpv.so` na ABI, Apple 18 osobnych dynamicznych frameworków.
- **Windows** (libmpv-win32-video-build `2023-09-24`): **LGPL według napisów w DLL**; przepisu
  wydania nie znalazłem, a gałąź główna repozytorium z tamtego czasu włączała GPL. Do potwierdzenia
  przed wydaniem na Windows. `ANGLE.7z` bez licencji, niesprawdzony.
- **Linux:** nic nie jest dołączane (systemowe libmpv i inne, ładowane dynamicznie).
- **BoringSSL** w `boring` 0.6.0 (zależność `webcrypto` 0.6.4): rewizja z 2026-12-05, po zmianie
  licencji BoringSSL na **Apache-2.0** (2025-02-03); plik LICENSE identyczny z upstream. Obawa z
  f32 o klauzulę reklamową OpenSSL już nie dotyczy. Apache-2.0 jest zgodna z GPL-3.0, nie z
  GPL-2.0-only.
- Żadna paczka media_kit nie ma plików licencji; obowiązki LGPL (informacja, teksty licencji,
  źródła, możliwość podmiany, informacje instalacyjne na telefonach, brak dodatkowych ograniczeń)
  zostają niezależnie od licencji projektu. iOS (LGPL w podpisanej paczce) to pytanie prawne.
- Porównanie MIT, Apache-2.0, MPL-2.0, GPL-3.0 dla tego projektu: tabela w dokumencie, bez
  rekomendacji.

## 3. Udostępnianie z innych aplikacji na Androidzie (SYS-05)

### Jak działa

- **Android:** `ShareActivity` (przezroczysta, `noHistory`, `taskAffinity=""`, bez listy
  ostatnich) przyjmuje `SEND`/`SEND_MULTIPLE` dla `*/*` i przekazuje je do `MainActivity`
  (`singleTop`) własną akcją z `ClipData` i prawem odczytu. Dzięki temu Flutter nie startuje drugi
  raz w zadaniu aplikacji wysyłającej. `ShareInChannel` (kanał `flutchat/share_in`, bez nowych
  bibliotek) kopiuje pliki `content://` w tle do `noBackupFilesDir/share_in/<partia>/<n>/data`;
  odrzuca `file://` i dostawców własnego pakietu; limity: 100 plików, 100 000 znaków tekstu,
  2 GiB na plik, 200 MB wolnego miejsca w zapasie. Ponowne dostarczenie intencji z historii albo
  po odtworzeniu stanu jest ignorowane.
- **Dart (`lib/src/share_in`):** nazwy i typy z obcej aplikacji niezaufane: ostatni człon ścieżki
  (bez `../`), znaki sterujące i kierunkowe Unicode zamienione, kropki i spacje z brzegów,
  `file` dla pustej, rozszerzenie z typu MIME, gdy go brak, najwyżej 150 bajtów UTF-8 z
  zachowaniem rozszerzenia; plik `data` dostaje bezpieczną nazwę, żeby kolejka wysyłek po
  restarcie miała właściwą nazwę. `ShareInbox` czeka na `AppLockController.whenUnlocked`.
  `ShareSheet`: wybór konta (gdy jest kilka), istniejące pole osoby/pokoju z okna przekazywania
  (kilku odbiorców), wiadomość, lista plików z powodami pominięcia, „Dalej” → istniejący podgląd
  wysyłki z opisem i odrzuceniem za dużych plików → istniejąca kolejka wysyłek konta. Tekst idzie
  kolejką wiadomości (działa bez sieci).
- **Sprzątanie kopii:** po zakończeniu wysyłek, po anulowaniu, po samym tekście; przegląd przy
  starcie usuwa partie starsze niż 24 h, do których nie odwołuje się żadna oczekująca wysyłka;
  póki jakaś się odwołuje (wysyłka wznowiona po restarcie), przegląd powtarza się co 2 min.

### Testy

`test/share_in/` (nazwy, partie, skrzynka z blokadą i sprzątaniem, okno w całej aplikacji: link,
anulowanie, pliki, anulowanie w podglądzie, dwa konta, dostępność, brak konta → logowanie, PIN),
`test/android/manifest_test.dart` (filtry na aktywności pośredniej, brak `SEND` na
`MainActivity`, sprawdzenia w Kotlinie), zrzut `telefon-udostepnianie.png`. Każda zmiana
zachowania ma test, który bez niej nie przechodzi.

### Próba na emulatorze

Własny AVD (`test/helpers/android_live_session.sh`, Android 14 x86_64), wersja release, serwer
3000 przez `adb reverse`, jednorazowe konta i pokój z `rc_fixture.py` (limit pliku serwera
100 MB). Na koniec konta i pokój usunięte, emulator zatrzymany, AVD usunięty.

| Przypadek | Wynik |
|---|---|
| Aplikacja na liście „Udostępnij” (`query-activities`) dla `text/plain`, `image/png`, `application/pdf`, `video/mp4`, wielu `image/*` | OK |
| Zimny start, link z systemowego okna udostępniania | OK: okno z tekstem, wybór pokoju, wiadomość na serwerze, pokój otwarty |
| Jeden obraz z aplikacji Pliki, aplikacja w tle (ten sam proces) | OK: podgląd z opisem, plik na serwerze, kopia usunięta |
| Trzy pliki, w tym 110 MB | OK: podgląd „większy niż 100 MB”, dwa wysłane, katalog usunięty |
| Zabicie procesu w trakcie wysyłki 90 MB i ponowny start | OK: wysyłka wznowiona z kopii, jedna wiadomość; kopia usunięta przez powtórny przegląd (błąd: zostawała na 24 h, poprawka `73f34829`) |
| Dwa konta | OK: wybór nieaktywnego konta, wysłane z niego, aplikacja przełączyła konto i otworzyła pokój |
| Bez konta (wyczyszczone dane) | OK: komunikat „zaloguj się”, po zalogowaniu okno z tekstem |
| Blokada PIN, zimny start | OK: najpierw ekran blokady, po PIN okno udostępniania |
| Plik bez prawa odczytu (`am start` z powłoki: system odmawia przyznania prawa) | OK: „plik bez nazwy: nie udało się go odczytać” |

### iOS (tylko opis, nie zrobione)

Potrzebne: cel **Share Extension** w `ios/Runner.xcodeproj` z własnym `Info.plist`
(`NSExtensionActivationRule` dla tekstu, URL i plików, limity liczby), **App Group** wspólna dla
aplikacji i rozszerzenia (uprawnienie w profilu, czyli konto Apple Developer) i kopiowanie
plików do kontenera grupy w rozszerzeniu (rozszerzenie ma mały limit pamięci, bez Fluttera);
otwarcie aplikacji odnośnikiem (`rocketchat://shareextension` albo własnym schematem, SYS-04 ma już
parser odnośników) i kanał w `AppDelegate` oddający tę samą strukturę partii co `ShareInChannel`
(`take` → `root`, `batches`), wtedy `lib/src/share_in` działa bez zmian. Klucz iOS w
`main.dart` (dziś skrzynka tylko na Androidzie). Bez Maca i urządzenia nie da się tego zbudować
ani sprawdzić.

## 4. Bramki

- `tool/check.sh` na czystym klonie: OK (po poprawce ARB).
- `tool/check.sh --live` z `RC_URL=http://127.0.0.1:3000` i hasłem testowym z `.env`: wszystkie
  kroki OK (po ostatniej zmianie kodu). Bez `RC_E2E_URL`: serwer 3000 ma `E2E_Enable=false`, więc
  testy `live-e2e` same się pominęły.
- `tool/check.sh --golden`: wszystkie kroki OK (po ostatniej zmianie kodu i zrzutach).

## 5. Decyzje (podjęte sam)

1. Aktywność pośrednia zamiast filtrów na `MainActivity`: bez niej Android uruchamiał drugą kopię
   Fluttera w zadaniu aplikacji wysyłającej.
2. Limity 100 plików, 2 GiB na plik, 200 MB zapasu wolnego miejsca, 100 000 znaków tekstu.
3. Gdy tekst jest pusty, używany jest temat (`EXTRA_SUBJECT`).
4. Jedno okno z wieloma odbiorcami (jak przekazywanie); tekst idzie osobną wiadomością przed
   plikami; przy częściowej porażce zostają w oknie tylko odbiorcy, do których się nie udało.
5. Kopie trzymane najwyżej 24 h; partia utracona, gdy proces zginie przed wysłaniem (kopie zbierze
   przegląd), bo nie zmieniałem schematu bazy.
6. Kontakt w kodeksie postępowania przez prywatne zgłoszenia GitHuba (wymóg „bez e-maili”).
7. CONTRIBUTING: wkład po angielsku mile widziany, choć dotąd komentarze i commity są po polsku.
8. W README brak potwierdzeń odczytu i rzeczy niesprawdzonych; Docker opisany, ale nieuruchamiany.

## 6. Do decyzji właściciela

- Licencja projektu (PUB-04) — fakty i porównanie w `docs/licencje-natywne.md`.
- Uzupełnienia w `docs/privacy.md` i `docs/prywatnosc.md` (kto odpowiada, kontakt, data, dzieci,
  deklaracje w sklepach, zmiany) i ewentualne czasy odpowiedzi w `SECURITY.md`.
- Prywatny kanał kontaktu dla kodeksu postępowania, jeśli ma być inny niż zgłoszenia GitHuba.
- Włączenie prywatnych zgłoszeń luk w ustawieniach repozytorium (bez tego `SECURITY.md` nie
  działa).
- Czy obrazki z obcych stron (podglądy linków) mają się ładować domyślnie — dziś tak, polityka to
  opisuje.
- Windows: potwierdzenie licencji `libmpv-2.dll` albo własne budowanie libmpv; `ANGLE.7z`.
- iOS: ocena prawna LGPL w App Store i konto Apple dla rozszerzenia udostępniania.

## 7. Co można odhaczyć w BACKLOG

- **PUB-05** — tak (README en/pl, zrzuty własnej aplikacji, budowanie, identyfikator dla forków).
- **PUB-08** — tak.
- **PUB-09** — tak jako szkic; przed sklepem właściciel uzupełnia oznaczone miejsca.
- **PUB-14** — tak, z zastrzeżeniem Windows (wyżej).
- **SYS-05** — część Android tak; iOS share extension i odnośnik `shareextension` nie. Proponuję
  rozdzielić: Android odhaczyć, iOS zostawić jako osobną pozycję.

## 8. Czego nie sprawdzono

- Udostępnianie na fizycznym telefonie i z innych nadawców niż systemowe okno (link przez
  resolver) i aplikacja Pliki (np. Zdjęcia Google, Chrome, komunikatory); Android starszy niż 14.
- Plik, któremu prawo odczytu odebrano po restarcie, w prawdziwej aplikacji (z powłoki system nie
  pozwala nadać prawa; ścieżka „nieczytelny” sprawdzona tylko tak).
- iOS (nie zrobione), Windows, macOS.
- Polecenia `apt`, `fvm` i Docker z README; `pulseaudio-utils` nie jest tu zainstalowany.
- Uwagi poboczne z emulatora (poza zakresem): pola „Powtórz PIN” nie ma w drzewie
  `uiautomator`; ostrzeżenie `Bundle` w logcat przy pojedynczym `Uri` w `SEND` (nieszkodliwe).

## 9. Pomyłka i jej naprawa

`android_live_session.sh delete` usuwa cały `SESSION_DIR`, a trzymałem w nim `stan.json` z
`rc_fixture.py`. Odtworzyłem stan z nazw kont przez API administratora (`users.info`,
`rooms.adminRooms`) w katalogu tymczasowym i uruchomiłem `rc_fixture.py cleanup` („usunięte”);
katalog usunięty. Na przyszłość: stan prób trzymać poza `SESSION_DIR` emulatora.
