# f52-prezentacje-i-archiwa: podgląd prezentacji i spis archiwów (MED-18)

## 1. Co działa

### Prezentacje: pptx, ppsx, pptm, ppsm, potx, potm, odp, otp

Prezentacja otwiera się w istniejącym widoku dokumentu (`DocumentPreview`, model `DocBlock`), bez
drugiego widoku. Format rozpoznaje `presentationFileKind` (rozszerzenie albo typ MIME z serwera),
w `preview_formats.dart` dopisany jest tylko `PresentationPreviewFormat` i `ArchivePreviewFormat`.

- Nad treścią jedno zdanie: „Podgląd pokazuje treść slajdów po kolei, bez układu, animacji
  i przejść. Wierny wygląd zobaczysz po „Otwórz w innej aplikacji””. Na webie zamiast przycisku
  jest mowa o zapisaniu pliku.
- Kolejność slajdów pochodzi z `presentation.xml` (`sldIdLst`) i relacji, a w odp z kolejności
  `draw:page`. Nie zależy od nazw plików.
- Każdy slajd zaczyna się kreską i napisem „Slajd N z M”. Tytuł (symbol `title` albo `ctrTitle`,
  w odp klasa `title`) jest nagłówkiem drugiego poziomu. Gdy slajd nie ma tytułu, nagłówkiem dla
  czytnika ekranu jest sam napis z numerem.
- Slajd ukryty (`show="0"`, w odp `presentation:visibility="hidden"`) jest pokazany ze
  znacznikiem „Ukryty” (ikona oka). Dla czytnika ekranu etykieta to „Slajd N z M, slajd ukryty”.
- Treść jest ułożona według położenia: od góry do dołu, w wierszu w kierunku czytania (od prawej
  w slajdzie od prawej do lewej). Położenie bierze się z kształtu, a gdy go nie ma, z symbolu
  zastępczego układu i wzorca. Współrzędne w grupach (także zagnieżdżonych) są przeliczane
  (`chOff`/`chExt`, w odp `svg:x/y` z jednostkami i `transform`). Gdy któryś kształt nie ma
  żadnego położenia, cały slajd idzie w kolejności z pliku.
- Akapity, poziomy, wypunktowanie i numeracja, także dziedziczone z układu, wzorca
  (`txStyles`, `lstStyle`) i stylów listy odp (z łańcuchem stylów rodzica). Numeracja ma
  liczniki na poziom. Znaki z czcionek Symbol i Wingdings zamieniam na odpowiedniki Unicode
  (●, ■, ▪, ➢, ✓, −, →…), a nieznane na „•”.
- Wyróżnienia (pogrubienie, kursywa, podkreślenie, przekreślenie, indeksy), łamanie wiersza,
  pola. Linki http, https i mailto idą przez `content.onLink`, a linki do slajdu przewijają do
  niego. Inne akcje (program, plik) nie są linkami.
- Tabele ze scaleniami (`gridSpan`/`rowSpan`/`hMerge`/`vMerge`, w odp `number-columns-spanned`
  i komórki zakryte) i wierszem nagłówka.
- Obrazy z plikiem w paczce, z opisem (alt). Obraz z sieci nie jest pobierany: widać sam adres.
- Notatki prelegenta są pod slajdem, w osobnej ramce z nagłówkiem „Notatki prelegenta”.
- SmartArt: tekst z części danych (`dgm:ptLst`) w hierarchii połączeń, odporny na pętle.
- Wykres: tytuł i dane z pamięci podręcznej serii jako tabela (najwyżej 1000 wierszy, 60 serii).
  Bez danych widać ramkę „Wykres…: danych wykresu nie ma w pliku”. W odp tabela pochodzi
  z `Object N/content.xml`. Obiekt osadzony i film albo dźwięk mają ramkę z opisem.
- Teksty zastępcze układu („Kliknij, aby dodać tytuł”) nigdy się nie pokazują. Pomijam też
  stopkę, datę i numer slajdu z układu.
- Pasek narzędzi: spis slajdów („1. Tytuł” albo „Slajd N”), poprzedni i następny slajd, licznik
  „N / M” (dla czytnika „Slajd N z M”), szukanie, kopiowanie całości, powiększenie, jak
  w dokumentach. Licznik pokazuje slajd na górze widoku. Slajd wybrany przyciskiem albo spisem
  zostaje bieżący, dopóki jego początek jest na ekranie. Licznik rezerwuje miejsce na najdłuższą
  wartość i ma cyfry równej szerokości, więc przyciski za nim się nie przesuwają. PageUp
  i PageDown dalej przewijają, a Esc zamyka.
- Kopiowanie całości daje „— N —” przed slajdem i notatki jako „> tekst”.

### Archiwa: zip (jar, war, ear, aar, apk, aab, ipa, xpi, whl, nupkg, vsix, cbz, kmz), tar, tar.gz, tgz, gz

Podgląd pokazuje tylko spis (`lib/src/preview/archive/`). Niczego nie wypakowuje i nie otwiera
plików ze środka.

- Nad drzewem jest podsumowanie „N plików, M folderów, razem X” z separatorem tysięcy. Pod nim
  zdanie „Podgląd pokazuje tylko spis zawartości i niczego nie wypakowuje…” i uwagi: za dużo
  wpisów, ucięte, limit rozpakowania, zaszyfrowane, podejrzane nazwy, rozmiar gz modulo 4 GB.
  Wszystko to jest w regionie na żywo z `container: true`.
- Drzewo folderów: najpierw foldery, potem pliki, alfabetycznie. Folder ma liczbę plików
  i rozmiar, plik ma rozmiar, a oba mają datę, gdy jest w archiwum. Dowiązanie i plik specjalny
  są opisane słowem. Jeden folder na wierzchu jest od razu rozwinięty. Są przyciski „Rozwiń
  wszystkie foldery” i „Zwiń wszystkie foldery”.
- zip: odczyt z katalogu centralnego (EOCD, zip64 z lokatorem, archiwum z przedrostkiem, np.
  samorozpakowujące). Rekordy czytam do końca katalogu według jego rozmiaru, nie licznika
  (licznik 16-bitowy się przewija). Nazwy w UTF-8 (bit 11, pole 0x7075), a bez flagi
  heurystycznie (patrz decyzje). Daty DOS i pole 0x5455. Wpis zaszyfrowany (bit 0, metoda 99)
  ma kłódkę i dla czytnika słowo „zaszyfrowany”. Archiwum wieloczęściowe dostaje komunikat.
- tar: ustar z przedrostkiem, pax (`path`, `size`, `mtime`, także rekordy globalne), długie
  nazwy GNU (`L`, `K`), rozmiary base-256, sprawdzanie sumy nagłówka. Czas zero to brak daty.
- tar.gz: rozpakowanie strumieniem (`decodeLazy`) z limitem, bez trzymania całości. tar w pliku
  `.gz` rozpoznaję po treści.
- Sam gz: nazwa z nagłówka (FNAME), a bez niej z nazwy pliku bez `.gz`. Rozmiar z ISIZE, data
  z nagłówka. Nic poza pierwszym blokiem nie jest rozpakowywane (bomba gz kosztuje kilka MB).
- Nazwy niezaufane: `..`, ścieżka od korzenia (`/`, `\`, `C:`), znaki sterujące (jako symbole
  U+2400…) oraz znaki kierunku i niewidoczne (jako `⟨U+202E⟩`). Są pokazane dosłownie,
  czerwone, z ikoną ostrzeżenia i słowami „podejrzana nazwa” dla czytnika.
- Klawiatura: strzałki góra i dół, PageUp, PageDown, Home, End. W prawo rozwija folder albo
  wchodzi do pierwszego dziecka, w lewo zwija albo wraca do rodzica (w RTL odwrotnie). Enter
  i spacja przełączają folder. Dotknięcie albo kliknięcie zaznacza i przełącza.
- Semantyka wiersza: „nazwa, folder, zaszyfrowany, podejrzana nazwa, informacje, poziom N”,
  stan rozwinięcia, zaznaczenie i przycisk dla folderów.
- Rysowane są tylko widoczne wiersze (`SliverFixedExtentList`). Wysokość wiersza pochodzi
  z pomiaru tekstu przy bieżącej skali, ale nie jest mniejsza niż cel dotyku. Wcięcie kończy się
  na 40% szerokości, a głębszy poziom podaje opis.
- docx, xlsx, odt, epub, 3mf i reszta formatów zip ma dalej własne podglądy. 7z, rar, bz2 i xz
  nie mają podglądu (testy rejestru).

### Wspólne

- Odczyt idzie poza wątkiem UI (`compute`), a na webie w kawałkach (`DocumentWork.chunked`,
  `ArchiveWork.chunked`, generatory oddające wątek). Oba tryby mają testy.
- Limity z komunikatem:
  - prezentacja: 10 000 slajdów (web 2000), zip w środku pptx według limitów `DocZip`
    i `table_zip` (20 000 wpisów, budżet rozpakowania), drzewo XML do 400 tys. węzłów
    i 256 poziomów;
  - archiwum: 500 tys. wpisów (web 100 tys.) i 2 GB rozpakowania tar.gz (web 256 MB);
  - plik do podglądu: 64 MB (web 16 MB).
- Nic nie jest pobierane z sieci. Kolory z pliku są pomijane: wszystkie kolory i rozmiary
  pochodzą z motywu (test architektury `bez_stalych` przechodzi).
- Teksty są w ARB pl i en, dopisane na końcu pliku zgodnie z jego układem. Uruchomiłem
  `flutter gen-l10n`.

## 2. Sprawdzenie z LibreOffice i prawdziwymi archiwami

Prezentację zrobiłem skryptem Python UNO w LibreOffice 26.2, z osobnym profilem
(`-env:UserInstallation`) i własnym potokiem. Ma 5 slajdów z prawdziwymi układami: tytułowy,
tytuł z treścią na dwóch poziomach i notatkami, ukryty slajd z polem tekstowym, dwie kolumny,
pusty slajd z polem tekstowym. Zapisałem ją jako odp, pptx i pdf i porównałem z `pdftotext`.

| | wynik |
|---|---|
| deck.odp | kolejność, tytuły, podtytuł, poziomy (●, –), notatki, ukryty slajd, slajd bez tytułu; tekstów zastępczych brak |
| deck.pptx | to samo. Przed poprawką oba poziomy miały „•”, bo LibreOffice zapisuje znaki Wingdings i Symbol w obszarze prywatnym (U+F06C, U+F02D). Teraz są ● i −, jak w PDF |
| stary.pptx (ppt z LibreOffice pod nazwą pptx) | „To stary format PowerPointa (ppt)…” |

Archiwa z prawdziwych poleceń są w testach (`zgodność z poleceniami zip i tar`):
- Info-ZIP: polskie i długie nazwy, hasło ZipCrypto (`-P`), dowiązanie (`-y`);
- GNU tar w formatach gnu, pax i ustar;
- tar.gz.

## 3. Pomiary

Testy jednostkowe (maszyna deweloperska, tryb testowy):
- pptx z 5000 slajdami: ok. 720 ms;
- odp z 5000 slajdami: 100–120 ms;
- zip z milionem wpisów (zip64, 94 MB): do limitu 500 tys. w ok. 1 s.

Na żywo (wydanie Linux, część 4):
- `5000.pptx` (7,2 MB, z pobraniem z lokalnego serwera): treść po ok. 2 s od kliknięcia karty.
  RSS przez chwilę 832 MB (przed otwarciem 472 MB), po odczycie 493 MB, po zamknięciu 496 MB;
- `duze.zip` (200 000 wpisów w 200 folderach, 23 MB): drzewo po ok. 1–2 s. RSS 503 MB przed,
  592 MB otwarty, 548 MB po zamknięciu. „Rozwiń wszystkie” i End na 200 tys. wierszy razem
  ok. 1,7 s (z czekaniem na zrzut ekranu);
- `bomba.tar.gz` (1 GB zer w 1 MB): od razu jeden plik „bomba.tar, 1 GB”, RSS +8 MB.

Pamięć po zamknięciu nie wraca w całości do stanu sprzed otwarcia, ale przez kolejne otwarcia
nie rośnie. To samo widać w raportach f47 i f51: sterta Darta i alokator zatrzymują pamięć.

## 4. Próba na żywo

Warunki:
- Linux, wydanie, własny Xvfb (1280×800), szyna z `linux_session_bus.conf`
  (`test/helpers/linux_live_session.sh`), odizolowane HOME i XDG, każde polecenie z limitem
  czasu;
- konta i pokój jednorazowe (`rc_fixture.py`), logowanie przez `linux_memory_probe.py login`;
- do pokoju wysłałem 12 plików z LibreOffice, `zip`, `tar`, `gzip` i skryptu.

| plik | wynik |
|---|---|
| deck.pptx | jak w części 2; przyciski następnego slajdu: „3 / 5”, slajd 3 u góry; Esc zamyka |
| projekt.zip (Info-ZIP, hasło na jednym pliku, dowiązanie) | drzewo, kłódka przy `hasla.txt`, „dowiązanie”, daty lokalne; klawiatura: dół, w prawo, w lewo, rozwijanie podfolderów |
| podejrzane.zip | `..`, `/`, `faktura⟨U+202E⟩txt.exe` na czerwono z ostrzeżeniem i uwagą |
| main.dart.gz | jeden plik `main.dart` z nazwą z nagłówka, 4 KB |
| stary.pptx | komunikat o starym formacie |
| uciete.zip (pół archiwum) | „Tego archiwum nie da się odczytać…” (patrz decyzje) |
| 5000.pptx | licznik „1 / 5000”, End: „4998 / 5000”, szukanie „numer 4321”: „1 z 1”, trafienie na ekranie, licznik „4321 / 5000” |
| duze.zip, bomba.tar.gz | część 3 |

Na żywo znalazłem trzy błędy i poprawiłem je. Każda poprawka ma test, który bez niej nie
przechodzi:

1. **End zaraz po „Rozwiń wszystkie foldery”** przewijał tylko do ok. 190. wiersza. Przewijanie
   brało zasięg listy sprzed jej wydłużenia. Teraz po układzie nowej klatki jest drugie
   przewinięcie (test „End zaraz po rozwinięciu wszystkich…”).
2. **Przyciski za licznikiem slajdów przesuwały się**, gdy licznik się wydłużał („1 / 5000” →
   „4998 / 5000”). Test „przyciski za licznikiem slajdów stoją w miejscu”.
3. **Wypunktowanie z pptx z LibreOffice** (część 2).

Wcześniej, w testach widżetów i przy przeglądzie goldenów:
- nagłówek notatek wchłaniał w semantyce tekst notatek;
- „następny slajd” na krótkim ostatnim slajdzie wracał w liczniku do poprzedniego;
- nieudany odczyt archiwum wywracał budowę wierszy (`RangeError`);
- strzałki slajdów wyglądały jak „odpowiedz” i „przekaż”: teraz są to szewrony.

Na koniec usunąłem konta i pokój (`rc_fixture.py cleanup`) i zamknąłem aplikację, Xvfb
i szynę. Sprawdziłem, że żaden mój proces nie został (także `soffice` z własnym profilem).
Zrzuty były w ignorowanym `build/` i je usunąłem razem z katalogami tymczasowymi.

## 5. Decyzje

- **Wyrównanie akapitów pomijam** (do środka, do prawej). Treść idzie jednym wąskim słupem,
  a wyśrodkowany tytuł byłby tylko szumem.
- **Tytuł slajdu to nagłówek drugiego poziomu.** Pierwszy poziom zostaje dla dokumentu, a spis
  slajdów idzie po slajdach.
- **Stopka, data i numer slajdu z układu są pomijane**, tak samo kształty ukryte (`hidden="1"`).
- **Mieszane położenia**: gdy choć jeden kształt nie ma położenia ani u siebie, ani w układzie,
  cały slajd jest w kolejności z pliku. Zgadywanie miejsca dla jednego kształtu częściej myli.
- **`mc:AlternateContent`**: biorę `Choice`, a `Fallback` tylko wtedy, gdy `Choice` nie ma.
- **Wartości wykresu są surowe**, tak jak w pamięci podręcznej (bez formatu liczb z pliku).
- **Bez dodatkowych skrótów slajdów** (np. strzałek): strzałki i PageUp/PageDown przewijają
  treść jak w dokumentach, a slajdy zmienia się przyciskami i spisem.
- **Licznik pokazuje slajd na górze widoku.** Po End może więc pokazać przedostatni slajd, gdy
  ostatni jest krótki. Po wybraniu slajdu przyciskiem licznik trzyma ten slajd, dopóki jego
  początek jest na ekranie.
- **Nazwy zip bez flagi UTF-8**: czyste ASCII bez zmian, poprawny UTF-8 jako UTF-8, a reszta jako
  CP437. Programy Windows często zapisują UTF-8 bez flagi, a prawdziwy CP437 z polskimi znakami
  rzadko jest poprawnym UTF-8.
- **Ścieżki dzielę tylko po `/`.** Ukośnik wsteczny zostaje w nazwie, a z `..` albo na początku
  nazwy oznacza ją jako podejrzaną.
- **Zip tylko z katalogu centralnego**, bez skanowania nagłówków lokalnych. Dlatego ucięty zip
  (bez katalogu) jest „nie do odczytania”. Skanowanie lokalnych nagłówków dałoby spis niezgodny
  z tym, co pokaże każdy program do archiwów.
- **gz: tylko pierwszy człon** (pliki z kilku złączonych członów są rzadkie). ISIZE to rozmiar
  modulo 4 GB, więc przy podejrzeniu jest uwaga: plik spakowany ponad 2 GB albo zapisany rozmiar
  mniejszy, niż pozwala najwyższy stopień kompresji deflate (spakowany / 1032).
- **Plików ze środka archiwum nie otwieram.** Możliwy następny krok: podgląd wybranego pliku
  przez istniejący rejestr formatów, z limitem rozpakowania.
- **Poprawka `tool/check.sh` poza zakresem plików.** `((flutter_done)) || rc=$?` brało kod
  samego `((…))`, więc każdy krok testów pakietów Darta kończył się błędem mimo przechodzących
  testów (zmiana z commita 552d1d50). Bez tego bramka nie mogła przejść. Zmiana ma dwie linie,
  w osobnym commicie.
- Starego testu rejestru „zip nie ma podglądu” nie osłabiłem, tylko zamieniłem: zip ma teraz
  podgląd, a 7z, rar, bz2 i xz nadal nie.
- Wspólne pliki podglądu zmieniłem w niezbędnym zakresie:
  - model: `DocSlide`, `DocSpeakerNotes`, `DocFrame`;
  - `DocBuilder`: `topBlock`, `startSpeakerNotes`;
  - `document_work`: rodzaje pptx i odp;
  - `document_search`: tekst slajdów;
  - `xml_scan`: dwa akcesory atrybutów;
  - `document_preview`: gałęzie dla prezentacji;
  - `preview_formats.dart`: dopisane dwa formaty.

## 6. Testy

- `test/preview/presentation/`:
  - `pptx_reader_test.dart` (26): kolejność, dziedziczenie, położenia, grupy, wypunktowanie,
    przenikanie własności między akapitami, tabele, obrazy, wykresy, SmartArt, notatki, hasło,
    stary ppt, bomba, pętle relacji, 10 000 zagnieżdżonych grup, 5000 slajdów, limit slajdów;
  - `odp_reader_test.dart` (10);
  - `presentation_preview_test.dart` (14): pasek, licznik, spis, ukryty slajd, notatki,
    kopiowanie, link, komunikaty, odp, 320 px przy skali 2, RTL, szukanie z `viewInsets`,
    przyciski za licznikiem, web w kawałkach.
- `test/preview/archive/`:
  - `archive_listing_test.dart` (26): zip, zip64, CP437, przedrostek, wieloczęściowe, bomba,
    milion wpisów, licznik modulo 65 536, tar ustar/GNU/pax, ucięte, gz, tar.gz, bomba gz,
    10 000 zagnieżdżonych folderów, nazwy podejrzane, prawdziwe `zip` i `tar`;
  - `archive_preview_test.dart` (10): podsumowanie, semantyka, kłódka, dotyk, klawiatura, RTL,
    100 000 wpisów (tylko widoczne wiersze), End po rozwinięciu, nazwy podejrzane, komunikaty,
    320 px przy skali 2, web w kawałkach.
- Goldeny: `presentation_golden_test.dart` i `archive_golden_test.dart`, 5 motywów × desktop
  i dotyk (`test/preview/goldens/presentation/`, `…/archive/`). Obejrzałem je.
- `tool/check.sh --golden`: wszystkie kroki OK (format, analyze, testy pakietu głównego razem
  z Impellerem dla `test/preview` i wszystkich pakietów).
- `flutter test --enable-impeller --exclude-tags golden test/preview`: 570 testów OK. Goldeny są
  ze Skii, więc pod Impellerem się różnią; tak samo robi `check.sh`.
- `test/architektura` i `test/l10n`: OK.
- Wydania: `flutter build linux --release`, `flutter build web --release`
  i `tool/build.sh apk-release` budują się (po ostatnich zmianach, nie równolegle z testami).

## 7. Czego nie zrobiłem albo nie sprawdziłem

- Wiernego układu slajdów, animacji i przejść nie odtwarzam (zgodnie ze zleceniem).
- Plików ze środka archiwum nie otwieram. 7z, rar, bz2 i xz nie mają podglądu.
- Prawdziwego pptx z hasłem z PowerPointa nie miałem. Hasło i stary ppt sprawdzają testy na
  nagłówku OLE z nazwami strumieni `EncryptedPackage` i `PowerPoint Document`, a stary ppt także
  plik z LibreOffice na żywo.
- Na żywo nie sprawdzałem RTL, skali tekstu 2, okna 320 px ani drzewa AT-SPI: robią to testy
  widżetów i semantyki. Ruchu sieciowego na żywo nie mierzyłem, bo pliki nie miały odwołań do
  sieci. Czytniki nie mają kodu sieciowego, a obraz z sieci jest tylko adresem (test).
- Wydania web nie uruchamiałem na żywo, tylko zbudowałem. Tryb w kawałkach sprawdzają testy.
- Szczyt pamięci przy 5000 slajdach (+360 MB na czas odczytu) nie był analizowany. Kopia bajtów
  do izolatu i drzewa XML slajdów to prawdopodobne źródła; po odczycie pamięć wraca.
- Nawiasy `⟨ ⟩` przy kodach znaków pochodzą z czcionki zapasowej i wyglądają prawie jak zwykłe
  nawiasy.
- Karta pliku pptx w pokoju ma ikonę spinacza (wspólny kod kart, którego nie zmieniałem).
