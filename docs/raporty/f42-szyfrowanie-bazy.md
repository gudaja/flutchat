# f42 szyfrowanie bazy: raport

Zakres: szyfrowanie lokalnej bazy kont do wyboru (F-09). Przełącznik „Szyfruj bazę wiadomości” jest
w Preferencjach, w sekcji „Szyfrowanie bazy na urządzeniu” zaraz pod blokadą aplikacji. Działa dla
całego urządzenia i domyślnie jest wyłączony. Klucze są losowe, osobne dla każdego konta i leżą
w systemowym magazynie sekretów. Przełączanie w obie strony idzie przez kopię obok pliku. Brak klucza
ma osobny ekran.

## Model zagrożeń

**Przed czym chroni.** Chroni przed odczytem historii z samego pliku bazy, czyli z kopii katalogu
danych bez dostępu do odblokowanego magazynu sekretów tego użytkownika. Przykłady:
- kopia zapasowa katalogu domowego albo `~/.local/share` (pęku kluczy w niej nie ma, albo jest
  zaszyfrowany hasłem logowania);
- obraz dysku lub wyjęty dysk komputera bez szyfrowania całego dysku;
- inny użytkownik komputera, któremu uprawnienia pozwalają czytać pliki;
- narzędzia synchronizujące katalogi do chmury;
- resztki bloków po usunięciu pliku, jeśli powstały, gdy baza była już zaszyfrowana.

Szyfrowanie obejmuje wszystko, co leży w bazie: wiadomości (także odszyfrowaną treść z E2EE), szkice,
kolejkę wysyłki, indeks szukania FTS5, użytkowników i ustawienia serwera. Obejmuje też dzienniki
`-journal`, `-wal` i `-shm`. Pliki tymczasowe SQLite są w pamięci (`SQLITE_TEMP_STORE=2`).
ChaCha20-Poly1305 dodaje do każdej strony znacznik uwierzytelniający. Zmieniona strona daje błąd
zamiast fałszywej treści, ale podmiany całego pliku na starszą wersję szyfrowanie nie wykrywa.

**Przed czym nie chroni.**
- Przed programem działającym jako ten sam użytkownik, gdy magazyn sekretów jest odblokowany.
  GNOME Keyring i KWallet wydają sekret każdemu procesowi tego użytkownika, a na Androidzie z rootem
  da się odczytać klucz z Keystore przez aplikację. Taki program może też czytać pamięć procesu.
- Przed osobą z odblokowanym urządzeniem. Przed nią chroni blokada aplikacji, a tekst blokady mówi
  teraz, że sam PIN niczego nie szyfruje.
- Pobrane pliki, ich kopie w archiwum i pamięć podręczna obrazów nie są szyfrowane. Mówi to zdanie
  przy przełączniku (decyzja niżej).
- Nazwa pliku nadal koduje adres serwera i użytkownika. Rozmiar i czas zmiany pliku są widoczne.
- Przed resztkami jawnej bazy sprzed włączenia na nośnikach flash, w systemach plików copy-on-write
  (btrfs, APFS) i w migawkach. Aplikacja usuwa pliki, ale nie kontroluje fizycznych bloków.
  Podczas włączania na chwilę powstają też jawna kopia (`VACUUM INTO`, przed `rekey`) i dziennik
  `rekey` z jawnymi stronami. Aplikacja usuwa je przed podmianą albo przy następnej próbie, ale
  zastrzeżenie o fizycznych blokach dotyczy także ich.
- Przed serwerem. Dane na serwerze są niezmienione.
- Przed podglądem powiadomień, schowkiem i plikami, które sam zapiszesz.

## Rozwiązanie

### Biblioteka

`pubspec.yaml`, sekcja `hooks`:
```yaml
hooks:
  user_defines:
    sqlite3:
      source: sqlite3mc
```

Hook pakietu `sqlite3` (3.9.3) dołącza SQLite3 Multiple Ciphers 2.7.1 (SQLite 3.54.1) zamiast
zwykłego SQLite. Nowych zależności nie ma. Szyfr to `chacha20` (ChaCha20-Poly1305, 32 bajty
zarezerwowane na stronę). FTS5 jest włączone.

Bez klucza biblioteka otwiera zwykłe bazy tak jak SQLite. Potwierdza to cała dotychczasowa bateria
testów baz (rc_data, flutchat), która przechodzi na sqlite3mc bez zmian.

Licencja SQLite3MC to MIT (Ulrich Telle), a samo SQLite jest w domenie publicznej. Wpis jest
w „O programie” (`bundled_resources.dart`), a tekst w `assets/licenses/LICENSE-SQLite3MultipleCiphers.txt`.

### Klucz

- 32 bajty z `Random.secure()`, zapisane jako 64 znaki hex.
- Każde konto ma osobny klucz w `FlutterSecureStorage` pod nazwą `flutchat.baza.<klucz konta>`.
  To ten sam magazyn co tokeny. Przy błędzie magazynu klucz nigdy nie trafia do pamięci zastępczej.
- Klucz trafia do bazy jako surowy: `PRAGMA cipher='chacha20'` i `PRAGMA key='raw:hex:…'`
  w `setup` połączenia, przed pierwszym odczytem. Nie jest wyprowadzany z hasła.
  `PRAGMA hexkey` w SQLite3MC przepuszcza klucz przez PBKDF2, więc go nie używam.
- `SqliteException.toString()` zawiera treść polecenia, czyli klucz. Dlatego każdy błąd z warstwy
  szyfrowania zamieniam na kod (`DatabaseConversionFailed`, `DatabaseKeyException`). Logi dostają
  tylko typ i kod błędu. Testy sprawdzają, że klucz nie pojawia się w wyjątkach.
- `DatabaseKeyHolder.toString()` nie pokazuje klucza.

### Przełączanie (`convertDatabase`, `lib/src/storage/database_cipher_io.dart`)

1. **prepare**: usuwa resztki poprzedniej próby (`<baza>.sqlite.nowa` z dziennikami). Otwiera źródło,
   wykonuje `wal_checkpoint(TRUNCATE)` z wymogiem `busy=0`, a potem zapisuje liczbę wierszy każdej
   zwykłej tabeli i `user_version`.
2. **copy**: `VACUUM INTO` do `<baza>.sqlite.nowa`. Kopia ma klucz źródła.
3. **rekey**: kopia dostaje `PRAGMA rekey`. Przy szyfrowaniu jest to nowy klucz, przy odszyfrowaniu
   pusty.
4. **verify**: sprawdza nagłówek pliku (jawny albo zaszyfrowany zgodnie z celem),
   `integrity_check = ok`, liczbę wierszy w każdej tabeli i `user_version`.
5. **swap**: usuwa dzienniki oryginału (po udanym checkpoincie są puste) i robi `rename` kopii na
   oryginał.

Przy szyfrowaniu klucz zostaje zapisany w magazynie i odczytany z powrotem przed krokiem copy.
Klucz, którego nie da się odczytać, przerywa zmianę, a baza zostaje jawna. Klucz usunięty z magazynu
po odszyfrowaniu przestaje być potrzebny dopiero po podmianie pliku.

Przerwanie w dowolnym miejscu przed `rename` zostawia nietknięty oryginał. Resztki usuwa następna
próba. Przerwanie po `rename` daje już nowy stan, który zgadza się z magazynem kluczy. Ustawienie
jest zapisywane jako pierwsze, więc przerwana zmiana kończy się przy następnym otwarciu konta.

`sqlcipher_export` w SQLite3MC nie istnieje, a `VACUUM INTO` z adresem URI wymaga `uri=true`
w otwarciu. Stąd `VACUUM INTO` + `rekey` na kopii.

### Otwarte konta (`SwitchableExecutor`)

Konta nie trzeba wylogowywać ani zamykać. `SwitchableExecutor` owija executor drift i działa tak:
- wstrzymuje nowe zapytania;
- czeka na trwające zapytania, transakcje i dostęp wyłączny;
- zamyka połączenie i wykonuje konwersję;
- zawsze otwiera bazę ponownie (z nowym kluczem albo bez) i woła `ensureOpen`.

Zapytania konta czekają przez cały czas konwersji i nic nie ginie. Test z 220 zapisami w trakcie
włączania to potwierdza. Tekst w UI mówi o tym wprost.

### Stan aplikacji (`DatabaseEncryption`, `lib/src/session/database_encryption.dart`)

- **Otwarcie konta** (`prepare`):
  - plik jawny: bez klucza;
  - brak pliku przy włączonym szyfrowaniu: nowy klucz, więc nowa baza od razu jest zaszyfrowana;
  - plik zaszyfrowany: klucz z magazynu.
  - Gdy stan pliku nie zgadza się z ustawieniem, konwersja rusza w tle po otwarciu.
- **Brak klucza (przejściowy)** to magazyn niedostępny albo błąd we/wy. Ekran pokazuje
  „Spróbuj ponownie” i „Nie teraz”, bez usuwania czegokolwiek.
- **Brak klucza (trwały)** to brak klucza w magazynie albo klucz niepasujący (kod 26 SQLite).
  Ekran mówi, że lokalnej historii nie da się odczytać i że wiadomości na serwerze zostały.
  „Zacznij od nowa” wymaga potwierdzenia („Usuń i zacznij od nowa”). Automatycznie nic nie znika.
  „Nie teraz” chowa ekran, a Preferencje pokazują wtedy „Pokaż”.
- **Błąd magazynu przy włączaniu**: baza zostaje jawna, a w Preferencjach jest komunikat dla konta
  z powodem i „Spróbuj ponownie”.
- **Pełny dysk** (errno 28 / SQLITE_FULL): oryginał zostaje, komunikat „brak miejsca”.
- **Wylogowanie** usuwa bazę (dotychczasowy mechanizm ze znacznikiem) i klucz konta.
- Ponowne logowanie, zanim stara baza zniknęła, najpierw próbuje usunąć jej pliki. Bez tego
  zaszyfrowana baza bez klucza zostałaby jako nieczytelna.
- **Web**: brak sekcji (`databaseEncryptionSupported = false`).
- **Linux bez Secret Service**: przełącznik wyłączony z wyjaśnieniem, że potrzebny jest magazyn
  haseł (np. GNOME Keyring albo KWallet). Wynik sprawdzenia przez D-Bus jest zapamiętany jak dotąd,
  bo wyjątek libsecret zabija proces. „Spróbuj ponownie” wymusza nowe sprawdzenie.
- Brak biblioteki szyfrującej (gdyby hook nie zadziałał): przełącznik wyłączony z osobnym tekstem.

## Pomiary

### Rozmiar paczki

Wartości to rozmiar biblioteki w bajtach (sqlite3 → sqlite3mc).

| Platforma | sqlite3 | sqlite3mc | Przyrost |
|---|---|---|---|
| Linux x64 | 1 823 736 | 2 347 160 | +523 KB (+29%); gzip 912 290 → 1 131 894 (+219 KB) |
| Linux arm64 | 1 870 928 | 2 306 440 | +435 KB |
| Android arm64 | 1 887 416 | 2 196 200 | +309 KB |
| Android arm | 1 881 832 | 2 244 928 | +363 KB |
| Android x64 | 1 816 720 | 2 319 272 | +503 KB |
| Android ia32 | 1 781 344 | 2 400 320 | +619 KB |
| iOS arm64 | 1 761 256 | 2 037 160 | +276 KB |
| macOS x64 / arm64 | 1 745 456 / 1 806 992 | 2 209 944 / 2 084 928 | +464 / +278 KB |
| Windows x64 | 1 711 104 | 2 223 104 | +512 KB |

Pakiet wydania na Linuksie: `bundle/lib/libsqlite3mc.so` ma 2 347 160 B. APK z emulatora zawiera
`lib/x86_64/libsqlite3mc.so` (2 197 192 B) i plik licencji.

### Wydajność na 300 000 wiadomości

Test: `packages/rc_data/test/cipher_perf_test.dart`, `RC_PERF=1`. Procesor i7-14700KF, baza 316 MiB
jawna i 330 MiB zaszyfrowana. Podana mediana z dwóch przebiegów na zmianę.

| Operacja | Jawna | Zaszyfrowana | Stosunek |
|---|---|---|---|
| Otwarcie + pierwsze okno | 1,1 ms | 1,3 ms | 1,24× |
| Przewijanie (okno 50 wierszy, średnio) | 0,8 ms | 0,9 ms | 1,09× |
| Szukanie: częste słowo | 0,5 ms | 0,5 ms | ≈1× |
| Szukanie: fragment | 0,4 ms | 0,4 ms | ≈1× |
| Szukanie: dwa słowa | 0,6 ms | 0,6 ms | ≈1× |
| Szukanie: brak trafień | 0,0 ms | 0,0 ms | ≈1× |

### Czas przełączania

Pomiar w aplikacji (`test/storage/database_cipher_perf_test.dart`, `RC_PERF_DB`) na ext4 i NVMe,
dla bazy 316 MiB:

| Przebieg | Czas | Szczegóły |
|---|---|---|
| Włączenie | 4,8 s | kopia gotowa po 0,42 s, rekey po 3,3 s, weryfikacja (`integrity_check` i liczenie wierszy) po 4,79 s |
| Wyłączenie | 4,9 s | |
| Na tmpfs | ok. 2,4 s / 2,6 s | samo `VACUUM INTO` + `rekey`: 0,8 s |

Postęp jest odświeżany co 200 ms. Liczy go rozmiar kopii w kroku copy i rozmiar dziennika rekey
w kroku rekey. Pasek idzie płynnie: copy 2–45%, rekey 45–85%, weryfikacja 85–97%.

Na emulatorze Androida (API 34, x86_64) przy 2000 wierszach zaszyfrowanie trwało 54 ms,
a odszyfrowanie 14 ms.

## Próby na żywo

**Linux, wydanie** (`flutter build linux --release`, własny Xvfb, własna szyna sesji i gnome-keyring
z `test/helpers/linux_live_session.sh`, sterowanie przez AT-SPI, serwer testowy, własny pokój
z 300 wiadomościami):

1. Logowanie i otwarcie pokoju. Baza jest jawna i zawiera tekst wiadomości. Do pola pisania
   wpisany szkic.
2. Włączenie przełącznika. Po mniej niż 0,25 s plik nie ma nagłówka SQLite. Ani w nim, ani nigdzie
   w katalogach danych, pamięci podręcznej i konfiguracji sesji nie ma tekstu wiadomości ani szkicu.
   W magazynie sekretów pojawia się `flutchat.baza.<konto>`.
3. Restart aplikacji. Historia i szkic wracają z zaszyfrowanej bazy. Szukanie „zamekkluczowy” daje
   6 trafień z sekcji „Najpierw wyniki z tego urządzenia”.
4. Wyłączenie z potwierdzeniem. Plik znowu jest jawny z kompletem danych, klucz zniknął z magazynu.
5. Ponowne włączenie, potem wylogowanie. Plik bazy i klucz znikają.
6. Ponowne logowanie. Nowa baza jest zaszyfrowana od pierwszego zapisu.
7. Usunięcie klucza z magazynu przy zamkniętej aplikacji, potem start. Pokazuje się ekran
   „Nie da się odczytać lokalnej historii” z nazwą konta, a plik zostaje nietknięty. Po „Zacznij
   od nowa” i „Usuń i zacznij od nowa” jest nowa zaszyfrowana baza z nowym kluczem, a konto działa.
   W logu jest tylko „Nie udało się otworzyć konta: DatabaseKeyException”, bez klucza.

Pokój i sesję alice usunąłem, a proces sesji i Xvfb zamknąłem.

**Android** (własny emulator API 34 x86_64, `integration_test/database_cipher_device_test.dart`):
- biblioteka szyfrująca i FTS5 działają;
- konwersja w obie strony w katalogu aplikacji przeszła;
- prawdziwy `SecureDatabaseKeyStore` (Keystore) zapisuje, czyta i usuwa klucz.

Emulator usunąłem.

## Testy

- `test/storage/database_cipher_test.dart` (28):
  - biblioteka i FTS5, format klucza, brak klucza w błędach;
  - stany pliku;
  - szyfrowanie bez jawnych resztek (plik, `-wal`, `-shm`, kopia), zły i brakujący klucz,
    odszyfrowanie;
  - zachowany schemat `RcDatabase` i `user_version`, zaszyfrowany WAL;
  - przerwanie po każdym kroku w obie strony z dokończeniem przy następnej próbie;
  - śmieciowa kopia z poprzedniej próby;
  - brak miejsca na każdym kroku, nieudana weryfikacja.
  - `expectNoPlaintext` szuka nagłówka `SQLite format 3` i znanego tekstu wiadomości we wszystkich
    plikach katalogu.
- `test/storage/switchable_executor_test.dart` (4): czekanie na transakcję, błąd pracy, zamknięcie
  w trakcie transakcji i w trakcie podmiany.
- `test/session/database_encryption_test.dart` (16):
  - wyłączone nie dotyka magazynu; web; brak Secret Service; brak biblioteki;
  - dwa konta z różnymi kluczami;
  - włączenie na dwóch otwartych kontach przy równoległych zapisach, z postępem;
  - wyłączenie usuwa klucze; dokończenie przerwanej zmiany;
  - magazyn gubiący zapis, a potem ponowienie; brak miejsca;
  - zgubiony klucz, zły klucz, magazyn niedostępny i odświeżenie;
  - „Nie teraz”, „Pokaż”, „Zacznij od nowa”; wylogowanie.
- `test/session/open_account_encryption_test.dart` (3): prawdziwe pliki przez `openAccount`. Nowa
  baza jest zaszyfrowana. Brak klucza przerywa otwarcie przed połączeniem z serwerem, a plik zostaje.
  Wylogowanie usuwa plik i klucz.
- `test/preferences/database_encryption_section_test.dart` (6): przełącznik z potwierdzeniem
  i zdaniem o zakresie; brak Secret Service; ekran zgubionego klucza z potwierdzeniem; „Nie teraz”
  i „Pokaż”; błąd przejściowy (tylko ponowienie).
- `test/session/account_database_files_test.dart` (+1): ponowne logowanie usuwa zwolnione pliki
  starej bazy. Bez zmiany w `account_database_files_io.dart` test nie przechodzi, sprawdzone.
- `test/about/bundled_resources_test.dart` (+1): `source: sqlite3mc` w pubspec i wpis w „O programie”.
- `tool/check.sh --golden --live`: wszystkie kroki OK (format, analyze, flutchat, rc_core,
  rc_data, rc_e2ee, rc_realtime, rc_rest, rc_ui), a złote obrazy bez zmian.
  - Za pierwszym razem padł `rc_e2ee/test/live_e2e_web_test.dart`, bo w `PATH` nie było `node`
    (to samo co w raportach f16 i f21). Po dodaniu Node 24 do `PATH` cała bramka przeszła.
  - Moje commity `rc_e2ee` nie dotykają.

## Decyzje

- **Pliki i pamięć podręczna nie są szyfrowane.** Obrazy z dysku, odtwarzacz mpv, „Otwórz w…”
  i udostępnianie potrzebują jawnych ścieżek. Szyfrowanie wymagałoby odszyfrowywania do plików
  tymczasowych albo własnego strumienia dla każdego z tych miejsc. Kod wideo w `lib/src/room/content`
  był poza zakresem. Zdanie przy przełączniku i polityka prywatności mówią o tym wprost.
- **Konwersja na otwartych kontach w tle** (`SwitchableExecutor`) zamiast wymagania restartu.
  Zapytania czekają, tekst w UI to mówi.
- **Ustawienie leży w SharedPreferences** (`flutchat.szyfrowanie_bazy`). To nie jest sekret, a musi
  być znane przed otwarciem kont.
- **Błąd magazynu przy włączaniu** zostawia bazę jawną z komunikatem i ponowieniem. Nie blokuje
  konta.
- **Ekran braku klucza** zakrywa aplikację (fokus i semantyka treści pod spodem są wyłączone), ale
  da się go odłożyć przyciskiem „Nie teraz”, żeby inne konta były używalne.
- **Klucz niepasujący** (kod 26) traktuję jak zgubiony, a nie jak błąd przejściowy. Tak bywa po
  odtworzeniu kopii zapasowej.
- **Pliki poza listą zakresu**, w minimalnym zakresie:
  - `lib/src/app/app.dart`: pole w `AppDependencies` i owinięcie ekranem problemów pod blokadą;
  - `lib/main.dart`: utworzenie `DatabaseEncryption`;
  - `lib/src/about/bundled_resources.dart` i plik licencji;
  - `test/kierunek/rtl_app_harness.dart`: parametr;
  - tekst `appLockProtects` i jego test: zdanie „sam kod nie szyfruje” odsyła do nowej opcji;
  - `integration_test/database_cipher_device_test.dart`, `packages/rc_data/test/cipher_perf_test.dart`.
- **Szyfr chacha20** (domyślny w SQLite3MC) zamiast `sqlcipher`. Formatu SQLCipher nie
  potrzebujemy, a chacha20 jest szybszy bez AES-NI (stare telefony).

## Czego nie zrobiono albo nie sprawdzono

- iOS, macOS i Windows nie są sprawdzone. Biblioteki się budują (rozmiary wyżej), ale aplikacji tam
  nie uruchamiałem. Na Windows niesprawdzone jest `rename` kopii na istniejący plik i zachowanie
  przy pliku otwartym przez inny proces.
- Android tylko na emulatorze x86_64, bez prawdziwego telefonu. Przełącznika w aplikacji na
  Androidzie nie klikałem, sprawdziłem warstwę bazy i Keystore.
- Linux bez Secret Service i KWallet sprawdzone tylko testami, bez próby na żywo.
- Prawdziwe zabicie procesu w trakcie konwersji dużej bazy nie było próbowane na żywo. Testy
  przerywają konwersję po każdym kroku i sprawdzają stan plików, który jest taki sam jak po zabiciu
  procesu. Pełny dysk też tylko w testach (błąd wstrzykiwany).
- Nie ma `fsync` katalogu po `rename`. Przy utracie zasilania tuż po podmianie system plików może
  wrócić do starej nazwy, czyli do starej, nadal spójnej bazy z kluczem w magazynie.
- Możliwe zakleszczenie: kod wewnątrz transakcji, który czeka na zapytanie spoza niej na tym samym
  executorze w chwili rozpoczęcia konwersji. Nie przeglądałem pod tym kątem całego kodu.
- Uprawnienia pliku bazy (0644 według umask) zostały bez zmian, tak jak było przed f42.
- Zauważone przy próbie na żywo, poza zakresem: w drzewie AT-SPI rozwinięta treść
  `PreferenceSection` pojawia się po przycisku „O programie”, a nie pod nagłówkiem sekcji.
  Dotyczy wspólnego widżetu sekcji, nie tylko tej nowej.

## Przegląd

Niezależny przegląd z próbami na prawdziwych plikach. Główne pytanie: czy da się stracić
lokalną historię albo trwale stracić do niej dostęp. Poprawione błędy są w tabeli niżej. Każdy
ma test, który bez poprawki nie przechodzi.

### Co poprawiono

| Waga | Usterka | Poprawka | Test |
|---|---|---|---|
| wysoka | Po odszyfrowaniu klucz znikał z magazynu, zanim zmiana nazwy pliku była na dysku. Magazyn utrwala usunięcie od razu (Android: fsync pliku ustawień), a f2fs i btrfs utrwalają zmianę nazwy nawet po kilkudziesięciu sekundach. Utrata zasilania w tym czasie zostawiała zaszyfrowaną bazę bez klucza, czyli trwałą utratę historii. Raport wyżej zakładał, że wraca „stara baza z kluczem” | Po odszyfrowaniu fsync pliku bazy zaraz po zmianie nazwy (`_syncRename`). Przy szyfrowaniu nie, bo fsync jednego pliku na btrfs mógłby utrwalić zaszyfrowaną bazę przed wcześniej zapisanym kluczem | `database_cipher_fault_child.dart` przez `tool/database_cipher_fault.sh`: dziennik `rename`, `fsync` i `unlink` z LD_PRELOAD, fsync bazy między zmianą nazwy a usunięciem klucza |
| średnia | `SwitchableExecutor`: zapytanie wydane w tej samej turze pętli zdarzeń co `replace` przechodziło przez wstrzymanie i trafiało na zamykane połączenie (błąd zapytania, np. utracony zapis synchronizacji albo kolejki wysyłki). Dwie wymiany wydane naraz biegły równocześnie. Wymiana czekająca na poprzednią ruszała po zamknięciu bazy (praca na zamkniętym koncie, otwarte połączenie bez właściciela) | Sprawdzenie wstrzymania i zajęcie bez `await` pomiędzy (`_enter`, `replace`, `close`); `replace` sprawdza zamknięcie po czekaniu | `switchable_executor_test.dart` (3 nowe) |
| niska | Komunikat o nieudanym przełączeniu (np. brak miejsca) pojawiał się po pracy w tle bez ogłoszenia czytnikowi ekranu | `Semantics(container: true, liveRegion: true)` wokół komunikatu | `database_encryption_section_test.dart` (obszar na żywo, okno 320 px) |

### Próby

- **Zabijanie procesu (SIGKILL)**: `tool/database_cipher_kill.py` i
  `test/storage/database_cipher_kill_child.dart`. Każda próba to osobny proces na tych samych
  plikach: dwa konta (90–140 MB i 4–110 MB), ciągłe zapisy po jednym wierszu, przełączanie w obie
  strony w kółko, zabicie w losowej chwili (zwykle w trakcie przełączania, co czwarte przy starcie
  w trakcie dokańczania przerwanej zmiany). Następny proces sprawdza jak aplikacja po starcie:
  `prepare` bez błędu klucza, wszystkie potwierdzone wiersze, `quick_check`, po dokończeniu zmiany
  stan pliku zgodny z wyborem, przy włączonym brak nagłówka SQLite i tekstu wierszy we wszystkich
  plikach katalogu. Wynik: 310 zabić w czterech seriach, w tym 250 na kodzie po poprawkach, 0
  błędów. W tych 250 zabicie trafiło w przygotowanie 25 razy, w kopię 57, w zmianę klucza 120, w
  sprawdzenie 38, w podmianę 4, w same zapisy 6. Przełączenie bazy 100 MB trwało ok. 1,1 s
  (tmpfs).
- **Błędy zapisu**: `tool/database_cipher_fault.sh` (biblioteka LD_PRELOAD): ENOSPC i EIO po
  0 B, 64 KB i 2 MB zapisu kopii i jej dziennika, nieudany fsync kopii i dziennika, nieudana
  zmiana nazwy, w obie strony (32 przypadki). Za każdym razem: błąd w `failures`, stan pliku bez
  zmian, wszystkie wiersze, klucz w magazynie i w otwartej bazie bez zmian, brak resztek, konto
  zapisuje dalej, ponowienie bez błędu kończy zmianę, a po zaszyfrowaniu w plikach nie ma
  jawnego tekstu.
- **Na żywo (Linux, debug, własny Xvfb, szyna z `linux_session_bus.conf`, własny
  gnome-keyring)**: logowanie, pokój ze 120 wiadomościami ze znacznikiem, szkic. Włączenie:
  plik bez nagłówka, bez znacznika i szkicu, w żadnym pliku danych, pamięci podręcznej
  i konfiguracji sesji nie ma znacznika. Restart: historia i szkic są. Wyłączenie
  z potwierdzeniem: plik jawny, znacznik i szkic w nim. Restart: historia i szkic są. Ponowne
  włączenie, zablokowanie pęku kluczy i restart: ekran „Baza konta jest teraz niedostępna”
  (po ponownym zalogowaniu, bo sesje też leżą w pęku), plik bazy bajt w bajt ten sam.
- Zakleszczenie z raportu („transakcja czeka na zapytanie spoza niej”) nie jest nowe: sam drift
  na zwykłym `NativeDatabase` czeka tak samo (sprawdzone próbą), `SwitchableExecutor` nie
  dodaje nowego przypadku.
- Bez zmian i w porządku: klucz zapisany i odczytany przed kopią, `_createKey` nie nadpisuje
  klucza zaszyfrowanej bazy, chwilowy brak magazynu (wyjątek wtyczki, zablokowany pęk) nigdy
  nie usuwa bazy ani klucza, „Zacznij od nowa” tylko po potwierdzeniu i tylko dla tego konta,
  wylogowanie w trakcie szyfrowania czeka na koniec zmiany i usuwa pliki i klucz tylko tego
  konta (nowy test w `database_encryption_test.dart`), eksport i przywracanie archiwum idą
  przez zapytania (bez kopiowania pliku bazy), SQLite3MC z `TEMP_STORE=2` (pliki tymczasowe
  w pamięci), `secure_delete` i FTS5 `secure-delete` ustawiane przy każdym otwarciu
  zaszyfrowanej bazy w próbach.

### Niepotwierdzone i otwarte

- Utrata zasilania nie była symulowana. Poprawka opiera się na tym, jak ext4, btrfs, XFS i f2fs
  utrwalają zmianę nazwy przy fsync pliku. Na APFS (macOS, iOS) i NTFS nie sprawdzano.
- Druga kopia aplikacji na tej samej bazie: przełączenie podmienia plik, a druga kopia pisze
  dalej do starego. Wydania na Linuksie i Windows uruchamiają się raz, Android ma jeden proces,
  ale wersja debug i Linux bez szyny sesji pozwalają na dwie kopie (bez szyny nie ma jednak
  magazynu haseł, więc i przełączania).
- Pasek postępu ogłasza każdą zmianę procentu (tak samo jak przywracanie archiwum).
- iOS, macOS, Windows i Android bez prób na żywo.
