# f55 próba STEP: raport

Zakres: pozycja MED-21. To próba przed decyzją, a nie gotowa funkcja. Celem było zebranie
pomiarów, na podstawie których właściciel wybierze jeden z wariantów: nic, tylko pliki
z gotową siatką (AP242), własny czytnik prostych brył albo silnik OpenCASCADE. Prototyp jest
w `lib/src/preview/model/step/` i **nie jest zarejestrowany** w `preview_formats.dart`.
Pomiary robi `tool/step_probe.dart`.

Pliki próbne leżą w katalogach systemowych komputera: 7291 modeli z biblioteki KiCada i 2 przykłady
OpenCASCADE, razem 3432 MB. Mają własne licencje, więc żaden nie trafił do repozytorium.
Testy w repozytorium używają tylko małych plików z generatora
`test/preview/model/step/step_samples.dart`.

**Wzorzec.** Na komputerze był FreeCAD 1.1.4 (snap) z OpenCASCADE. Liczył dla każdego pliku objętość, pole powierzchni i
gabaryty (`Part.read`, `Volume`, `Area`, `optimalBoundingBox`) oraz zamkniętość powłok. Snap czyta
tylko z własnego katalogu, więc kopie próbek leżały tam na czas pomiarów, a potem je usunąłem.
FreeCAD posłużył wyłącznie jako zewnętrzny przyrząd. Niczego z niego nie kopiowałem i niczego nie
instalowałem.

## 1. Co jest w plikach

Liczby pochodzą z dwóch niezależnych przebiegów: wyrażeń regularnych w Pythonie i czytnika z punktu 2.
Dla sprawdzanych typów oba przebiegi dają w każdym pliku te same liczby.

| | plików | udział |
|---|---|---|
| AP214 (`AUTOMOTIVE_DESIGN`) | 7261 | 99,6% |
| AP242 | 27 | 0,4% |
| AP203 (`CONFIG_CONTROL_DESIGN`) | 5 | 0,1% |
| **gotowa siatka** (`TESSELLATED_SOLID/SHELL`, `TRIANGULATED_FACE`, `COMPLEX_TRIANGULATED_FACE`, `(COMPLEX_)TRIANGULATED_SURFACE_SET`, `COORDINATES_LIST`), też `FACETED_BREP` | **0** | 0% |
| złożenia (`NEXT_ASSEMBLY_USAGE_OCCURRENCE`) | 390 | 5,3% |
| kolory (`COLOUR_RGB`) | 7289 | 99,9% |
| jednostki przeliczane (`CONVERSION_BASED_UNIT`) | 9 | 0,1% |

Pozostałe cechy zbioru:
- **Rozmiary plików.** Mediana to 236 KB, 90. percentyl 1,26 MB, a największe pliki mają 8,9, 9,0 i 25,2 MB.
- **Pliki AP242 też nie mają siatki.** Wszystkie 27 opisują bryły B-rep.
- **Pochodzenie.** Co najmniej 3863 pliki zapisał OpenCASCADE (pole preprocesora w `FILE_NAME`), a 3388 ma to pole puste.
  Z innych programów CAD (Creo, SolidWorks, Spatial, ST-Developer, ASCON) jest ok. 30 plików.
  **Zbiór jest więc najłatwiejszym możliwym przypadkiem dla własnego czytnika.**

Powierzchnie i krzywe (odsetek plików, w których występują):

| powierzchnia | plików | | krzywa | plików |
|---|---|---|---|---|
| `PLANE` | 100% | | `LINE` | 100% |
| `CYLINDRICAL_SURFACE` | 87,1% | | `CIRCLE` | 87,5% |
| `TOROIDAL_SURFACE` | 18,2% | | `ELLIPSE` | 4,0% |
| `B_SPLINE_SURFACE(_WITH_KNOTS)` | 14,0% (w tym wymierne 4,5%) | | `B_SPLINE_CURVE(_WITH_KNOTS)` | 25,0% (wymierne 3,1%) |
| `SPHERICAL_SURFACE` | 13,3% | | `HYPERBOLA` / `PARABOLA` | 0,2% / 0,01% |
| `CONICAL_SURFACE` | 7,7% | | `SURFACE_CURVE` / `SEAM_CURVE` / `PCURVE` | 0,9% / 0,5% / 0,9% |
| `SURFACE_OF_REVOLUTION` | 7,3% | | `TRIMMED_CURVE`, `COMPOSITE_CURVE` | 0,03% |
| `SURFACE_OF_LINEAR_EXTRUSION` | 1,5% | | `OFFSET_CURVE_3D`, `BEZIER_CURVE`, `POLYLINE` | 0 |
| `OFFSET_SURFACE`, `BEZIER_SURFACE`, `RECTANGULAR_TRIMMED_SURFACE` | 0 | | | |

- **Same proste powierzchnie** (płaszczyzna, walec, stożek, kula, torus): **5833 plików
  (80,0%)**. Bez torusa: 4988 (68,4%). Same płaszczyzny: 863 (11,8%). Proste powierzchnie
  i tylko odcinki, okręgi i elipsy: 5367 (73,6%).
- **Udział wśród wszystkich ścian:** płaszczyzny 87,8%, walce 9,4%, B-splajny 1,1%, kule 0,8%,
  torusy 0,5%, stożki 0,3%, powierzchnie obrotowe i wyciągane razem 0,2%.
- **Brak `PCURVE`.** Prawie żaden plik nie zapisuje krzywych w parametrach powierzchni. Własny
  czytnik musi więc sam rzutować krawędzie na powierzchnię. Przy płaszczyźnie, walcu, stożku, kuli
  i torusie jest to proste, a przy B-splajnach wymaga odwracania (metoda Newtona).

## 2. Czytnik składni (ISO 10303-21)

Czytnik jest w pliku `step_parser.dart` i działa w dwóch krokach.
1. **Indeks.** Jeden przebieg po bajtach, kawałkami z postępem co 1 MB, zapisuje numer, początek i koniec
   każdego rekordu (`Int32List` i własna tablica mieszająca, ok. 28 B na encję).
2. **Rozbiór na żądanie.** Encja jest rozbierana dopiero wtedy, gdy ktoś jej potrzebuje
   (`StepFile.entity`). Lista samych liczb trafia do `Float64List`, a lista wierszy liczb
   (współrzędne, trójkąty) do jednej płaskiej tablicy (`StepRows`).

Bajty pliku są w pamięci, bo podgląd i tak trzyma tam cały plik. Czytnik nie przyjmuje danych
kawałkami z sieci. W tym sensie nie jest strumieniowy, ale nie buduje też drzewa całego pliku.

Odporność (każdy punkt ma test w `test/preview/model/step/step_parser_test.dart`):
- **Plik obcięty.** Uznaję za obcięty plik bez `END-ISO-10303-21;`, plik z niedokończonym rekordem
  i plik z niedomkniętym napisem. Indeks kończy się na ostatnim pełnym rekordzie i ustawia
  `truncated`.
- **Uszkodzone rekordy.** Rekord, którego nie da się rozebrać, i powtórzony numer liczą się w
  `malformed`. Reszta pliku czyta się normalnie.
- **Cykle odwołań.** Czytnik składni nie idzie za odwołaniami. Przejście po złożeniach ma
  ścieżkę odwiedzonych i limit głębokości 64. Cykl daje osobny błąd (`componentCycle`), tak samo
  jak w 3MF.
- **Głębokie zagnieżdżenie.** Powyżej 64 poziomów rekord jest uszkodzony. Test sprawdza 100 000
  nawiasów i nie ma przepełnienia stosu.
- **Ogromne listy.** Lista 200 000 punktów trafia do jednej tablicy 600 000 liczb.
- **Napisy:**
  - `''` daje apostrof, a `\\` ukośnik;
  - `\X\hh` to znak Latin-1;
  - `\X2\…\X0\` to UTF-16, z parami zastępczymi;
  - `\X4\…\X0\` to punkty kodowe;
  - `\S\c` ze stroną `\PA\`…`\PI\` obsługuje ISO 8859-1, -2, -5, -7 i -9 (tablice z `dxf_codepages.g.dart`);
  - końce wierszy w napisie są pomijane;
  - surowe bajty powyżej 127 czytam jako UTF-8, a gdy to nie UTF-8, jako Latin-1;
  - zła dyrektywa daje znak zastępczy U+FFFD.
- **Liczby.**
  - Do 15 cyfr i wykładnika ±22 liczę szybką ścieżką, która daje dokładnie zaokrąglony wynik.
  - Dłuższe liczby przechodzą przez `double.parse`.
  - `1.E3` też jest liczbą.
  - W liście mieszanej (`B_SPLINE_CURVE(13,(#1,…),…)`) liczby całkowite zostają typu `int`. Ten
    błąd wyszedł na plikach KiCada, gdzie stopień B-splajnu zamieniał się na `double`.

**Pomiary** (`step_probe parse`, AOT, jeden wątek):

| plik | MB | encji | indeks | rozbiór wszystkich | wszystkie naraz w pamięci | RSS indeksu | RSS przy wszystkich encjach | maks. RSS procesu |
|---|---|---|---|---|---|---|---|---|
| największy (moduł z radiatorem) | 25,2 | 340 425 | 98 ms | 295 ms | 751 ms | +9 MB (tablice 10,5 MB) | +159 MB | 191 MB |
| złącze 2×40 | 9,0 | 195 239 | 29 ms | 67 ms | 240 ms | +9 MB | — | 228 MB¹ |
| złącze 10×40 | 8,9 | 159 093 | 35 ms | 60 ms | 214 ms | — | — | 228 MB¹ |

¹ Te trzy pliki szły w jednym procesie, więc maks. RSS dotyczy całego procesu.

**Cały zbiór** (7293 pliki, 3432 MB, 4 procesy):
- indeks: 18,8 s CPU, ok. 180 MB/s;
- indeks z rozbiorem każdej encji: 45 s CPU, ok. 76 MB/s;
- 0 błędów, 0 rekordów uszkodzonych, 0 plików obciętych.

Gdy wszystkie encje są w pamięci, każda zajmuje ok. 470 B (obiekty Darta). W prototypie siatkowania
pamięć podręczna trzyma każdą encję, której użył. Wersja docelowa powinna ją opróżniać po każdej
bryle.

## 3. Siatka gotowa (AP242)

Czytnik jest w `step_tessellated.dart`, a struktura modelu w `step_scene.dart`. Prototyp czyta:
- **Elementy siatki:**
  - `TESSELLATED_SOLID` i `TESSELLATED_SHELL`;
  - `TRIANGULATED_FACE` i `TRIANGULATED_SURFACE_SET` (trójkąty);
  - `COMPLEX_TRIANGULATED_FACE` i `COMPLEX_TRIANGULATED_SURFACE_SET`: pasy (co drugi trójkąt
    odwrócony) i wachlarze;
  - `pnindex` (pusty oznacza punkty listy wprost) i `COORDINATES_LIST`.
  - Punkty listy dodaję raz na bryłę, a ściany je współdzielą.
- **Jednostki:**
  - z `GLOBAL_UNIT_ASSIGNED_CONTEXT`: SI z przedrostkiem oraz `CONVERSION_BASED_UNIT` (np. cal);
  - jednostka znana modelowi (µm, mm, cm, m, in, ft) trafia do opisu wymiarów, a każda inna jest przeliczana na mm;
  - składnik złożenia w innej jednostce niż model dostaje skalę.
- **Złożenia:**
  - reprezentacje połączone `SHAPE_REPRESENTATION_RELATIONSHIP` bez przekształcenia tworzą jedną
    część;
  - części łączą relacje z `REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION`
    (`ITEM_DEFINED_TRANSFORMATION` albo operator kartezjański) oraz `MAPPED_ITEM`;
  - kierunek (która reprezentacja jest składnikiem) biorę z `NEXT_ASSEMBLY_USAGE_OCCURRENCE`
    przez `CONTEXT_DEPENDENT_SHAPE_REPRESENTATION`, a bez nich składnikiem jest rep_1;
  - odbicie lustrzane odwraca kolejność wierzchołków;
  - wystąpień jest najwyżej 65 536.
- **Kolory:** `STYLED_ITEM` → … → `COLOUR_RGB` albo `DRAUGHTING_PRE_DEFINED_COLOUR`, tylko style
  powierzchni (style krzywych pomijam). Kolor ściany ma pierwszeństwo przed kolorem bryły. Model
  przyjmuje kolory ścian (`faceColors`), więc kolory działają.

Testy (`step_reader_test.dart`): sześcian w trzech zapisach, jednostki (cal, metr, decymetr → mm),
złożenie z dwoma wystąpieniami (jedno odwrócone i skierowane przez NAUO, obrót o 90°), odbicie
przez `MAPPED_ITEM` ze skalą −1, cykl złożenia, plik obcięty i plik, który nie jest STEP-em. Objętość
i gabaryty porównuję z wartościami z generatora.

**Ograniczenie:** w całym zbiorze próbnym nie ma ani jednego pliku z gotową siatką. Czytnik jest
więc sprawdzony tylko na własnych plikach, a nie na eksporcie z prawdziwego programu CAD.

## 4. Własne siatkowanie prostych brył

Kod jest w `step_brep.dart` i `step_triangulate.dart`. Każda ściana przechodzi przez cztery kroki.
1. **Krawędzie.** Liczę je raz na `EDGE_CURVE`: odcinek, okrąg, elipsa, B-splajn (także wymierny,
   metodą de Boora, parametry końców z rzutu na krzywą), łamana, a także `SURFACE_CURVE`,
   `SEAM_CURVE` i `TRIMMED_CURVE` (z krzywej bazowej). Sąsiednie ściany dostają te same punkty,
   więc siatka jest szczelna, jeśli udadzą się wszystkie ściany.
2. **Parametry (u, v) powierzchni.** Kąt jest mnożony przez promień, żeby obie osie miały podobną
   skalę. Kolejny punkt pętli rozwijam do najbliższego okresu. Biegun kuli i wierzchołek stożka
   dostają dwie kopie, a przesunięcie o okres za biegunem wybieram tak, żeby pętla się zamknęła. Dwie
   pętle owinięte dookoła (pas walca bez szwu) łączę cięciem. Otwory przesuwam o okres do zakresu
   brzegu zewnętrznego.
3. **Trójkąty.** Otwory dołączam mostem do najbliższego wierzchołka, który go widzi, a potem obcinam
   uszy.
4. **Zagęszczanie.** Zamieniam przekątne do trójkątowania Delaunaya w (u, v), z nienaruszonym
   brzegiem. Potem w rundach dzielę krawędzie wewnętrzne od najdłuższej, gdy cięciwa odstaje od
   powierzchni o więcej niż tolerancja albo krawędź obejmuje za duży kąt (liczony na rzeczywistym
   promieniu w danym miejscu). Krawędzi brzegowych nie dzielę.

Prototyp nie obsługuje powierzchni B-spline, obrotowych, wyciąganych ani ofsetowych. Takie ściany
pomija i liczy w statystyce.

**Kryterium poprawności.** Plik jest poprawny, gdy spełnia cztery warunki:
- wszystkie ściany są podzielone;
- każda bryła jest szczelna (każda krawędź ma dokładnie dwa trójkąty w przeciwnych kierunkach),
  sprawdzane osobno dla każdego wystąpienia;
- objętość i pole różnią się od wzorca o najwyżej 1%;
- gabaryty różnią się o najwyżej 1% przekątnej.

Pomiar szedł z dokładną tolerancją (5°, cięciwa 1·10⁻⁴ przekątnej), żeby błąd przybliżenia nie
zasłaniał błędów algorytmu. Wyniki przy domyślnej tolerancji są niżej.

**Próba równomierna** (300 losowych modeli KiCada, `random.seed(2026)`):

| wynik | plików | udział |
|---|---|---|
| **poprawny** | **229** | **76,3%** |
| powierzchnie spoza prototypu (pominięte ściany) | 54 | 18,0% |
| nieszczelny | 12 | 4,0% |
| szczelny, ale pole albo objętość poza 1% | 5 | 1,7% |

Z 246 plików bez nieobsługiwanych powierzchni poprawnych jest 229, czyli 93,1%. W tych 246
różnice względem wzorca wynoszą:
- objętość: mediana 1,6·10⁻⁵, 90. percentyl 2,7·10⁻⁴;
- pole: mediana 2,1·10⁻⁵, 90. percentyl 2,2·10⁻⁴;
- gabaryty: mediana 1·10⁻⁸ przekątnej.

Wcześniejsza próba 300 plików (`shuf` z ustalonym źródłem losowości) okazała się nierówna. Miała
tylko 68% plików z samymi prostymi powierzchniami przy 80% w całym zbiorze. Wynik: 194 poprawne
(64,7%), 95 z powierzchniami spoza prototypu, 7 nieszczelnych i 4 poza 1%. Razem 600 plików:
**423 poprawne (70,5%)**.

**Domyślna tolerancja** (15°, cięciwa 5·10⁻⁴ przekątnej), próba równomierna:
- poprawnych 231 (kryterium 1% jest tu luźniejsze od błędu przybliżenia), objętość: mediana
  1,3·10⁻⁴, 90. percentyl 1,8·10⁻³.
- Czas całego odczytu (indeks, struktura, siatka, AOT, jeden wątek) dla 246 obsługiwanych plików:
  mediana 14 ms, 90. percentyl 115 ms, 99. percentyl 1,7 s, maks. 15 s (BGA-1295: 1295 kul, 1,86 mln
  trójkątów).
- Trójkątów: mediana 2035, 90. percentyl 24 678.
- Największe pliki:
  - 25 MB: 8,9 s, RSS 356 MB, 941 tys. trójkątów. Siatka jest nieszczelna, bo pominąłem 1030
    ścian B-spline, a 910 kul bez szwu się nie udało.
  - 9,0 MB: 0,6 s, 119 MB.
  - 8,9 MB: **przekroczył 300 s**. Ściany walców z dziesiątkami tysięcy punktów brzegu
    trafiają w rundy zagęszczania, a każda runda przegląda wszystkie krawędzie.

**Co nie wychodzi** (przykłady z próby):
- Powierzchnie spoza prototypu (pliki z próby równomiernej, w których występują):
  - `SURFACE_OF_REVOLUTION` – kondensatory osiowe i radialne, TO-46/TO-52;
  - `B_SPLINE_SURFACE` – zagięcia nóżek SOIC, TSSOP, SSOP;
  - wymierne B-spline (`BOUNDED_SURFACE` w statystyce) – obudowy elektrolitów.
- Kule o złożonym brzegu (C_Disc, RV_Disc): pole większe o 5–22%, a bryła szczelna. Wybór
  przesunięcia za biegunem daje wielokąt, który zakrywa część kuli dwa razy.
- BM4B/BM6B-SRSS: pole się zgadza, a objętość nie (46–49%). Jedna bryła jest odwrócona albo jej
  ściany są zorientowane niespójnie. Przyczyny nie ustaliłem.
- Złącza Phoenix z kołnierzem gwintowanym: 16–22 otwartych krawędzi na 320 tys. trójkątów.
- Czapy kul bez szwu (pętla owinięta dookoła bieguna): nieobsługiwane.
- Złożoność: obcinanie uszu ma koszt O(n²), a rundy zagęszczania przeglądają wszystkie krawędzie
  ściany. Duże ściany wymagałyby indeksu przestrzennego albo trójkątowania Delaunaya
  z ograniczeniami.

**Co poprawiłem po drodze i usunąłem z gałęzi** (stany pośrednie, opisane tu zamiast w kodzie):
- **Zagęszczanie, które dzieliło zawsze najnowszą krawędź.** Na wachlarzu z jednego wierzchołka
  nigdy się nie kończyło: kolejne punkty zbiegały do jednego miejsca, a każda ściana zjadała
  budżet 20 tys. punktów. Zastąpiłem je rundami od najdłuższej krawędzi i zamianami Delaunaya. Pole
  ściany torusa spadło z +28% do +0,5%, a czas pliku z 1,8 s do 0,06 s.
- **Mosty Eberly'ego (promień w prawo i wierzchołek widoczny).** Przy otworach w jednej kolumnie,
  o tym samym skrajnym x, mosty się krzyżowały. Wychodziły trójkąty nakładające się (pole ściany
  +123%). Zastąpiłem je najbliższym wierzchołkiem z odcinkiem nieprzecinającym żadnej krawędzi.
- **Kąt w u przy biegunie liczony na promieniu bazowym.** Podział przy biegunie się nie kończył
  i dawał tysiące prawie identycznych punktów. Teraz kąt liczę na promieniu w danym miejscu.
- **Płaszczyzny bez zamian przekątnych.** Trójkąty o zerowym polu z punktów współliniowych znikały
  w `MeshBuilder` i siatka była nieszczelna. Teraz płaszczyzny też przechodzą zamiany.
- Haki diagnostyczne (wydruki (u, v) i rund) usunąłem.

Kolejne poprawki podnosiły wynik pierwszej, nierównej próby tak: 143 → 162 → 194 poprawnych
na 300.

**Ocena: siatkowanie jest realne, a nie jest ślepą uliczką.** Na prostych powierzchniach 93%
plików wychodzi dokładnie. Czytnik produkcyjny wymaga jednak trzech rzeczy.
1. Powierzchnie B-spline (14% plików, a w plikach z innych programów CAD pewnie znacznie więcej),
   obrotowe i wyciągane.
2. Odporne trójkątowanie w (u, v) z indeksem przestrzennym, zamiast obcinania uszu i rund
   zagęszczania.
3. Próby na plikach z innych programów CAD niż OpenCASCADE. Tych na komputerze nie było.

## 5. OpenCASCADE (OCCT)

Niczego nie dodałem do projektu ani nie pobrałem kodu.

**Zmierzone w systemie.** Debian, OCCT 7.9.2, x86-64, biblioteki już bez symboli:
- STEP przez `libTKDESTEP` ciągnie według `ldd` 22 inne biblioteki TK, razem 23 pliki:
  **42,6 MB**, po `gzip -9` 16,2 MB, po `xz -9` 11,7 MB.
  - Wśród nich są biblioteki wizualizacji: `TKV3d`, `TKService`, `TKHLR`, `TKVCAF`.
  - Z systemu dochodzą `libfreetype`, `libfontconfig`, `libX11`, `libtbb` i `libpng`.
  - Największe: `TKDESTEP` 7,6 MB, `TKGeomAlgo` 5,1 MB, `TKGeomBase` 5,0 MB, `TKV3d` 3,0 MB,
    `TKTopAlgo` 2,6 MB.
- Samo jądro z siatkowaniem (`TKernel` … `TKMesh`, 10 bibliotek, bez STEP): 22,5 MB.
- Wzorzec z FreeCAD (OCCT) czytał i liczył właściwości pliku w medianie 0,18 s, 90. percentyl 1,05 s.
  To nie jest pomiar samego siatkowania.

**Z dokumentacji i źródeł** (stan na 2026-12-24, aktualne OCCT 8.0.2):
- **Licencja:** LGPL-2.1 z „Open CASCADE exception 1.0”
  ([OCCT_LGPL_EXCEPTION.txt](https://raw.githubusercontent.com/Open-Cascade-SAS/OCCT/master/OCCT_LGPL_EXCEPTION.txt)).
  - Wyjątek pozwala rozpowszechniać kod obiektowy zawierający materiał z nagłówków OCCT na
    dowolnych warunkach, pod warunkiem wyraźnej informacji, że program używa OCCT.
  - Nie zwalnia z reszty LGPL dla samej biblioteki.
  - Oficjalna dokumentacja ([overview, sekcja License](https://occt3d.com/dev/doc/overview/html/index.html))
    mówi wprost: przy linkowaniu statycznym albo dystrybucji przez App Store, Google Play i Windows
    Store „the application should be provided separately in a modifiable form, with all materials
    needed for the user to be able to run the application with a modified version of OCCT”.
    Wymaga też informacji widocznej dla użytkownika i udostępnienia źródeł OCCT.
- **Co to znaczy dla aplikacji na MIT** (opis, nie porada prawna):
  - Kod aplikacji jest jawny, więc wymóg „postaci modyfikowalnej” da się spełnić: źródła, instrukcja
    budowania z własnym OCCT, odnośnik do użytej wersji OCCT. Do tego tekst LGPL i informacja na
    ekranie „O programie”.
  - Przy linkowaniu dynamicznym (Android `.so`, Windows `.dll`, Linux, macOS) wystarcza podmiana
    biblioteki.
  - Na iOS biblioteka siedzi w podpisanej paczce, niezależnie od tego, czy jest statyczna, czy jest
    frameworkiem. Pozostaje to samo pytanie prawne co przy libmpv w
    [licencje-natywne.md](../licencje-natywne.md) (LGPL-2.1 §6 i §10 wobec warunków App Store).
  - Ryzyko jest więc takie samo jak przy mediach, a nie nowe. Dochodzi jednak druga biblioteka
    z tym problemem.
- **Platformy.** Oficjalnie certyfikowane są Windows x86-64, Linux x86-64, macOS x86-64 i arm64,
  Android arm64 oraz iOS arm64. Dla web podany jest „Emscripten SDK 3.0 or newer”
  ([overview](https://occt3d.com/dev/doc/overview/html/index.html)).
  - Przewodnik budowania ma sekcję dla Androida (ABI armeabi-v7a, arm64-v8a, x86, x86_64, API 21+).
  - Sekcji dla iOS i WebAssembly w dokumentacji 8.0.2 nie ma
    ([building](https://occt3d.com/dev/doc/overview/html/build_upgrade__building_occt.html)).
  - Zbudować się da na wszystkich 6 platformach. Na web jako osobny moduł WASM wołany z JS, bo
    `dart:ffi` w przeglądarce nie działa.
- **Rozmiar WASM** (z list plików npm):

  | pakiet | rozmiar |
  |---|---|
  | [occt-import-js](https://github.com/kovacsv/occt-import-js) 0.0.23, czytnik STEP/IGES/BREP do siatki | `.wasm` 7,6 MB, brotli ok. 2,3 MB |
  | [opencascade.js](https://ocjs.org/docs/getting-started/file-size), pełny | 50–66 MB (ok. 9,1 MB skompresowany) |
  | opencascade.js, własna kompilacja | 7,1 MB (2,4 MB skompresowany) |
  | [occt-wasm](https://github.com/andymai/occt-wasm) | według README ok. 4,5 MB brotli |

- **Utrzymanie.**
  - Wydania: 7.8.0 (2023-12), 7.9.0 (2025-02), 8.0.0 (2026-05), a poprawki co 2–5 miesięcy
    ([releases](https://github.com/Open-Cascade-SAS/OCCT/releases)).
  - 7.8 przemianowała biblioteki wymiany danych na `TKDE*`.
  - 8.0 jest według przewodnika migracji „source-incompatible” i wymaga C++17
    ([upgrade](https://occt3d.com/dev/doc/overview/html/occt__upgrade.html)).
  - Na pub.dev nie ma żadnej nakładki na OCCT.
  - Do zrobienia byłoby: własna nakładka C dla `dart:ffi`, budowanie CMake dla 4 ABI Androida,
    xcframework iOS i macOS, MSVC, a dla web osobny moduł WASM z mostem JS.
  - Każda większa wersja OCCT to przegląd nakładki.
- **Niesprawdzone:** czy OCCT zbuduje się bez FreeType przy zachowaniu `TKV3d` (STEP z kolorami
  przez XCAF tego wymaga) i ile ważyłaby biblioteka na Android arm64 po odchudzeniu.

## 6. Zalecenie

**Rekomendacja: własny czytnik w Darcie (siatka gotowa i proste bryły), dokończony etapami,
z bramką pomiarową. Bez OpenCASCADE.**

Uzasadnienie:
- Już teraz 76% losowych modeli KiCada wychodzi dokładnie.
- Pliki z nieobsługiwanymi ścianami da się pokazać z dziurami i uwagą „pominięto N ścian” zamiast
  komunikatu o błędzie.
- Wariant nie zwiększa paczki o bibliotekę natywną (OCCT: 12–16 MB skompresowane na każdą
  platformę natywną i 2,3–9 MB w przeglądarce).
- Działa tak samo na 6 platformach, także w przeglądarce.
- Nie dokłada drugiej biblioteki LGPL z pytaniem o App Store.
- Siatkę gotową AP242 obsługuje ten sam kod, bez dodatkowej pracy.

**Koszt** (szacunek, nie pomiar):
- ok. 3–4 tygodnie pracy:
  - powierzchnie B-spline z rzutowaniem Newtona, obrotowe i wyciągane: 1–1,5 tygodnia;
  - trójkątowanie z ograniczeniami i indeksem przestrzennym, poprawki kul i orientacji, limity
    czasu: 1 tydzień;
  - podłączenie do podglądu (format, uwagi, testy widżetu, złote obrazy): 0,5 tygodnia;
  - próby na plikach z innych programów CAD: 0,5–1 tydzień.
- **Bramka:** jeśli po dodaniu B-spline próba równomierna KiCada da poniżej 90% poprawnych albo
  pliki z innych programów CAD (których tu nie było) wypadną wyraźnie gorzej, przerwać i wrócić
  do decyzji.

| wariant | co pokaże | czego nie | rozmiar | praca | ryzyko licencyjne |
|---|---|---|---|---|---|
| nic | komunikat „nieobsługiwany format” | żadnego STEP | 0 | 0 | brak |
| tylko siatka gotowa (AP242) | pliki eksportowane z siatką (opcja w CAD, nie domyślna) | **0 z 7293 plików próbnych**, czyli każdy typowy plik B-rep | ok. 0 (Dart) | prototyp gotowy, ok. 2–3 dni do podłączenia | brak |
| **własny czytnik prostych brył** (zalecany) | dziś 76% KiCada dokładnie, reszta z dziurami; z B-spline szacunkowo ok. 90–95% | dziś B-spline, obrotowe i wyciągane; pliki z innych programów CAD niesprawdzone; bardzo duże ściany wolne | ok. 0 (Dart) | 3–4 tygodnie + utrzymanie własnej geometrii | brak (własny kod, MIT) |
| OpenCASCADE | praktycznie każdy poprawny STEP, z kolorami i złożeniami | — | Linux zmierzone 42,6 MB (11,7–16,2 MB skompresowane) na platformę; web 2,3–9 MB skompresowane | nakładka FFI + budowanie na 5 platform natywnych + osobny WASM z mostem JS: szacunkowo 4–8 tygodni, potem przegląd przy każdej wersji (8.0 niezgodna wstecz) | LGPL-2.1 z wyjątkiem: informacja, źródła i postać modyfikowalna; App Store jak przy libmpv, pytanie prawne |

## Wyniki testów

- `dart format --set-exit-if-changed lib test tool`: bez zmian.
- `dart analyze .`: „No issues found!”.
- `flutter test test/preview test/architektura`: **584 testy, wszystkie przechodzą**, w tym 21
  nowych z `test/preview/model/step/`:
  - 10 w `step_parser_test.dart`;
  - 11 w `step_reader_test.dart`: siatka gotowa 7, bryły B-rep 4 (prostopadłościan, walec ze szwem,
    kula z biegunami i tryb bez brył).

## Czego nie sprawdziłem

- Plików z gotową siatką z prawdziwego programu CAD. Na komputerze nie ma żadnego, a do
  próby nie pobierałem plików.
- Plików z innych programów CAD (SolidWorks, Fusion, Creo, Inventor) poza ok. 30 w bibliotece
  KiCada. Zbiór próbny zapisał prawie w całości OpenCASCADE, więc wynik 76% to najlepszy przypadek.
- Budowania OCCT na jakiejkolwiek platformie i rozmiaru bibliotek na Androida, iOS i Windows.
  Rozmiary są zmierzone tylko na Linuksie x86-64, a dla WASM pochodzą z cudzych pakietów npm.
- Prototypu w interfejsie. Nie jest zarejestrowany, więc nie mierzyłem czasu w przeglądarce
  (JS i WASM są wolniejsze od AOT) ani pamięci aplikacji.
- Plików `.stpZ` (skompresowany STEP), STEP-XML (ISO 10303-28) i AP242 z PMI. W zbiorze ich nie było,
  a czytnik ich nie obsługuje.
- Przyczyn kilku błędów: odwrócona bryła BM4B/BM6B, otwarte krawędzie w złączach Phoenix, kule
  C_Disc. Opisałem je, ale ich nie poprawiałem.
