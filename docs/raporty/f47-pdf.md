# f47: podgląd PDF

Zakres: MED-14 (podgląd dokumentów PDF), na ekranie podglądu z f46.
Stan: **gotowe**. Braki i rzeczy niesprawdzone opisuję w części 6.

## 1. Co działa

### Format i rozpoznanie

- Nowy format `PdfPreviewFormat` w `lib/src/preview/pdf/`, dopisany na początku listy w
  `preview_formats.dart`. Innych plików podglądu z f46 nie zmieniałem.
- Format pasuje do rozszerzenia `pdf` albo do pliku bez rozszerzenia z typem `application/pdf`
  lub `application/x-pdf`. O tym, czy treść da się pokazać, decyduje sygnatura `%PDF-` w
  pierwszych 1024 bajtach (tyle dopuszcza specyfikacja PDF przed nagłówkiem), nie rozszerzenie.
  Fałszywy `.pdf` dostaje komunikat f46 „nie da się pokazać”.
- Limit: 64 MB na urządzeniach, 32 MB na webie.

### Przeglądanie (`pdf_document_view.dart`)

- Strony jedna pod drugą, przewijane w pionie, z odstępem i cieniem z motywu.
- Powiększanie: gest szczypania, Ctrl+kółko, przyciski „Pomniejsz”/„Powiększ”, Ctrl+= / Ctrl+-
  (też na klawiaturze numerycznej), „Dopasuj do szerokości” i Ctrl+0. Procent powiększenia ma
  etykietę dla czytnika ekranu.
- Po zmianie szerokości widoku (okno, panel spisu treści) dopasowanie do szerokości zostaje, a
  ręczne powiększenie nie jest ruszane. Miejsce w dokumencie się nie zmienia.
- Numer strony: pole „Numer strony” i „z N”. Enter przechodzi na stronę; za duży numer daje
  ostatnią stronę. Uchwyt przewijania pokazuje numer strony. Etykieta widoku dla czytnika
  ekranu: „Strona X z N”.
- Szukanie: te same skróty i pasek co w podglądzie tekstu: Ctrl/Cmd+F, Enter i F3 to następne
  trafienie, Shift+Enter i Shift+F3 to poprzednie (z zawijaniem), Esc zamyka. Status „X z N”
  albo „Brak trafień” jest w regionie na żywo z `container: true`. Limit to 10 000 trafień.
- Zaznaczanie tekstu myszą i dotykiem, Ctrl+A i Ctrl+C. Strzałki, PageUp/PageDown, Home i End
  obsługuje przeglądarka pdfrx (fokus jest na widoku).
- Spis treści, gdy dokument go ma: przycisk na pasku. Na szerokim ekranie (od 720 px) panel
  stoi obok stron i zostaje otwarty, na wąskim zasłania strony i zamyka się po wyborze.
  Poziomy są wcięte, fokus trafia na pierwszą pozycję, Esc zamyka panel.
- Linki w dokumencie: link wewnętrzny przewija do strony bez pytania. Adres zawsze najpierw
  pokazuje okno „Otworzyć link z dokumentu?” z pełnym adresem; domyślny fokus jest na „Anuluj”.
  „Otwórz” przekazuje adres do `onLink` podglądu, czyli tą samą drogą co linki z wiadomości.
- Kolory i rozmiary pochodzą z motywu, cienie z `RcShadows` (test architektury `bez_stalych`
  przechodzi). Teksty są w ARB pl i en; uruchomiłem `flutter gen-l10n`.

### Hasło

- Jedno wywołanie `PdfDocument.openData` z `passwordProvider`. Pierwsza próba jest bez hasła;
  każde kolejne pytanie oznacza, że poprzednie hasło było złe. Wtedy pojawia się komunikat
  „Nieprawidłowe hasło…” w regionie na żywo.
- Formularz: pole hasła z przełącznikiem „Pokaż hasło” i bez podpowiedzi autouzupełniania,
  „Anuluj” i „Otwórz” (nieaktywne przy pustym polu). Esc w polu działa jak Anuluj.
- Po anulowaniu widać stan „Dokument jest zablokowany” z przyciskiem „Wpisz hasło”, który
  dostaje fokus.
- Hasło nie jest nigdzie zapisywane. Pole czyści się przed przekazaniem hasła do PDFium. Logi
  zawierają tylko typ błędu. Na żywo sprawdziłem, że ani złe, ani dobre hasło nie trafiło do
  logu aplikacji ani do plików sesji.

### Miniatura na karcie pliku (`pdf_thumbnail.dart`)

- Pierwsza strona nad wierszem karty pliku, tylko gdy bajty są już na urządzeniu, w pamięci
  podręcznej mediów konta (po podglądzie albo pobraniu). Dla samej miniatury nic nie jest
  pobierane; testy sprawdzają, że nie ma żadnego żądania.
- Dla pokoju szyfrowanego bajty z pamięci podręcznej są odszyfrowywane w pamięci kluczem pliku.
- Pliki ponad 16 MB, z hasłem, uszkodzone albo bez sygnatury nie dostają miniatury.
- Obrazy są tylko w pamięci, najwyżej 32 (LRU). Rysowanie odbywa się po jednym. Wylogowanie
  (`AccountMedia.wipe`) czyści miniatury.
- Po zamknięciu podglądu PDF karty bez bajtów sprawdzają pamięć jeszcze raz, więc miniatura
  pojawia się od razu. Pliki, z których miniatura nie wyszła, nie są ponawiane (poprawka po
  próbie na żywo, część 3).
- Koszt: jedno otwarcie PDFium i jedna strona przy wysokości 160 dp, bez pobierania. Uznałem,
  że jest proporcjonalny.

### Licencje i budowanie

- Wpis „PDFium” w `lib/src/about/bundled_resources.dart` z plikiem
  `assets/licenses/LICENSE-PDFium.txt`. Plik zawiera licencje PDFium, pdfium-binaries i 15
  składników, a dla Androida jeszcze 3. Teksty pochodzą z archiwów wydania sprawdzonych sumą
  SHA-256. Hook pakietu je wyrzuca, a pdfrx nie rejestruje ich w `LicenseRegistry`. pdfrx i
  pakiety Darta są na ekranie licencji jak dotąd.
- Opis w `docs/licencje-natywne.md` (nowa sekcja o PDFium). W `README.md` i `README.pl.md`
  opisałem tryb dewelopera na Windowsie (dowiązania symboliczne), pobieranie PDFium przy
  pierwszym budowaniu i WASM z zasobów aplikacji.

## 2. Bezpieczeństwo: audyt źródeł pdfrx 3.8.2 i pdfrx_engine 0.10.9

| Pytanie | Wynik | Gdzie |
|---|---|---|
| Zapis treści na dysk przy `openData` | brak: do 1 MB `FPDF_LoadMemDocument`, większe `FPDF_LoadCustomDocument` z odczytem z `Uint8List`; my zawsze ładujemy całość do pamięci (część 3) | `pdfrx_engine/lib/src/native/pdfrx_pdfium.dart` (`_openData`, `openCustom`) |
| Inne zapisy | tylko `openUri` (pamięć podręczna HTTP), `PdfFontManager` (fonty do `cacheDir/pdfrx.fonts`), `saveTo`, na webie `addFontData` (IndexedDB); żadnej z nich nie używamy | `native/pdf_file_cache.dart`, `pdf_font_source.dart` |
| Katalog pamięci pdfrx | ustawiony na `<flutchat-open>/<pid>-pdfrx` (sprzątany przy następnym starcie), polityka dyskowa 0 B / 0 wpisów; na żywo katalog nie powstał | `pdf_engine.dart`, `pdf_cache_dir_io.dart` |
| Sieć w czasie działania | tylko `openUri`; dla pewności `Pdfrx.createHttpClient` rzuca wyjątek | `pdf_engine.dart` |
| Domyślny baner błędu pdfrx | otwiera pub.dev przez `url_launcher`; zastąpiony własnym (`errorBannerBuilder`) | `pdf_document_view.dart` |
| WASM na webie | domyślnie z zasobów aplikacji `assets/packages/pdfrx/assets/` (`pdfium.wasm`, `pdfium_worker.js`, `pdfium_client.js`); inny adres tylko przez `Pdfrx.pdfiumWasmModulesUrl` albo meta `pdfium-wasm-module-url`, których nie ustawiamy; w zbudowanym `main.dart.js` i skryptach pdfrx nie ma adresów CDN | `pdfrx/lib/src/wasm/pdfrx_wasm.dart` (`_resolveModuleUrl`) |
| JavaScript dokumentu | PDFium zbudowany z `pdf_enable_v8 = false` i `pdf_enable_xfa = false`; środowisko formularzy tworzone bez platformy JS; pdfrx nie wywołuje akcji JS | `args.gn` w archiwum pdfium-binaries |
| Fonty zastępcze | PDFium na Linuksie czyta fonty systemowe z dysku; bez pobierania | — |
| Linki | nieobsługiwane, póki nie ustawi się `linkHandlerParams`; u nas zawsze z potwierdzeniem | `pdf_document_view.dart` (`_onLink`) |
| Zwolnienie pamięci | `PdfDocument.dispose` zwalnia dokument natywny; przeglądarka zwalnia obrazy stron | test licznika otwartych dokumentów |

Pokój szyfrowany: bajty po odszyfrowaniu idą do `openData` w pamięci. PDFium nie zapisuje
niczego na dysk. Pamięć podręczna mediów konta działa jak w f46 i nie jest częścią tego
zlecenia.

## 3. Próba na żywo

Linux, wydanie, własny Xvfb, szyna z `linux_session_bus.conf` (`test/helpers/linux_live_session.sh`),
odizolowane HOME i XDG, okno 1280×800. Na serwerze testowym założyłem jednorazowe konta i pokój
(`rc_fixture.py`) i wysłałem 7 plików:

- `raport.pdf`: 6 stron, link, spis treści;
- `tajne.pdf`: AES-256 z hasłem;
- `podrecznik.pdf`: prawdziwy podręcznik z dystrybucji, 9,6 MB, 1202 strony, spis treści;
- `gruby-300.pdf`: 300 stron;
- `plakat-a0.pdf`: strona A0;
- `uciety.pdf`: plik ucięty w połowie;
- `smieci.pdf`: nagłówek `%PDF-` i 64 KB losowych bajtów.

| Próba | Wynik |
|---|---|
| karty przed otwarciem | bez miniatur (bajtów nie ma na urządzeniu) |
| `raport.pdf` | dopasowanie do szerokości, link podświetlony; kliknięcie adresu pokazuje ostrzeżenie z adresem, Esc anuluje; Ctrl+F „kiwi” i Enter dają „2 z 2” i stronę 5; spis treści obok stron, powiększenie dopasowane do węższego widoku bez zmiany miejsca |
| po zamknięciu | miniatura pierwszej strony na karcie |
| `tajne.pdf` | złe hasło daje komunikat, dobre otwiera dokument; brak miniatury; haseł nie ma w logu ani w plikach sesji |
| `podrecznik.pdf` (przed poprawką) | **zawieszenie**: kręciło się bez końca, proces bezczynny |
| `podrecznik.pdf` (po poprawce) | 1202 strony, End, szukanie „VirtualBox” od razu pokazuje trafienia („1 z ponad 1400”, liczy dalej); miniatura z okładką |
| `gruby-300.pdf` | End daje stronę 300 |
| `plakat-a0.pdf` | powiększenie do 427% bez problemu |
| `uciety.pdf`, `smieci.pdf` | komunikat „Tego dokumentu PDF nie da się otworzyć: może być uszkodzony…” |

Błędy znalezione na żywo i poprawione, każdy z testem, który bez poprawki nie przechodzi:

1. **Pliki ponad 1 MB się nie otwierały.** Przy większych plikach pdfrx czyta kawałki przez
   `FPDF_LoadCustomDocument` z wywołaniem zwrotnym (`NativeCallable.listener`) do izolatu, który
   otwiera dokument. Wątek PDFium czeka na zmiennej warunkowej. W aplikacji i w teście widżetu
   odpowiedź nie przychodziła, a w zwykłym teście Darta ten sam plik się otwierał. Przyczyny w
   pdfrx nie znalazłem do końca. Poprawka: `maxSizeToCacheOnMemory: bytes.length`, więc PDFium
   zawsze dostaje całość przez `FPDF_LoadMemDocument`, w podglądzie i w miniaturze. Koszt: druga
   kopia bajtów w pamięci natywnej, póki dokument jest otwarty (najwyżej 64 MB). Test: „plik
   ponad 1 MB otwiera się”.
2. **Nieudane miniatury były ponawiane** (hasło, uszkodzenie) przy każdym zamknięciu podglądu:
   w logu było widać kolejne próby. Teraz ponawiane są tylko pliki, których bajtów nie było.
   Test: „nieudana miniatura nie wraca po każdym zamknięciu podglądu”.

Wcześniej, na testach (opisane w commitach): dopasowanie po zmianie szerokości działało klatkę
później i skakało na początek strony, przez co przerywało przejście wybrane w tej chwili ze
spisu treści. Teraz działa od razu i zostawia miejsce w dokumencie.

### Sieć

Co 0,2 s zapisywałem listę połączeń procesu aplikacji (`ss -tunap`, filtr po PID) przez całą
próbę. Wyszło 3070 odczytów w dwóch uruchomieniach, przy wszystkich krokach z tabeli. Jedynym
adresem był `127.0.0.1:3000` (serwer testowy, TCP). Nie było połączeń UDP (DNS) ani innych
adresów, także po kliknięciu linku (anulowanym). Ograniczenie: połączenie krótsze niż 0,2 s
mogło umknąć. Dlatego wynik uzupełnia audyt z części 2.

### Pamięć (RSS procesu, `/proc/PID/status`)

`podrecznik.pdf` (9,6 MB, 1202 strony), 10 cykli: otwarcie, End, szukanie „VirtualBox” (tysiące
trafień), zamknięcie.

| Chwila | VmRSS |
|---|---|
| przed pierwszym otwarciem | 498 MB |
| otwarty z szukaniem (szczyt cykli) | 865–988 MB |
| po zamknięciu, cykle 1–5 | 758, 706, 819, 886, 875 MB |
| po zamknięciu, cykle 6–10 | 796, 782, 811, 810, 839 MB |
| 30 s bezczynności po cyklach | 860 MB, stabilnie |

Po każdym zamknięciu RSS spada o 100–200 MB względem otwartego dokumentu. Przez 10 cykli nie
rośnie liniowo: zostaje w przedziale 700–890 MB. Do stanu sprzed pierwszego otwarcia nie wraca
(zostaje ok. 300 MB). Tego nie rozłożyłem na sterty Darta i natywną. Najbardziej
prawdopodobne jest zatrzymanie pamięci przez alokator i stertę Darta po pierwszym dużym
dokumencie, bo kolejne cykle nic nie dokładają. W testach licznik otwartych dokumentów PDFium
wraca do zera po zamknięciu. Interfejs nie zamarzał: zrzut po ok. 9 s od dotknięcia karty
(otwarcie, End, wpisanie frazy) pokazywał już dokument z trafieniami, a szukanie liczyło dalej w
tle. Dokładnego czasu otwarcia nie mierzyłem.

Na koniec usunąłem konta i pokój. Zamknąłem aplikację, Xvfb, szynę i rejestrator połączeń.
Narzędzia, pliki próby i zrzuty leżały poza repozytorium (zrzuty w ignorowanym `build/`) i
zostały usunięte.

## 4. Rozmiar wydania

| Cel | Przed pdfrx | Z pdfrx | Różnica |
|---|---|---|---|
| Linux (`build/linux/x64/release/bundle`) | 48 710 832 B | 57 864 805 B | **+9,15 MB** (`libpdfium.so` 8,05 MB, `libpdfrx_pdfium_gate.so` 17 KB, reszta kod Darta) |
| Android arm64 (`tool/build.sh apk-release`) | 51 018 503 B | 58 520 788 B | **+7,50 MB** (`libpdfium.so` 6,6 MB nieskompresowany) |
| Web (`build/web`) | 56 466 641 B | 62 300 927 B | **+5,83 MB** (`pdfium.wasm` 5,23 MB, skrypty 158 KB, reszta JS) |

Bazę zbudowałem z tego samego drzewa z cofniętym na chwilę `pubspec.yaml`.

## 5. Wyniki testów i budowania

- `tool/check.sh --golden`: **wszystkie kroki OK** (format, analyze, testy flutchat i pakietów
  rc_core, rc_data, rc_e2ee, rc_realtime, rc_rest, rc_ui, goldeny).
- Budują się: `flutter build linux --release`, `flutter build web --release` i
  `tool/build.sh apk-release` (wszystkie po ostatnich poprawkach).
- Nowe testy:
  - `test/preview/pdf/pdf_preview_test.dart`: rozpoznanie (rozszerzenie, typ, sygnatura),
    otwarcie i zamknięcie (licznik dokumentów), fałszywy `.pdf`, losowe bajty, ucięty plik,
    hasło (złe i dobre, anulowanie, blokada i ponowienie, Esc, zamknięcie w trakcie pytania),
    powiększanie (przyciski, skróty, dopasowanie, etykieta), spis treści obok stron z
    dopasowaniem, skok do strony, szukanie (Ctrl+F, Enter, F3, Shift+F3, zawijanie, brak
    trafień, Esc), spis treści (wcięcia, fokus, przejście, Esc), wąski ekran, linki (ostrzeżenie,
    anulowanie, otwarcie tą samą drogą, link wewnętrzny), Ctrl+A/Ctrl+C, 300 stron i A0, plik
    ponad 1 MB;
  - `test/preview/pdf/pdf_thumbnail_test.dart`: bez bajtów nie ma miniatury ani żądania; z
    bajtami jest miniatura bez żądania; po zamknięciu podglądu karta dostaje miniaturę; dokument
    z hasłem, uszkodzony albo za duży nie dostaje miniatury; nieudana miniatura nie jest
    ponawiana;
  - `test/preview/pdf/pdf_golden_test.dart`: dokument ze spisem treści i szukaniem, hasło po
    złej próbie, karta z miniaturą; 5 motywów × komputer i dotyk. Obejrzałem obrazy;
  - `test/about/bundled_resources_test.dart`: wpis PDFium z licencjami składników.
- Zmienione oczekiwania w testach cudzych plików:
  - `test/preview/file_preview_test.dart`: `plan.pdf` ma teraz format, choć nie tekstowy;
  - goldeny `test/room/goldens/listy/*`: wiersz PDF na liście plików pokoju jest teraz celem
    podglądu z podświetleniem fokusu. Obejrzałem obrazy.
- Pliki testowe PDF generuje `test/preview/pdf/pdf_samples.dart` w pamięci. Plik z hasłem to
  `test/fixtures/pdf/password-aes256.pdf` (mutool, opis w README obok). PDFium w testach
  rozgrzewa `setUpAll(warmUpPdfEngine)`: wątek PDFium utworzony w strefie FakeAsync
  zawieszał kolejne testy.

## 6. Decyzje, braki, niesprawdzone

Decyzje:

- PDF pod innym rozszerzeniem (np. `.bin` z treścią PDF) nie dostaje podglądu, bo wybór formatu
  w `file_preview_page.dart` idzie po rozszerzeniu, a tego pliku miałem nie zmieniać. Plik bez
  rozszerzenia z typem PDF go dostaje.
- Obejście błędu pdfrx: cel `/XYZ` z pustym `top` PDFium zwraca jako 0, a pdfrx przewija wtedy
  na dół strony. Taki cel (top pusty albo 0) traktuję jako górę strony.
- Link z dokumentu zawsze wymaga potwierdzenia, także `https`.
- Miniatura powstaje tylko z pamięci podręcznej mediów konta, nie z kopii trzymanych dla
  „Otwórz” (ARC-03) ani z listy pobrań.
- Esc w polu hasła anuluje (jak w innych oknach), zamiast od razu zamykać podgląd.

Niesprawdzone i braki:

- Web na żywo: WASM z zasobów aplikacji sprawdziłem tylko w źródłach pdfrx i w zbudowanych
  plikach, bez przeglądarki z listą żądań.
- Android, iOS, macOS i Windows nie były uruchamiane. Nie sprawdziłem, czy xcframework dla
  iOS/macOS też jest bez V8, ani czy jego licencje są te same co w archiwach Linux/Android.
  Budowania na Windowsie (tryb dewelopera) nie próbowałem.
- Pełnej przyczyny zawieszenia przy czytaniu kawałkami nie znalazłem (część 3). Obejście jest
  przetestowane.
- Pamięć po pierwszym dużym dokumencie nie wraca do stanu wyjściowego (ok. +300 MB, stabilnie
  przez 10 cykli). Nie rozłożyłem tego na stertę Darta i natywną.
- Miniatura z pokoju szyfrowanego (odszyfrowanie z pamięci podręcznej) nie ma osobnego testu.
  Ścieżka jest ta sama co w podglądzie z f46.
- Formularze PDF są tylko rysowane, bez wypełniania.
