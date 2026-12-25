# f31-trwale-kopie-i-android: trwałe kopie plików, wylogowanie, przeniesienie historii na żywo

Stan: punkty 1–3 i 5 zrobione; punkt 4 zrobiony z jednym ograniczeniem (zapis na
Linuksie sprawdzony warstwą pod oknem zapisu, bez atrapy portalu plików, opis niżej).
Bramki: `tool/check.sh --golden` OK, `tool/check.sh --live` OK (serwery 3000 i 3100, test
web E2EE z Node 22 przez `RC_E2E_NODE`), `tool/build.sh apk-release` OK.

## Commity

| Commit | Co |
|---|---|
| `eaaec85` | ARC-10: kopie plików w trwałym katalogu danych, pamięć podręczna w katalogu cache, jednorazowe przeniesienie starych kopii, wykluczenie z kopii systemu (iOS/macOS), prawa 0700 |
| `84c13a5` | ARC-10: wylogowanie usuwa bazę konta z `-wal`, `-journal`, `-shm`; ponowienie przy starcie |
| `edf5952` | ARC-10: klucze plików z pokoi szyfrowanych odtwarzane z zachowanego szyfrogramu po przywróceniu |
| `1991015` | Eksport z kopiami plików także z pokoi szyfrowanych (szyfrogram) |
| `3582975` | Kolorowe serce w szybkich reakcjach (czcionka emoji platformy) |
| `b21cf8e` | Kafel serwera pod adresem IP pokazuje cały port |
| `6e1ac38` | „Ctrl+K” i „Skróty klawiszowe” tylko z klawiaturą fizyczną albo na komputerze |
| `d47ddee` | Fokus w polu szukania wiadomości po otwarciu także na dotyku |
| `12d91a5` | Powiadomienie w tle o wiadomościach z przerwy w połączeniu |
| `2be05c1` | Błąd z próby na żywo: `E2eeCubit.watchRoom` gubił zmianę stanu klucza pokoju zaraz po subskrypcji (ekran zostawał przy „establishing”) |
| `057a894` | Błąd z próby na żywo: kopie w tle pobierały z serwera pliki, które przywracanie właśnie zapisywało z archiwum |
| `5a8120f` | Test na żywo przeniesienia historii (`test/local_search/archive_transfer_live_test.dart`) |
| `d9c2f2b` | Błąd z próby na emulatorze: kopia wybranego pliku archiwum (315 MB) zostawała w `cache/file_picker`, także po wylogowaniu |
| `193a3cc` | Wzorce zrzutów po zmianie czcionki emoji |
| `29895e5` | POPRAWKI: plik generowany `rc_colors.g.dart` przywrócony do postaci z generatora (przeformatowany przez pomyłkę w `b21cf8e`), formatowanie dwóch plików |

Każda zmiana zachowania ma test, który bez niej nie przechodzi (sprawdzone przez
uruchomienie przed poprawką).

## Co gdzie leży

`<konto>` to nazwa katalogu konta (`konto_<base32 klucza konta>`), ta sama co plik bazy.

| System | Baza konta | Kopie plików (ARC-10) | Pamięć podręczna mediów |
|---|---|---|---|
| Linux | `$XDG_DATA_HOME` (zwykle `~/.local/share`)`/<id aplikacji>/konto_*.sqlite` | `$XDG_DATA_HOME/flutchat/kopie/<konto>` (0700, katalog `kopie` też 0700) | `$XDG_CACHE_HOME/flutchat/media/<konto>` |
| Android | `app_flutter/konto_*.sqlite` | `app_flutter/flutchat/kopie/<konto>` (sprawdzone na emulatorze, 0700) | `cache/flutchat/media/<konto>` (sprawdzone; nic w `code_cache`) |
| iOS | `Documents/` | `Documents/flutchat/kopie/<konto>`, wykluczone z kopii (`isExcludedFromBackup`) | `Library/Caches/flutchat/media/<konto>` |
| macOS | `~/Documents` kontenera | `…/Documents/flutchat/kopie/<konto>`, wykluczone z kopii | `~/Library/Caches/flutchat/media/<konto>` |
| Windows | `%APPDATA%` (katalog bazy drift) | `%APPDATA%\flutchat\kopie\<konto>` | `%LOCALAPPDATA%\flutchat\media\<konto>` |
| Web | IndexedDB | brak kopii | pamięć przeglądarki |

Ścieżki wylicza `appStoragePaths` (`lib/src/media/media_cache_io.dart`) ze zmiennych
środowiska i `Directory.systemTemp`, bez `path_provider` (jest tylko zależnością
przechodnią, a nowych zależności nie wolno dodawać). Stare kopie
(`<stara pamięć>/<konto>/kept`, na Androidzie w `code_cache`) przenosi pierwsze wczytanie
kopii: zmiana nazwy, a między systemami plików kopiowanie z `fsync`, potem zmiana nazwy
i usunięcie źródła. Opis (`.json`) idzie po danych (`.bin`), więc przerwanie w dowolnym
kroku nie gubi kopii; test przerywa po każdym kroku (ten sam system plików oraz `/dev/shm`
i `/tmp`). Wylogowanie usuwa kopie, pamięć podręczną i bazę. Kopia systemu Androida jest
wyłączona w całości od f28 (`allowBackup="false"`).

## Wylogowanie i baza

`deleteAccountDatabase` zakłada znacznik `<baza>.do-usuniecia`, usuwa `-wal`, `-journal`,
`-shm` i plik główny, a znacznik zdejmuje dopiero, gdy wszystkie zniknęły. Przy starcie
`finishAccountDeletions` kończy usuwanie z pozostawionych znaczników (Windows: plik zajęty),
z pominięciem kont, które są zapisane jako zalogowane. Ponowne logowanie tego samego konta
zdejmuje znacznik przed otwarciem bazy. Na emulatorze: po wylogowaniu w `app_flutter` nie
ma pliku bazy, a katalog kopii jest pusty.

## Przeniesienie historii: wyniki prób

| Próba | Gdzie | Wynik |
|---|---|---|
| Eksport z kopiami: pokój z plikiem 310 MiB i małym plikiem, pokój szyfrowany z plikiem, pokój po usunięciu wiadomości przez serwer (własna polityka pokoju, 86 s) | test na żywo, serwer 3200, zapis `writeArchiveFile` (to samo co na Linuksie po oknie zapisu) | OK: plik 310,1 MiB w 0,4 s, RSS +6,7 MiB |
| Przywrócenie na drugim „urządzeniu” (nowe logowanie, pusta baza) przed podaniem hasła E2E | test na żywo | OK: 39 wiadomości, 3 kopie, plik 310 MiB zgodny (FNV-1a), RSS +6,8 MiB, 0,8 s |
| Usunięte po terminie po przywróceniu i po automacie | test na żywo | OK: zostają (`archived_at`) |
| Plik z pokoju szyfrowanego po haśle E2E | test na żywo | OK: klucz pliku odtworzony z szyfrogramu, plik otwiera się z kopii bez sieci |
| Automat po przywróceniu | test na żywo | OK: pobrał wiadomości wysłane po eksporcie i nowy pokój, wszystkie pokoje „done”, kopii nie pobierał ponownie |
| Zapis przez SAF na Androidzie (release x86_64, emulator API 34): 39 wiadomości, 2 kopie (300 MiB) | emulator, serwer 3200 | OK: `Download/flutchat-2026-12-24.flutarch`, 314,7 MB |
| Przywrócenie przez SAF na czystym profilu (`pm clear`, nowe logowanie, limit pliku „bez limitu”) | emulator | OK: 39 wiadomości, 2 kopie 300 MiB w `app_flutter/flutchat/kopie`, pokoje „aktualne”, automat nie musiał niczego pobierać. RSS 230,5–238,3 MB w 1040 próbkach co 0,2 s (+8 MB przy pliku 315 MB) |
| Kopia wybranego pliku w `cache/file_picker` | emulator | błąd: 300 MB zostawało także po wylogowaniu; poprawione w `d9c2f2b`, sprawdzone ponownie: katalogu nie ma po przywróceniu |

Test na żywo: `RC_TRANSFER_URL=http://127.0.0.1:3200 RC_TRANSFER_ADMIN=… RC_TRANSFER_PASSWORD=…
flutter test -t live test/local_search/archive_transfer_live_test.dart` (ok. 4 min). Na czas
próby włącza `RetentionPolicy_Enabled` z zadaniem co minutę (bez `AppliesTo*`, więc serwer
czyści tylko pokój testu) i podnosi `FileUpload_MaxFileSize`, potem przywraca ustawienia
i usuwa konta i pokoje. Po każdym przebiegu sprawdziłem: ustawienia jak przedtem, żadnych
kont ani pokoi `f31-`.

## Decyzje

- **Linux: zapis przez warstwę niżej zamiast atrapy portalu.** Okno zapisu na Linuksie
  (`file_picker_linux`, portal `FileChooser`) zwraca tylko ścieżkę; treść zapisuje
  `writeArchiveFile` aplikacji, a odczyt to `File.openRead`. Test na żywo idzie przez
  `writeArchiveFile` i odczyt pliku, czyli przez cały kod aplikacji poza samym oknem portalu.
  Atrapy `FileChooser` w `fake_desktop_bus.py` nie zrobiłem (brak czasu).
- **Przywrócenie Android ↔ Linux** idzie tym samym formatem i kodem (`ArchiveTransfer`);
  sprawdziłem Linux → Linux (warstwa danych) i Android → Android (SAF, aplikacja release).
  Wprost między systemami przez interfejs nie sprawdzałem.
- **Kopie z pokoi szyfrowanych w eksporcie**: idą jako szyfrogram, klucze plików nie idą.
  Klucz pliku odtwarza baza z zachowanego `content`, gdy urządzenie ma klucz pokoju
  (`E2eSync._restoreFileKeys`).
- **Kopie w tle wstrzymane na czas przywracania** (`FileKeeper.paused`): przywrócenie
  pierwszej porcji wiadomości włącza archiwum, a kopie w tle zaczynały pobierać te same
  pliki z serwera.
- **Kopia wybranego pliku na Androidzie** jest usuwana po każdej próbie przywrócenia
  (`FilePicker.clearTemporaryFiles`). Czytanie bez kopiowania (`copyToCache: false`)
  wymagałoby własnego kodu `ContentResolver`.
- **`E2eeCubit.watchRoom`** (poza listą plików zadania, poprawka miejscowa): subskrypcja
  zmian przed odczytem bieżącego stanu. Bez tego próba nie przechodziła, a ekran pokoju
  mógł zostać przy „establishing”.
- **Wykluczenie z kopii na iOS/macOS** przez kanał `flutchat/backup` w Swift
  (`URLResourceValues.isExcludedFromBackup`), bez nowej biblioteki. Na tym komputerze
  niezbudowane i niesprawdzone (buduje CI).
- **Powiadomienia z przerwy**: najwyżej 3 w oknie 1 minuty po połączeniu, znacznik
  „powiadomione do” na konto w ustawieniach, więc po restarcie bez powtórek; na pierwszym
  planie reguły jak dotąd.
- **Podpowiedzi skrótów**: na komputerze zawsze; na telefonie po pierwszym klawiszu
  z klawiatury fizycznej (litera, cyfra, Tab, Esc, F1–F12 albo z Ctrl/Alt/Meta).
- **Serce w reakcjach**: emoji proszą o czcionkę kolorowych emoji platformy (Noto Color
  Emoji na Linuksie i Androidzie, Apple Color Emoji, Segoe UI Emoji). Wzorce zrzutów mają
  teraz znak zastępczy (środowisko testów nie ma czcionki emoji). Na emulatorze kolor serca
  nie był oglądany.
- **Kafel serwera pod IP**: znak kafla to cały port, bez skracania.

## Do odhaczenia

- ARC-10: trwałe kopie, pamięć podręczna poza `code_cache` i `/tmp`, przeniesienie starych
  kopii, prawa 0700 na Linuksie, usuwanie przy wylogowaniu, baza z `-wal` i `-shm`,
  klucze plików po przywróceniu: zrobione i sprawdzone (Linux testami, Android na emulatorze).
- Przeniesienie historii na żywo: zrobione (warstwa danych na serwerze, SAF na Androidzie,
  plik 300+ MiB, pamięć zmierzona, automat po przywróceniu).
- Pozostałości z f28 (punkt 5): zrobione.

## Czego nie zrobiono albo nie sprawdzono

- Atrapa portalu `FileChooser` i próba interfejsu aplikacji linuksowej (zapis i wybór
  pliku przez okno). Przywrócenie przez interfejs między Linuksem a Androidem.
- Na emulatorze: pokój szyfrowany i pokój z czyszczeniem po terminie przez interfejs (oba
  sprawdzone testem na żywo), kolor serca w reakcjach, powiadomienie z przerwy w tle.
- iOS, macOS i Windows (wykluczenie z kopii, ścieżki, ponowienie usuwania zajętej bazy na
  Windows): tylko testy jednostkowe ścieżek.
- Zauważone, niepoprawione: na stronie historii licznik „Messages” zaraz po przywróceniu
  pokazywał 0, właściwą liczbę dopiero po ponownym otwarciu strony. Przy przywracaniu na
  nowym urządzeniu limit pliku z ustawień (domyślnie 100 MB) pomija większe kopie z
  archiwum, więc przed przywróceniem trzeba go podnieść.
- Bez `node` w `PATH` test web E2EE w `tool/check.sh --live` kończy się błędem
  uruchomienia `node` (środowisko, nie kod); z `RC_E2E_NODE` wskazującym Node 22 przechodzi.
