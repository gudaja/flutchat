# Raport f1-rdzen: rdzeń aplikacji

Zakres: `lib/**`, `test/**` (bez `test/fixtures`), `l10n.yaml`, `web/sqlite3.wasm`, `web/drift_worker.js`,
w `pubspec.yaml` tylko `flutter: generate: true`. `android/app/build.gradle.kts` nie wymagał zmian (APK buduje się,
`flutter_secure_storage` 11 potrzebuje API 23, a domyślne `AndroidOptions` mają `resetOnError: true`).

## Co zrobione

| Element | Pliki | Uwagi |
|---|---|---|
| Magazyn sesji | `lib/src/storage/secure_session_store.dart`, `secret_store_check_*.dart` | `SessionStore` + `PersistenceAware.isPersistent` |
| Ustawienia lokalne | `lib/src/storage/settings_store.dart`, `lib/src/settings/` | motyw (5 trybów), język, ostatni serwer i konto |
| Baza konta | `lib/src/storage/account_database.dart`, `database_directory_*.dart` | `openAccountDatabase(accountKey)` |
| Cubity | `lib/src/session/`, `server/`, `login/`, `rooms/` | zależności tylko przez interfejsy `rc_core` |
| Nawigacja | `lib/src/app/routes.dart`, `router.dart`, `layout.dart` | `/serwer`, `/logowanie`, `/pokoje`, `/pokoj/:rid` |
| Ekrany | `lib/src/{app,server,login,rooms,settings}/*_page.dart` itd. | proste, kolory tylko z `Theme` |
| Lokalizacja | `l10n.yaml`, `lib/l10n/app_{pl,en}.arb`, `lib/l10n/generated/` | szablon polski |
| Składanie | `lib/main.dart`, `lib/src/app/app.dart`, `unwired.dart` | `AppDependencies` z interfejsami |

### Magazyn sesji

- Klucz wpisu `flutchat.sesja.<accountKey>`, wartość to JSON `Session`. Odczyt bierze tylko wpisy z tym prefiksem;
  uszkodzony wpis (zły JSON, brak pola, zły typ) jest pomijany i nie blokuje startu.
- Pierwszy błąd magazynu systemowego przełącza magazyn do pamięci do końca działania programu; `isPersistent` zwraca
  wtedy fałsz, `SessionState.persistent` przenosi to do interfejsu, a ekrany serwera, logowania i listy pokazują pasek
  „Systemowy magazyn haseł jest niedostępny…”.
- **Linux, ważne:** wtyczka `flutter_secure_storage_linux` 3.0.3 zgłasza błędy libsecret wyjątkiem C++, a
  `libflutter_linux_gtk.so` z Fluttera 3.50.0–3.50.3 eksportuje własne `_Unwind_RaiseException` i spółkę (`nm -D`;
  w 3.47.x i na `master` ich nie ma). Wyjątek nie trafia do `catch` wtyczki, tylko kończy program (`terminate called after
  throwing an instance of 'LibsecretError'`, SIGABRT; ślad z gdb: `SecretStorage::warmupKeyring` → `__cxa_throw` →
  `_Unwind_RaiseException` z silnika → `__cxa_call_terminate`). Dlatego na Linuksie przed pierwszym użyciem wtyczki
  `systemSecretStoreUsable()` pyta D-Bus (`dbus-send`): czy `org.freedesktop.secrets` działa lub da się go uruchomić
  (`StartServiceByName`) i czy domyślna kolekcja istnieje i jest odblokowana. W każdym innym przypadku (także brak
  `dbus-send`) sesje są tylko w pamięci. Ryzyko, które zostaje: kolekcja zablokowana pomiędzy sprawdzeniem a użyciem.
  Właściwa naprawa jest poza zakresem: nowszy Flutter albo własna implementacja magazynu w `linux/` bez wyjątków C++.

### Ustawienia

`SharedPreferences.getInstance()` w `main` przed `runApp`, potem odczyt synchroniczny w konstruktorze `SettingsCubit`,
więc pierwsza klatka ma właściwy motyw i język (test „motyw i język z ustawień już w pierwszej klatce”). Nieznane lub
uszkodzone wartości dają ustawienia domyślne. Wybrałem starsze API `SharedPreferences` zamiast `SharedPreferencesAsync`,
bo tylko ono ma atrapę w samym pakiecie (`setMockInitialValues`), a `shared_preferences_platform_interface` nie jest
zależnością aplikacji.

Motywy w `lib/src/app/theme.dart` są tymczasowe (ziarno #156FF5, wysoki kontrast przez `contrastLevel: 1`, czarny z tłem
#000000); docelowe dostarczy `rc_ui` (f1-motywy). Tryb systemowy i wysoki kontrast idą za jasnością systemu.

### Baza konta

- `accountDatabaseName(accountKey)`: `konto_` + base32 (RFC 4648, małe litery, bez dopełnienia) z UTF-8 klucza. Wynik
  jest jednoznaczny także w systemach plików bez rozróżniania wielkości liter (id użytkowników Rocket.Chat różnią się
  wielkością liter) i zawiera tylko `[a-z0-9_]`. Powyżej 120 znaków nazwa jest skracana, a jednoznaczność daje 64-bitowy
  skrót (dwa FNV-1a 32, liczone bez mnożeń przekraczających 53 bity, żeby na web dawały ten sam wynik).
- Katalog: na Linuksie `$XDG_DATA_HOME/flutchat/bazy` (albo `~/.local/share/...`), na Windows `%APPDATA%\flutchat\bazy`;
  domyślny katalog dokumentów drift_flutter to tam widoczny folder użytkownika. Na Androidzie, iOS i macOS katalog
  domyślny (należy do aplikacji). `path_provider` nie jest zależnością aplikacji, stąd zmienne środowiskowe.
- `openAccountDatabase` zwraca `DatabaseConnection` z drift. `drift` nie jest wpisany w `pubspec.yaml` aplikacji (przychodzi
  z `drift_flutter` i `rc_data`), więc import ma `// ignore: depend_on_referenced_packages` z uzasadnieniem.
  **Do decyzji przy scalaniu:** dopisać `drift: ^2.36.0` do zależności aplikacji i usunąć ten wyjątek.

### Pliki drift na web

| Plik | Wersja (pubspec.lock) | Źródło | SHA-256 |
|---|---|---|---|
| `web/sqlite3.wasm` | `sqlite3` 3.9.3 | https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.3/sqlite3.wasm | `e7451780e78c56ff864fe9317a0fbcd6aeb2e8de3beba7f5efd963202f7ec3d9` |
| `web/drift_worker.js` | `drift` 2.36.0 | https://github.com/simolus3/drift/releases/download/drift-2.36.0/drift_worker.js | `cebb509de894b51b0d3afb424a4c7576de42f0b0929a2f9fa83711fc029ff46d` |

Sumy policzone `sha256sum` po pobraniu i zgodne z polem `digest` zasobów w API GitHuba
(`/repos/<repo>/releases/tags/<tag>`). `sqlite3.wasm` z wydania drift-2.36.0 ma tę samą sumę. Przy podbiciu `sqlite3`
lub `drift` w `pubspec.lock` oba pliki trzeba wymienić razem.

### Cubity

- `SessionCubit`: `restoring` → `loggedOut` / `loggedIn` / `tokenRejected`. Przy kilku sesjach wybiera ostatnio używane
  konto z ustawień. `signIn` zapisuje sesję i otwiera konto (zwraca fałsz, gdy fabryka zawiedzie). `logOut` zatrzymuje
  synchronizację, kończy sesję na serwerze (`RcRestApi.logout`, błąd sieci nie blokuje), czyści dane konta (`wipe`)
  i usuwa token. Odrzucony token (callback `onTokenRejected` fabryki albo `RcUnauthorizedException` ze `start`)
  zatrzymuje konto i usuwa token, ale zostawia dane; aplikacja sprawdza ten sam serwer i otwiera logowanie z loginem.
- `ServerCubit`: wstępna walidacja (pusty, spacje, schemat inny niż http/https, brak hosta) bez sieci, potem
  `RcServerApi.discover`; udany serwer trafia do ustawień.
- `LoginCubit`: hasło tylko w polu prywatnym (test: stan nie zawiera hasła). 2FA: prośba o kod, błędny kod
  (`invalidCode`, pole kodu czyszczone), ponowienie, ponowne wysłanie kodu e-mailem, powrót do hasła. Każdy typ
  `RcException` mapuje `Failure.fromRc` na czytelny komunikat (`failureMessage`), w tym limit z czasem oczekiwania
  i kod serwera.
- `RoomListCubit`: lista z `RoomRepository.watchRooms`, `UI_Use_Real_Name` z `watchSettings`, filtr po tytule i nazwie
  przez `searchKey` (małe litery, bez polskich i innych popularnych znaków diakrytycznych), sekcja nieprzeczytanych
  (`hasUnread` lub `hasMention`), błąd i ponowienie.
- Fabryka konta: `typedef AccountFactory = Future<Account> Function(Session, {required void Function() onTokenRejected})`,
  `Account` = `RcRestApi` + `AccountRepository`. Do czasu fali 2 `main` używa `UnwiredServerApi`
  i `unwiredAccountFactory` (zawsze odmawiają z kodem `not-wired`).

### Nawigacja i ekrany

- `sessionRedirect` (czysta funkcja, testy w `test/app/routes_test.dart`): w trakcie odczytu sesji `/start`, bez sesji
  `/serwer` albo `/logowanie` (zależnie od tego, czy serwer jest sprawdzony), po zalogowaniu wyjście z ekranów wejścia.
  Adres docelowy (np. link do pokoju) przechodzi przez parametr `dalej`; przyjmowane są tylko ścieżki wewnątrz aplikacji.
- `/pokoje` i `/pokoj/:rid` są w `ShellRoute`, który trzyma `RoomListCubit`, więc filtr przetrwa wejście do pokoju.
  Próg układu szerokiego `wideLayoutMinWidth = 840` jest tylko w `lib/src/app/layout.dart`: od niego lista (360 px)
  i pokój są obok siebie, poniżej pokój zastępuje listę, a przycisk wstecz, systemowe „wstecz” i Esc wracają do listy.
- Klawiatura: autofokus na pierwszym polu, Enter przechodzi dalej i zatwierdza, Tab po polach i przyciskach, Ctrl/Cmd+F
  na liście przenosi do wyszukiwania, Esc w pokoju na wąskim oknie. Ustawienia (motyw, język) i wylogowanie
  z potwierdzeniem są w pasku listy.
- Ekran pokoju pokazuje tylko tytuł i informację, że widok rozmowy jest w przygotowaniu (zadanie następne).

### Lokalizacja

gen-l10n z szablonem `app_pl.arb`, pliki wynikowe `*.g.dart` w `lib/l10n/generated/` (pomijane przez analizę i format,
tak jak inne generowane). Generowana lista `localizationsDelegates` odwołuje się do `flutter_localizations`, więc
aplikacja składa własną: `AppLocalizations.delegate` + `GlobalMaterialLocalizations.delegates` z `material_ui`.
Test `test/l10n/arb_keys_test.dart`: te same klucze, te same parametry, brak pustych tekstów.

## Testy i sprawdzenie

- `tool/check.sh`: OK (format, analyze, testy flutchat i rc_core). Testy aplikacji: magazyn sesji (w tym brak magazynu,
  uszkodzone wpisy, sprawdzenie D-Bus na atrapie `dbus-send`), ustawienia, nazwa i katalog bazy, wszystkie cubity
  (`bloc_test`, `mocktail`), przekierowania, motywy, klucze ARB oraz testy widżetów całej drogi na atrapach:
  serwer → złe hasło → 2FA z błędnym kodem → lista z sekcją nieprzeczytanych → filtr → pokój → powrót → wylogowanie,
  a także logowanie samą klawiaturą, Tab, zapamiętana sesja, link do pokoju, układ szeroki i zmiana szerokości, Esc,
  odrzucony token, pasek braku magazynu, motyw w pierwszej klatce, zmiana motywu i języka.
- Wyrywkowo sprawdziłem, że testy łapią usunięcie zachowania (czyszczenie pola kodu, zamiana „ł” w `searchKey`).
- `tool/build.sh all`: linux, web, wasm, apk OK.
- Uruchomienie na żywo sondą (osobny `main`, poza repo: sesja testowa z fikcyjnym tokenem, potem baza: tabela, wstawienie
  wiersza, `count(*)`, `sqlite_version()`; dwa uruchomienia pod rząd):

| Środowisko | Magazyn sesji | Baza |
|---|---|---|
| Linux, Xvfb `:97`, własna sesja D-Bus bez Secret Service | pamięć, `isPersistent=false`, program działa | plik w `$XDG_DATA_HOME/flutchat/bazy`, sqlite 3.54.1, wiersze 1 → 2 |
| Linux, Xvfb, własna sesja D-Bus z gnome-keyring (tymczasowy HOME) | trwały; drugie uruchomienie czyta sesję | jw. |
| Chrome headless, dart2js, COOP/COEP | trwały (localStorage + WebCrypto); drugie wejście czyta sesję | `opfsLocks`, wiersze 1 → 2 |
| Chrome headless, dart2js, bez izolacji | trwały | `sharedIndexedDb`, wiersze 1 → 2 |
| Chrome headless, dart2wasm, COOP/COEP | trwały | `opfsLocks`, wiersze 1 → 2 |

  Bez sprawdzenia D-Bus ta sama sonda na Linuksie bez Secret Service kończyła się SIGABRT (opisane wyżej).
  Właściwa aplikacja (`main.dart`) na Xvfb startuje na ekranie serwera z paskiem o braku magazynu haseł.

## Decyzje

- Przekierowania całkowicie wynikają ze stanu (sesja + serwer): ekrany serwera i logowania same nie nawigują.
- Brak serwera w stanie `ServerCubit` cofa z `/logowanie` na `/serwer` („Zmień serwer” = `change()`).
- Wylogowanie usuwa dane konta z urządzenia (zgodnie z kontraktem `wipe`); odrzucony token ich nie usuwa.
- Język: lista obsługiwanych z gen-l10n (`en`, `pl`), więc dla innego języka systemu rozstrzygnięcie Fluttera wybiera
  pierwszy, angielski.
- Commity kończę linią `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` zgodnie z ustawieniem środowiska
  (zlecenie podawało 5.6).

## Czego nie zrobiono

- Prawdziwe `RcServerApi` i fabryka konta (fala 2: `DioServerApi`, `SyncedAccount`, `DioRestApi`, `DdpRealtime`).
- Docelowy wygląd, ekran rozmowy, wiele kont naraz.
- Usterka silnika Fluttera 3.50 na Linuksie (wyjątki C++ we wtyczkach kończą program) wymaga decyzji: aktualizacja
  Fluttera albo własny magazyn w `linux/`. Do tego czasu ochroną jest sprawdzenie przez D-Bus.
- macOS: Keychain wymaga uprawnienia `keychain-access-groups` w `macos/Runner/*.entitlements` (poza zakresem; nie
  sprawdzone, bo macOS nie buduje się na Linuksie). iOS i Windows też niesprawdzone na urządzeniu.
