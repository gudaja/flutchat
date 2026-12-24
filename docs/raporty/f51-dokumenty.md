# f51-dokumenty: podgląd docx, odt, rtf i epub (MED-16)

## 1. Co działa

Plik docx, docm, dotx, dotm, odt, ott, rtf albo epub otwiera się na wspólnym ekranie podglądu
jako jedna przewijana treść. Nad treścią jest jedno zdanie: „Podgląd pokazuje samą treść, bez
układu stron. Wierny wygląd zobaczysz po „Otwórz w innej aplikacji””, a pod nim uwagi o tym,
co pominięto (usunięte zmiany śledzone, obrazy z sieci, nieobsługiwane obrazy, wzory jako tekst,
makra, obcięcie). Przycisk „Otwórz w innej aplikacji” jest na pasku ekranu podglądu.

### Model i czytniki (`lib/src/preview/document/`)

- `document_model.dart`: bloki `DocParagraph` (nagłówek 1–6, element listy z poziomem i
  znacznikiem, wcięcie, wyrównanie, kierunek, tekst preformatowany), `DocTable` (wiersze,
  scalenia poziome i pionowe, wiersze nagłówka, szerokości kolumn w znakach), `DocImage`,
  `DocPageBreak` (odstęp), `DocNote` (przypisy na końcu); odcinki `DocRun` z bitami: pogrubienie,
  kursywa, podkreślenie, przekreślenie, indeks górny i dolny, kod, odwołanie do przypisu, link.
  Do tego zakładki (`anchors`), spis nagłówków, uwagi i problemy pliku.
- `document_builder.dart`: wspólny budowniczy z limitami. Tabele dzielone na kawałki po 100
  wierszy (przewijanie rysuje tylko widoczne kawałki), tabele zagnieżdżone spłaszczone do
  akapitów komórki.
- Każdy czytnik jest generatorem (`sync*`), który co kawałek pracy oddaje sterowanie.
  `document_work.dart` uruchamia go w osobnym wątku (`compute`), a na web w kawałkach po 8 ms
  z `Future.delayed(Duration.zero)` między nimi.
- **docx** (`docx_reader.dart`): style z dziedziczeniem `basedOn` (nagłówki po `outlineLvl`
  w stylu albo jego przodkach, a nazwa „heading N” / „Title” tylko gdy nie ma `outlineLvl`),
  numeracja z `numbering.xml` (poziomy, formaty: dziesiętne, litery, rzymskie, z zerem, `isLgl`,
  wypunktowania z czcionek symbolowych jako „•”, `lvlText` z `%n`, `startOverride`,
  `lvlOverride`, `numStyleLink`, liczniki wspólne dla abstrakcyjnej numeracji), tabele z
  `gridSpan`, `vMerge`, `gridBefore`, wierszami nagłówka i `bidiVisual`, obrazy `drawing` i
  `pict`/`imagedata` z opisem z `docPr descr`/`title`, linki (`hyperlink` z relacji i
  `anchor`, pola `HYPERLINK` złożone i proste), zakładki, przypisy dolne i końcowe (końcowe
  numerowane i, ii, …), pola tekstowe (`txbxContent`, po akapicie, w którym stoją), zmiany
  śledzone (`ins` pokazane, `del`/`moveFrom` pominięte z uwagą), `AlternateContent` tylko
  `Choice` (bez podwajania), wzory OMML jako tekst kursywą z uwagą, `.docm` czytany tak samo
  (makra nie są uruchamiane, jest tylko uwaga), tytuł z `docProps/core.xml`, plik RTF z
  rozszerzeniem `.docx` przekazany do czytnika RTF.
- **odt** (`odt_reader.dart`): style automatyczne i nazwane (także domyślne), dziedziczenie
  `parent-style-name`, krój o stałej szerokości jako kod, `writing-mode` od prawej do lewej,
  wcięcie, podział strony przed akapitem; listy zagnieżdżone z kontynuacją
  (`continue-numbering`, `continue-list`), `start-value`, `list-header`, `display-levels`
  (każdy poziom w swoim formacie, jak LibreOffice), numeracja konspektu nagłówków, lista bez
  stylu jako wypunktowanie; tabele z `number-columns-repeated`, `number-rows-repeated`,
  scaleniami, komórkami zakrytymi i wierszami nagłówka; ramki z obrazem (pierwszy możliwy do
  narysowania, opis z `svg:title`/`svg:desc`, obraz zapisany w `binary-data`), pola tekstowe,
  przypisy w środku akapitu, zmiany śledzone. Duży `content.xml` (ponad 4 MB) jest czytany dwa
  razy strumieniem: najpierw style automatyczne, potem treść. Plik z `encryption-data` w
  manifeście: komunikat o haśle.
- **rtf** (`rtf_reader.dart`): `\ansicpg`, `\fcharset` dla każdego kroju (strony kodowe 437,
  850, 852, 866, 874, 1250–1258, Mac Roman), `\u` z `\uc`, znaki dwubajtowe, `\'hh`; grupy
  pomijane (`\*`, `fonttbl`, `colortbl`, `stylesheet`, `info`, nagłówki i stopki itd.); tabele
  (`\trowd`, `\cellx`, `\clmgf`/`\clvmgf`), listy z `\listtext` i `\pntext`, obrazy PNG i JPEG
  (`\pict` szesnastkowo i `\bin`), WMF, EMF i inne pominięte z uwagą; przypisy; pola
  `HYPERLINK` i `INCLUDEPICTURE` (adres zamiast obrazu). Grupy na własnym stosie (bez
  rekurencji, najwyżej 1024 poziomy).
- **epub** (`epub_reader.dart`, `xhtml_reader.dart`): `container.xml`, OPF, kolejność ze
  `spine` (także `linear="no"` na swoim miejscu), spis treści z `nav` (epub 3) albo NCX (epub 2),
  okładka (bez podwójnego pokazania), linki wewnętrzne między rozdziałami i do kotwic, obrazy
  z opisem `alt`. XHTML zamieniany na model (akapity, nagłówki, listy, tabele, `pre`, `br`,
  `hr` jako podział, `dir`/`rtl`, ok. 170 encji HTML, MathML jako tekst z uwagą), elementy
  `hidden`/`display:none` pominięte. Z arkuszy CSS w archiwum (do 32 plików po 1 MB) biorę
  tylko reguły klas `.klasa`/`znacznik.klasa` i atrybut `style`: pogrubienie, kursywę,
  podkreślenie, przekreślenie, indeksy i `display: none`; kolory, czcionki i układ pomijam,
  `@media`/`@import` też. Akapit, do którego prowadzi pozycja spisu treści i który ma jej
  tytuł, staje się nagłówkiem jej poziomu (LibreOffice zapisuje w epub nagłówki jako zwykłe
  akapity z klasą od wielkości czcionki). Skrypty i zasoby z sieci nie są czytane.
  `encryption.xml` z czymś innym niż zaciemnione kroje (IDPF, Adobe): komunikat o DRM.

### Widok (`document_preview.dart`, `document_blocks.dart`)

- Treść o czytelnej szerokości (720 punktów motywu × powiększenie) wyśrodkowana na dużym oknie.
- Powiększanie tekstu od 50% do 300%: przyciski na pasku i Ctrl + `=`/`+`/`-`/`0`.
- Spis treści z nagłówków (albo z `nav`/NCX w epub): przy szerokim oknie obok treści, przy
  wąskim nad nią; Esc zamyka panel, wybór przewija do nagłówka.
- Szukanie jak w podglądzie tekstu i tabel: Ctrl+F, Enter i F3 (z Shiftem wstecz), licznik
  „N z M” albo „Brak trafień” w regionie na żywo z `container: true`, przyciski przed
  licznikiem, więc ich położenie nie zależy od jego długości. Trafienie w dalszej części
  dokumentu: skok do bloku bez znajomości wysokości poprzednich (dwie listy wokół kotwicy
  `center`), potem dokładne pokazanie miejsca w akapicie. Po zmianie wysokości widoku
  (klawiatura ekranowa) bieżące trafienie wraca na ekran (test z `viewInsets`).
- Zaznaczanie myszą i dotykiem przez kilka akapitów i Ctrl+C: akapity rozdzielone nową linią,
  komórki tabeli tabulatorem; znaczniki list nie trafiają do zaznaczenia. „Kopiuj cały tekst”
  (do 8 mln znaków) ze znacznikami list, tabelami i przypisami.
- Szeroka tabela przewija się w poziomie z paskiem; wąska wypełnia szerokość tekstu.
- Kolory i czcionki z pliku są pomijane; wszystko z motywu (5 motywów w goldenach).
- Obrazy dekodowane do szerokości wyświetlania (`ResizeImage`, piksele × gęstość ekranu, nie
  więcej niż obraz), limit 50 mln pikseli na obraz; po zamknięciu podglądu usuwane z pamięci
  podręcznej obrazów (test).
- Linki: zewnętrzne (`http`, `https`, `mailto`) idą przez `content.onLink` (to samo ostrzeżenie
  co w wiadomościach), wewnętrzne (`#zakładka`, przypisy) przewijają treść. Link jest osobnym
  elementem fokusu (Tab, Enter/Spacja) i ma semantykę linku.
- Klawiatura: strzałki, PageUp/PageDown, Spacja, Home/End w treści (End stawia koniec
  dokumentu przy dolnej krawędzi); Esc zamyka podgląd.
- Dostępność: nagłówki z `Semantics(header: true)`, obraz z opisem z pliku, tabela z etykietą
  „Tabela: wiersze N, kolumny M”, komunikaty w regionach na żywo; skala tekstu 2 i okno 320
  bez przepełnień (test); akapit od prawej do lewej z pliku (`w:bidi`, `writing-mode`, `dir`)
  albo z pierwszego silnego znaku.
- Prywatność: nic z pliku nie jest pobierane. Obrazy zewnętrzne (relacje `TargetMode="External"`,
  `INCLUDEPICTURE`, `xlink:href` z adresem, `<img src="http…">` w epub) pokazują ramkę
  z adresem i „nie jest pobierany”, jak podgląd Markdown. Szablony dokumentu (`attachedTemplate`)
  nie są czytane.

### Pliki trudne i limity

| przypadek | zachowanie |
|---|---|
| plik ucięty, losowe bajty | „Tego dokumentu nie da się odczytać: może być uszkodzony” (albo treść do miejsca uszkodzenia z uwagą o obcięciu, gdy coś już przeczytano) |
| plik z hasłem (OLE `EncryptedPackage`), odt z `encryption-data` | komunikat o haśle |
| stary `.doc` pod nazwą `.docx` (OLE `WordDocument`) | komunikat o starym formacie i „Otwórz w innej aplikacji” |
| epub z DRM | komunikat o DRM |
| bomba zip | rozpakowanie liczone w trakcie: 512 MB (web 128 MB) na plik, 16 MB na część XML czytaną w całości; bez treści: „za duży”, z treścią: obcięcie z uwagą |
| bomba zip w obrazie | obraz ponad 32 MB po rozpakowaniu: ramka „Obraz jest za duży”, reszta dokumentu się czyta |
| tabela z milionem komórek | 400 000 komórek (web 100 000), dalej obcięcie z uwagą |
| lista na 1000 poziomów | poziomy ponad 16 liczone jako 16, bez rekurencji |
| 2000 stron | rysowane tylko widoczne bloki (test: mniej niż 200 akapitów w drzewie przy 60 000), End na koniec |
| limity ogólne | 1 mln bloków (web 300 000), 96 mln znaków (web 24 mln), 2000 obrazów, 192 MB obrazów (web 48 MB), plik do 64 MB (web 16 MB) |

## 2. Sprawdzenie poprawności z LibreOffice

LibreOffice 26.2 z osobnym profilem (`-env:UserInstallation` w katalogu tymczasowym), pliki w
katalogu tymczasowym, po próbie usunięte.

**Próbka 1** (skrypt: HTML z tytułem, 12 rozdziałami, 72 akapitami losowego polskiego tekstu
z diakrytykami, listami numerowanymi z zagnieżdżonymi wypunktowaniami, 12 tabelami ze scaloną
komórką, wyróżnieniami, indeksami, linkiem i akapitem po hebrajsku). LibreOffice zapisał z niej
odt, docx, rtf i epub, a pandoc dodatkowo docx, odt i epub. Tekst z moich czytników
(`documentPlainText`) porównany słowo po słowie (bez znaczników list) z eksportem txt
LibreOffice:

| plik | słowa (moje / LibreOffice) | zgodność | odczyt |
|---|---|---|---|
| odt (LibreOffice) | 3169 / 3169 | 100% | 6 ms |
| docx (LibreOffice) | 3169 / 3169 | 100% | 7 ms |
| rtf (LibreOffice, 157 KB) | 3169 / 3169 | 100% | 16 ms |
| epub (LibreOffice), wobec txt z odt | 3169 / 3169 | 100% | 6 ms |
| odt (pandoc) | 3171 / 3171 | 100% | 41 ms |
| docx (pandoc), wobec txt z odt pandoca | 3171 / 3171 | 100% | 47 ms |
| epub (pandoc), wobec txt z odt pandoca | 3171 / 3171 | 100% | 18 ms |

(Czasy z `flutter test`, JIT, pierwsze pliki zawierają rozgrzewanie.)

**Próbka 2** (ręcznie napisany FODT: przypis dolny i końcowy, zmiana śledzona z usunięciem i
wstawieniem, lista trzypoziomowa 1./a)/i., obraz PNG z opisem, pole tekstowe, tabela ze
scaleniem poziomym i pionowym, link, zakładka), zapisana przez LibreOffice jako odt, docx, rtf
i epub. We wszystkich czterech treść i znaczniki list („1.”, „a)”, „i.”, „ii.”, „2.”) zgadzają
się z txt LibreOffice. Różnice są zamierzone: usunięty fragment pomijam (LibreOffice go
eksportuje), dokładam opis obrazu, tekst pola tekstowego i przypisy na końcu. W epub od
LibreOffice opisem obrazu jest ścieżka pliku, bo tak LibreOffice wypełnia `alt`.

Eksport txt LibreOffice dla docx z pandoca zawiesił się i pisał ogromny plik tymczasowy; proces
zakończył się po przekroczeniu limitu czasu, plik usunąłem. Ten jeden plik porównałem z txt z
odt pandoca (ta sama treść).

## 3. Pomiary

`flutter test` (JIT, odczyt w wątku testu) na komputerze deweloperskim:

| plik | odczyt |
|---|---|
| docx, tabela 640 × 640 = 409 600 komórek (obcięta do 400 000) | 447 ms |
| docx, 60 000 akapitów (ok. 2000 stron) | 179 ms |
| rtf ok. 6 MB tekstu | ok. 120 ms |
| docx z bombą zip (1 GB po rozpakowaniu) | zatrzymanie na limicie, komunikat |

Próba na żywo: część 4.

## 4. Próba na żywo

Linux, wydanie, własny Xvfb (1280×800), szyna z `linux_session_bus.conf`
(`test/helpers/linux_live_session.sh`, z mostem dostępności), odizolowane HOME i XDG. Na
serwerze testowym jednorazowe konta i pokój (`rc_fixture.py`), do pokoju wysłane pliki
wygenerowane skryptem i LibreOffice (osobny profil). Część prób zrobił pomocniczy agent (dokumenty
bogate, spis, szukanie, powiększenie, drzewo dostępności), resztę ja po jego przerwaniu.

| plik | wynik |
|---|---|
| `rich.docx`, `rich.odt`, `rich.rtf` (LibreOffice: nagłówki 3 poziomów, 12 rozdziałów, wyróżnienia, link, przypis, obraz PNG, listy, tabela, hebrajski) | treść z nagłówkami, wyróżnieniami, linkiem, odwołaniem do przypisu, obrazem i akapitem od prawej; spis treści obok treści; Ctrl+F „kotwica”: „2 z 72” z trafieniem na ekranie; drzewo AT-SPI: nagłówki jako `heading`, linki jako `link`, obraz jako `image` |
| `rich.epub` (LibreOffice) | przed poprawką bez nagłówków i wyróżnień (same klasy CSS); po poprawce tytuł i rozdziały jako nagłówki, pogrubienie i kursywa widoczne |
| `big.docx`, 60 000 akapitów (ok. 2000 stron) | treść po niecałych 3 s od kliknięcia karty (z pobraniem); End: ostatni akapit; szukanie „Akapit 1234”: „1 z 1”, trafienie na ekranie |
| `cells.docx`, 1 000 000 komórek | po ok. 2 s początek tabeli i uwaga „Dokument jest za duży: widać tylko jego początek” |
| `bomb.docx` (ok. 1 GB tekstu po rozpakowaniu, 2,7 MB) | początek treści i ta sama uwaga; szczyt RSS +140 MB |
| `deep.odt`, lista na 1000 poziomów | wcięcia rosną do 8. poziomu, dalej równo; bez zacięcia |
| `tracked.docx` | wstawiony tekst widoczny, usunięty pominięty, uwaga o zmianach |
| `external.docx` (obraz z `http://192.0.2.1/x.png`) | ramka z adresem „(nie jest pobierany)” i uwaga; patrz „Sieć” |
| `truncated.docx`, `random.docx` | „Tego dokumentu nie da się odczytać…” |
| `old.docx` (prawdziwy `.doc` z LibreOffice) | „To stary format Worda (doc)…” |
| `password.docx` | agent zrobił go jako nagłówek OLE z losowymi bajtami (bez strumienia `EncryptedPackage`), więc słusznie wyszedł „stary format”; prawdziwy plik z hasłem sprawdza tylko test czytnika |

Błędy znalezione na żywo i poprawione (każdy z testem, który bez poprawki nie przechodzi):

1. **End przy krótkim ostatnim bloku** pokazywał ten blok u góry i pusty ekran pod nim (lista
   z kotwicą `center` nie przewija poniżej zera). Teraz koniec dokumentu stoi przy dolnej
   krawędzi. Test „2000 stron…” sprawdza położenie ostatniego akapitu i widoczność wcześniejszych.
2. **Epub z LibreOffice bez nagłówków i wyróżnień** (opis wyżej, część 1). Test „jak z
   LibreOffice: wyróżnienia z klas CSS, nagłówki z celów spisu treści”.
3. **Spacja na początku akapitu za obrazem** („ Obrazek PNG…”): akapity tracą zwykłe spacje na
   brzegach (twarda spacja zostaje jako treść). Testy rtf i docx (obraz w akapicie, przypis, pole
   tekstowe) mają poprawione oczekiwania.

### Pamięć (VmRSS procesu)

`big.docx`: przed pierwszym otwarciem 441 MB; otwarty 477–527 MB; po zamknięciu w 4 cyklach
(otwarcie, End, zamknięcie) 523, 492, 530, 528 MB; po 20 s bezczynności 528 MB. `cells.docx`:
otwarty 693 MB, po zamknięciu 547 MB. Przez cykle RSS nie rośnie; do stanu sprzed pierwszego
otwarcia nie wraca w całości (podobnie jak w raporcie PDF: sterta Darta i alokator zatrzymują
pamięć po pierwszym dużym dokumencie). Na stertę Darta i natywną tego nie rozkładałem.

### Sieć

Przez cały podgląd `external.docx` (100 odczytów `ss -tunap` co 0,2 s, filtr po PID) jedynym
adresem był `127.0.0.1:3000` (serwer testowy). Połączenie krótsze niż 0,2 s mogło umknąć.

### Uwagi z próby

- W pierwszym uruchomieniu (z mostem dostępności, w trakcie odczytów drzewa AT-SPI przez
  narzędzie agenta) aplikacja zakończyła się sygnałem SIGSEGV po ostrzeżeniach GTK
  `impl_GetExtents: assertion 'ATK_IS_COMPONENT (user_data)' failed`, zanim otwarto jakikolwiek
  dokument (pierwszy zrzut podglądu jest z następnego uruchomienia). Wygląda na most ATK silnika
  Fluttera, nie na podgląd; przyczyny nie szukałem. Kolejne dwa uruchomienia (kilkanaście
  dokumentów) bez błędów w logu.
- Karta pliku epub w pokoju ma ikonę spinacza zamiast ikony dokumentu (ikony kart są we
  wspólnym kodzie, którego nie zmieniałem).

Na koniec usunąłem konta i pokój (`rc_fixture.py cleanup`), zamknąłem aplikację, Xvfb i szynę
(`quit`), sprawdziłem, że żaden mój proces nie został, i usunąłem katalog tymczasowy ze
zrzutami i próbkami.

## 5. Decyzje

- Czytnika zip i skanera XML nie przeniosłem z `lib/src/preview/table/`: `document_zip.dart`
  je importuje i dokłada pamięć podręczną części i obrazów. Jedna poprawka w `table_zip.dart`
  (`stream()` cofa strumień `archive` na początek): bez niej drugi odczyt strumieniem tej
  samej skompresowanej części był pusty (odt czyta duży `content.xml` dwa razy: style, potem
  treść). Test: `test/preview/document/document_zip_test.dart`, bez poprawki nie przechodzi.
- Puste akapity są pomijane (dokumenty używają ich jako odstępów); podział strony to odstęp.
- Styl „Title” bez `outlineLvl` jest nagłówkiem 1. stopnia (w spisie treści też).
- Przypisy są zebrane na końcu pod nagłówkiem „Przypisy”; odwołanie w tekście jest linkiem do
  przypisu.
- Obrazów z sieci nie da się pokazać nawet na życzenie (brak przycisku „pokaż”): podgląd w ogóle
  nie używa sieci, a link do adresu jest tekstem do skopiowania.
- Linki w tekście są osobnymi elementami (`WidgetSpan` z fokusem), więc w zaznaczaniu liczą się
  jako całość; szukanie znajduje tekst także w linkach.
- Zaznaczenie przez bloki listy przewijanej: Flutter łączy elementy listy bez odstępu, więc
  każdy blok ma własną grupę zaznaczania, która dopisuje nową linię, gdy zaznaczenie sięga
  dalszego bloku.
- Twarda spacja na brzegu akapitu zostaje (to treść, np. w epub z LibreOffice), zwykłe spacje
  są obcinane.
- Bez gestu szczypania do powiększania: powiększanie przyciskami i skrótami, jak w podglądzie
  tekstu.
- RTF: para bajtów w stronach kodowych CJK (932, 936, 949, 950) daje znak zastępczy U+FFFD
  zamiast tablic dekodowania (to dużo danych w aplikacji); `fcharset` 0 i 1 używa `\ansicpg`.
- ODT: `display-levels` składa numer z formatów każdego poziomu (np. „2.a.1.”), jak LibreOffice.
- Nie zmieniałem `docs/BACKLOG.md` (MED-16 odhacza prowadzący).

## 6. Testy

- `test/preview/document/docx_reader_test.dart` (15): style i nagłówki, numeracja, tabele ze
  scaleniami, obrazy, linki i pola, przypisy, pola tekstowe, zmiany śledzone, OMML, tabulatory,
  kierunek, tytuł, makra; pliki trudne: OLE z hasłem i stary doc, losowe, ucięte, RTF jako docx,
  bomba zip (bez treści i z treścią), bomba w obrazie, 409 600 komórek, 60 000 akapitów, oddawanie
  sterowania w krokach.
- `test/preview/document/odt_reader_test.dart` (10), `rtf_reader_test.dart` (40),
  `epub_reader_test.dart` (27), `document_zip_test.dart` (2).
- `test/preview/document/document_preview_test.dart` (17): treść i uwagi, Esc, komunikaty
  problemów, spis treści, linki wewnętrzne i zewnętrzne, link z klawiatury, szukanie (licznik,
  Enter, F3, położenie przycisków), klawiatura ekranowa (`viewInsets`), powiększanie, kopiowanie
  całości i zaznaczenia przez akapity, tabela szeroka i wąska, obraz zdekodowany do szerokości i
  zwolniony po zamknięciu, 320 px przy skali 2, od prawej do lewej, 2000 stron, przypisy, odczyt
  w kawałkach (web).
- `test/preview/document_golden_test.dart`: 10 goldenów (5 motywów × komputer i dotyk) w
  `test/preview/goldens/document/`, obejrzane (docx z tytułem, listą, tabelą, przypisem i uwagą o
  zmianach; odt ze spisem treści i obrazem z sieci).

Wyniki (na końcowym stanie gałęzi): `tool/check.sh --golden`: wszystkie kroki OK (format, analyze, testy 7 pakietów);
`test/architektura` i `test/l10n` przechodzą; `flutter build linux --release`,
`flutter build web --release` i `tool/build.sh apk-release` (58 MB) się budują.

## 7. Czego nie zrobiłem albo nie sprawdziłem

- RTF: brak tablic dekodowania stron kodowych CJK (znak zastępczy), numery list tylko z
  `\listtext`/`\pntext` (bez liczenia z `\listtable`), bez nagłówków i stopek, komentarzy i
  wzorów.
- docx: bez nagłówków i stopek stron, komentarzy, `altChunk`, osadzonych obiektów OLE (wykresy);
  obrazy WMF/EMF/TIFF tylko ramką z nazwą formatu (dekoder Fluttera ich nie obsługuje).
- epub: z CSS tylko wyróżnienia i ukrycie z klas (bez `text-align`, selektorów potomków,
  dziedziczenia przez `@import`); pliki SVG nie są rysowane (ramka
  z nazwą formatu), z `<svg>` w treści pokazuję tylko obraz rastrowy z `<image>`, bez tekstu SVG.
- odt: płaski `.fodt` nie jest rozpoznawany (otwiera się jak dotąd w innej aplikacji).
- Czytnik ekranu: sprawdzone drzewo semantyki w testach, nie TalkBack/NVDA/Orca.
- Pomiary czasu z `flutter test` na komputerze, nie na telefonie. Na web duży dokument czyta się
  w kawałkach w wątku interfejsu (dłużej, ale bez zamrożenia).
