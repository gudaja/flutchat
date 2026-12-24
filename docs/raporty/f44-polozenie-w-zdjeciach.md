# f44-polozenie-w-zdjeciach: usuwanie położenia ze zdjęć i filmów (NAP-51)

Przed wysłaniem aplikacja usuwa położenie z kopii zdjęcia albo filmu. Robi to bezstratnie, w
czystym Darcie i bez nowych bibliotek. Przełącznik w Preferencjach, sekcja „Wysyłanie zdjęć i
filmów” (zaraz za „Pobieranie multimediów”): „Usuwaj położenie ze zdjęć i filmów”, domyślnie
włączony, z opisem. Każda zmiana zachowania ma test, który bez niej nie przechodzi. Dla kolejki
wysyłek, ustawienia domyślnego i paska wysyłek sprawdziłem to, cofając zmianę przed zapisem.

## 1. Co zrobione

### Rdzeń: `lib/src/media/location/`

Każda zmiana jest zapisywana w miejscu i nie zmienia długości pliku (`Patch`: nowe bajty albo
wypełnienie). Dzięki temu przesunięcia w pliku zostają ważne: `stco`/`co64`, `iloc`, MPF i
położenie filmu w „zdjęciu w ruchu”. Obraz i dźwięk nie są dekodowane ani kodowane od nowa.

| Plik | Zawartość |
|------|-----------|
| `bytes.dart` | dostęp do bajtów z kontrolą granic, `Patch`, `ByteView` |
| `edits.dart` | zebrane zmiany, znalezione rodzaje położenia, problemy, wspólny limit kroków (2 mln), `Extents` (dane logiczne → zakresy w pliku) |
| `tiff.dart` | EXIF/TIFF: usunięcie wpisu 0x8825 z IFD i wyzerowanie katalogu GPS; miniatura (rekurencyjnie jako JPEG), XMP 700, IPTC 33723, Photoshop 34377; ochrona przed pętlami, najwyżej 64 IFD |
| `xmp.dart` | lekki tokenizer XML z przestrzeniami nazw; właściwości położenia (elementy i atrybuty) zastępowane spacjami |
| `iptc.dart` | rekord 2, pola 26, 27, 90, 92, 95, 100, 101 → spacje; zasoby 8BIM 0x0404/0x0422/0x0424, skrót 0x0425 liczony od nowa |
| `md5.dart` | MD5 do skrótu IPTC i GUID rozszerzonego XMP |
| `jpeg.dart` | APP1 EXIF/XMP/rozszerzony XMP (GUID przeliczany i wpisywany w każdy kawałek i w `HasExtendedXMP`), APP13, MPF (najwyżej 64 obrazy), dane za końcem obrazu: kolejne JPEG i doklejony MP4 („zdjęcie w ruchu”) |
| `png.dart`, `inflate.dart` | `eXIf` (nowa suma CRC), XMP w iTXt; skompresowany XMP i „Raw profile type …” z położeniem → cały fragment zamieniony na `fcRm` z zerami i poprawnym CRC; własny inflate z limitem |
| `riff.dart` | WebP: `EXIF` (z przedrostkiem `Exif\0\0` i bez), `XMP ` |
| `bmff.dart` | MP4/MOV/3GP/HEIF/AVIF: `©xyz`, `loci`, klucze QuickTime, XMP w `uuid`/`XMP_`, pozycje HEIF `Exif` i XMP przez `iinf`/`iloc`, ścieżki `gpmd`/`camm`/`mebx` (próbki wyzerowane przez `stsz`/`stz2`/`stsc`/`stco`/`co64`) |
| `scan.dart` | strumieniowy skaner śladów położenia w surowych bajtach (z zakładką między kawałkami): sprawdza wynik i pliki o nieznanej albo uszkodzonej budowie |
| `guard.dart` | blok, którego nie da się przeczytać: problem tylko wtedy, gdy jego surowe bajty mają ślad położenia |
| `location_plan.dart`, `location_strip.dart`, `location_strip_io.dart` | rozpoznanie formatu po bajtach, plan zmian, wykonanie w pamięci albo na pliku (kopia kawałkami po 1 MB, potem skan wyniku) |

Decyzja dla jednego pliku:

| Sytuacja | Wynik |
|----------|-------|
| przy przeglądaniu są problemy | `failed` |
| brak zmian, ale w wejściu jest ślad położenia | `failed` |
| brak zmian i brak śladu | `unchanged`: plik idzie bez zmian, bajt w bajt, bez kopii |
| są zmiany, ale w kopii został ślad | `failed` |
| są zmiany, a wynik jest identyczny z wejściem | `unchanged` |
| pozostałe przypadki | `cleaned` |

### Wysyłka: `lib/src/media/`

- `location_scrubber.dart` i odmiany `_io`/`_stub`. Na dysku powstaje kopia w
  `flutchat-capture-clean-<pid>-…` w katalogu tymczasowym. Pliki do 256 KB są przetwarzane od
  razu, większe w `Isolate.run`. Plik w pamięci (schowek) przechodzi przez
  `TransferableTypedData`. W web wszystko dzieje się w pamięci.
- `upload_manager.dart`: wszystkie drogi wysyłki przechodzą przez jedno miejsce, `_process` →
  `_prepare`, przed szyfrowaniem i przed sprawdzeniem limitu, typu i sumy. Dotyczy to aparatu,
  galerii, wyboru pliku, przeciągnięcia, wklejenia, udostępnienia, web i ponowienia z kolejki.
  Po zmianie zasady serwera są sprawdzane ponownie, z rozmiarem kopii. Ponowienie po błędzie
  sieci używa tej samej kopii.
- Kopię usuwają: wysłanie, anulowanie, usunięcie z listy i wylogowanie (`releaseAll`). Kopie po
  awarii usuwa `sweepCleanCopies` przy pierwszej wysyłce po starcie (katalogi procesów, które już
  nie działają) i dodatkowo `sweepCapturedFiles` przy starcie (po 7 dniach).
- Awaria: zadanie dostaje `locationProblem`. Pasek wysyłek pokazuje „Nie udało się usunąć
  położenia z tego pliku, więc nie został wysłany.” i przycisk „Wyślij z położeniem”
  (`sendWithLocation`). Zwykłe „Ponów” jest wtedy ukryte. W trakcie pracy pasek pokazuje
  „Usuwanie położenia…”.
- `location_preference.dart`: `StripLocationPreference`, klucz `usuwaj_polozenie_multimediow`.
  `read()` nie czeka na pamięć urządzenia dłużej niż jedną kolejkę zdarzeń. Jeśli pamięć jeszcze
  nie odpowiedziała, przyjmuje wartość domyślną (włączone).

### Pozostałe zmiany

- `lib/src/preferences/media_upload_section.dart` (nowy) i wpięcie w `preferences_page.dart`.
- ARB pl i en: 7 kluczy obok istniejących kluczy preferencji multimediów i paska wysyłek, potem
  `flutter gen-l10n`.
- `docs/prywatnosc.md` i `docs/privacy.md`:
  - akapit „Położenie w zdjęciach” / „Location in photos” opisuje to, co działa naprawdę: co jest
    usuwane, co zostaje, czego aplikacja nie rozpoznaje, co się dzieje przy awarii i ustawienie
    serwera;
  - w tabeli przechowywania nowy wiersz o kopiach `flutchat-capture-clean-…`;
  - przełącznik dopisany do listy ustawień.

## 2. Format × co usuwane × jak sprawdzone

Oznaczenia w kolumnie „Jak sprawdzone”:

- **T**: test jednostkowy z próbką złożoną z bajtów albo małym plikiem wzorcowym
  (`test/fixtures/location/`, współrzędne 0°, 0°), wynik sprawdzony własnym czytnikiem w
  `test/media/location/readers.dart`;
- **P**: piksele po zdekodowaniu identyczne (`instantiateImageCodec` w teście albo Pillow /
  `magick compare` poza testem);
- **N**: niezależne narzędzie (ImageMagick `identify -verbose`, Pillow `getexif`, ffprobe).

| Format | Co usuwane | Jak sprawdzone |
|--------|-----------|----------------|
| JPEG | katalog GPS w EXIF (wskaźnik usunięty z IFD0, katalog wyzerowany) | T, P, N (identify, Pillow) |
| JPEG | GPS w miniaturze EXIF | T |
| JPEG | XMP: `exif:GPS*`, `Latitude`/`Longitude`, photoshop City/State/Country, Iptc4xmpCore Location/CountryCode, Iptc4xmpExt LocationCreated/LocationShown, xmpDM shotLocation (elementy i atrybuty) | T, N (identify) |
| JPEG | rozszerzony XMP (kawałki składane, GUID MD5 przeliczony w kawałkach i w `HasExtendedXMP`) | T (MD5 całości = GUID) |
| JPEG | IPTC rekord 2 (miasto, region, kraj, kod kraju, miejsce) i skrót 0x0425 | T, N (identify: pola puste) |
| JPEG | MPF: GPS w każdym obrazie dodatkowym | T, P, N (Pillow) |
| JPEG | „zdjęcie w ruchu”: doklejony MP4 (`©xyz`, `loci`) | T, P, N (Pillow) |
| PNG | `eXIf` (CRC przeliczone), XMP w iTXt nieskompresowanym (spacje), skompresowanym i „Raw profile” (→ `fcRm`) | T (CRC własnym czytnikiem), P, N (Pillow) |
| WebP | `EXIF`, `XMP ` | T, P, N (Pillow) |
| TIFF | katalog GPS, XMP 700, IPTC 33723, Photoshop 34377 | T |
| HEIC/AVIF | pozycja `Exif` (przez `iloc`, metoda 0 i 1, wiele zakresów) i pozycja XMP (`mime`) | T, P (`magick compare` AE 0 dla gps.avif), N (identify) |
| MP4/3GP | `loci`, `©xyz` | T, N (ffprobe: znika `location`) |
| MOV | `©xyz`, klucze QuickTime z location/gps/iso6709 (nazwa zamazana, element `ilst` → `free`) | T, N (ffprobe: znika `location` i `ISO6709`, `com.apple.quicktime.make` zostaje; film 203 MB dekoduje się, 1290 klatek) |
| MP4/MOV | ścieżki `gpmd`/`camm`/`mebx` z położeniem (próbki wyzerowane) | T (próbka syntetyczna) |
| MP4/MOV | XMP w `uuid` i `XMP_` | T |
| GIF i inne | brak czyszczenia; ślad położenia → zatrzymanie z „Wyślij z położeniem” | T, na żywo (pkt 4) |
| każdy | pliki uszkodzone: seed 44, 10 próbek × 150 losowych uszkodzeń (obcięcia, zmienione bajty, wstawki); bez wyjątków i pętli, wynik zawsze bez śladu albo `failed` | T |

Co zostaje (świadomie, zlecenie dotyczy położenia):

- model i numer seryjny aparatu oraz obiektywu, data i godzina (także `GPSDateStamp` znika
  razem z katalogiem GPS, ale `DateTimeOriginal` zostaje);
- orientacja, profil kolorów, parametry ekspozycji;
- `MakerNotes` w całości;
- pozostałe właściwości XMP i pola IPTC (autor, opis, słowa kluczowe);
- inne klucze QuickTime (np. `make`, `model`, `software`);
- wyczyszczone pola IPTC jako spacje, wyczyszczone XMP jako spacje wewnątrz pakietu;
- w PNG fragment `fcRm` (nieznany fragment pomocniczy, czytniki go pomijają);
- w MOV pudełka `free` w miejscu usuniętych wpisów;
- w HEIF pozycja `Exif` z wyzerowanym katalogiem GPS.

## 3. Wyniki testów

- Nowe testy (51):
  - `test/media/location/location_strip_test.dart` (30): formaty, piksele, uszkodzone pliki,
    pętle, powtarzalność (drugi przebieg daje `unchanged`);
  - `test/media/upload_location_test.dart` (18): kolejka z atrapą i z prawdziwym
    `IoLocationScrubber` w katalogu tymczasowym, granica kawałków 1 MB, pokój szyfrowany,
    ponowienie, sprzątanie, oryginał nietknięty; `MemoryLocationScrubber` (web);
  - `test/preferences/media_upload_section_test.dart` (2);
  - `test/media/uploads_bar_location_test.dart` (1).
- Sprawdzenie przez cofnięcie:
  - wyłączenie wywołania `_prepare` w `_process` → 8 testów `upload_location_test` czerwonych;
  - domyślnie `false` w `StripLocationPreference` → czerwony test sekcji preferencji;
  - ukrycie przycisku „Wyślij z położeniem” → czerwony `uploads_bar_location_test`.
- `tool/check.sh --golden`: **OK, wszystkie kroki** (format, analyze, testy flutchat, rc_core,
  rc_data, rc_e2ee, rc_realtime, rc_rest, rc_ui, złote próbki).
- `flutter build linux --release` i `flutter build web --release`: oba się budują.

### Na żywo

Linux, wydanie, własny Xvfb, szyna z `linux_session_bus.conf`, odizolowane HOME i XDG, serwer
testowy z własnymi kontami i pokojem prywatnym. Plik wskazywała atrapa portalu wyboru plików.
Ruch na porcie 3000 przechwycony przez dumpcap. Wysłane części multipart wyciągnięte z
przechwycenia, pliki pobrane z serwera przez REST jako konto testowe.

| Próba | Wysłane przez aplikację | Pobrane z serwera |
|-------|------------------------|-------------------|
| JPEG z GPS, IPTC City/Country, przełącznik **włączony** | inne bajty, ta sama długość (4657 B); identify: brak GPS, IPTC City/Country puste, orientacja RightTop i model zostają; Pillow: katalog GPS pusty, piksele identyczne z oryginałem | 314 B, bez EXIF (serwer przekodował) |
| ten sam JPEG, przełącznik **wyłączony** | bajt w bajt jak oryginał (sha256 zgodne); identify: `GPSLatitude`, `City: Atlantyda` | 314 B, bez EXIF, identyczny z próbą wyżej |
| MOV z `©xyz`, przełącznik **wyłączony** | bajt w bajt jak oryginał; ffprobe: `location=+00.0000+000.0000/` | bajt w bajt jak wysłany, z położeniem |
| ten sam MOV, przełącznik **włączony** | inne bajty, ta sama długość; ffprobe: brak `location` | bajt w bajt jak wysłany, bez położenia |
| GIF z XMP `exif:GPSLatitude` w komentarzu, przełącznik włączony | nie wysłany: komunikat „Nie udało się usunąć położenia…” i przycisk „Wyślij z położeniem”; po kliknięciu wysłany bajt w bajt | bajt w bajt jak oryginał |

- Oryginały w katalogu próby po wszystkich wysyłkach są bez zmian (sha256 i `cmp` z plikiem
  wzorcowym).
- W katalogu tymczasowym nie zostały kopie `flutchat-capture-clean-…`.
- Przełącznik zachowuje stan po wyjściu z preferencji i powrocie.
- Ustawienie serwera `Message_Attachments_Strip_Exif` jest na serwerze testowym włączone
  (odczytane, nie zmieniane). Dlatego JPEG pobrany z serwera nie ma EXIF niezależnie od
  przełącznika: serwer obrócił i przekodował obraz (16×12 → 12×16, 4657 → 314 B). Ustawienie nie
  dotyczy filmów: MOV wraca z serwera dokładnie taki, jaki wysłała aplikacja. Akapit w
  dokumentach prywatności o tym mówi.
- Na koniec usunięte: konta, pokój, przechwycenie i zrzuty. Zamknięte: aplikacja, Xvfb, szyna,
  atrapa portalu i dumpcap.

## 4. Pomiary

`dart compile exe` (AOT), `stripLocationFile` z pliku do kopii na dysku lokalnym, 3 przebiegi.

| Plik | Rozmiar | Czas | Uwagi |
|------|---------|------|-------|
| JPEG z GPS (Pillow, losowy obraz 4000×3000) | 13 MB | 44–58 ms | większość to kopiowanie pliku i skan wyniku |
| MOV z `©xyz` (1080p, 43 s, `moov` na końcu) | 203 MB | 560–573 ms | zmienione 25 bajtów, długość ta sama; ffprobe po zmianie: dekoduje się, 1290 klatek |

W aplikacji pliki ponad 256 KB są przetwarzane w osobnym wątku (`Isolate.run`), więc interfejs
w tym czasie nie stoi. Pasek pokazuje „Usuwanie położenia…”.

## 5. Decyzje

1. **Zmiany tylko w miejscu, bez zmiany długości.** Nie trzeba przeliczać przesunięć `stco`,
   `iloc`, MPF ani filmu w „zdjęciu w ruchu”, a duży film nie wymaga przepisywania `moov`. Koszt:
   w pliku zostają puste miejsca (spacje, zera, `free`, `fcRm`).
2. **XMP i IPTC: spacje zamiast usuwania.** Pakiet XMP z dopełnieniem spacjami jest poprawny.
   W IPTC długość pola się nie zmienia, a czytniki pokazują puste pole.
3. **PNG: skompresowanego fragmentu nie kompresuję od nowa.** Cały fragment staje się `fcRm` z
   zerami i poprawnym CRC: to fragment pomocniczy, który czytniki pomijają. Inne dane z tego
   samego skompresowanego XMP też znikają.
4. **Klucze QuickTime:** nazwa klucza zamazana literami `x`, wartość w `ilst` zamieniona na `free`.
   ffmpeg najwyżej ostrzega o brakującej wartości, a odtwarzanie działa.
5. **Skaner** uznaje `©xyz`/`loci` za ślad tylko wtedy, gdy przed nazwą jest wiarygodny rozmiar
   pudełka. Bez tego losowe bajty skompresowanego obrazu dawałyby fałszywe zatrzymania.
6. **Blok, którego nie da się przeczytać,** oznacza problem tylko wtedy, gdy jego surowe bajty
   zawierają ślad położenia. Inaczej każdy lekko uszkodzony plik byłby zatrzymywany.
7. **Błąd (wyjątek) przy przeglądaniu** traktuję jak położenie nie do usunięcia: zatrzymanie z
   wyborem, a nie wysłanie po cichu.
8. **Pliki do 256 KB bez osobnego wątku.** Przetworzenie trwa ułamek milisekundy, krócej niż start
   wątku. Do tego `Isolate.run` nie kończy się w testach widżetów z udawanym czasem.
9. **Web: w pamięci, w wątku interfejsu.** Plik i tak jest w pamięci, a w przeglądarce nie ma
   `Isolate.run`.
10. **Odczyt ustawienia nie czeka na pamięć urządzenia.** Jeśli nie odpowie od razu, obowiązuje
    wartość domyślna, czyli włączone. To wybór bezpieczniejszej strony.
11. **Anulowanie usuwa kopię,** więc ponowienie po anulowaniu przegląda plik od nowa.
12. **Ponowne sprawdzenie zasad serwera po zmianie** (rozmiar, typ). Limit i suma liczone są z
    wysyłanej kopii.
13. **Nazwa sekcji „Wysyłanie zdjęć i filmów”** stoi zaraz za istniejącą „Pobieranie multimediów”,
    bo zlecenie wskazuje miejsce przy ustawieniach plików i multimediów. Osobna sekcja jest
    czytelniejsza niż dopisanie przełącznika do sekcji pobierania.

## 6. Czego nie zrobiono / nie sprawdzono

- **XMP w UTF-16/32:** nie jest rozpoznawany i nie jest czyszczony; skaner szuka śladów ASCII,
  więc taki plik może pójść z położeniem. W praktyce aparaty i telefony zapisują XMP w UTF-8.
- **MakerNotes:** zostają w całości. U niektórych producentów mogą zawierać położenie.
- **Pofragmentowany MP4 (`moof`):** `©xyz`/`loci` w `moov` są usuwane, ale próbki ścieżek
  `gpmd`/`camm` we fragmentach nie są zerowane.
- **BigTIFF i surowe pliki aparatów** (DNG, CR2, NEF…): BigTIFF nie jest obsługiwany. Surowe
  pliki o budowie TIFF przechodzą przez czytnik TIFF, ale nie były testowane.
- **GIF z XMP:** jest zatrzymywany, nie czyszczony.
- **`iloc` w metodzie 2** (odwołania między pozycjami): pozycja nie jest czyszczona. Jeśli ma ślad,
  plik jest zatrzymywany.
- **Ścieżka `mebx`:** zerowane są wszystkie próbki ścieżki, która ma klucz położenia, także inne
  klucze tej ścieżki.
- **Android i iOS:** sprawdzone tylko testami (ta sama ścieżka w `UploadManager`). Na urządzeniu
  nie uruchamiałem. Web na żywo też nie: sprawdzony jest build i testy `MemoryLocationScrubber` (uruchamiane na maszynie wirtualnej Darta, nie w przeglądarce).
- **Niezależne narzędzie dla TIFF, PNG z „Raw profile” i ścieżek `gpmd`:** brak exiftool w
  systemie, więc sprawdzone tylko własnym czytnikiem w testach.
- **Pomiar na telefonie:** pomiary pochodzą tylko z komputera.
