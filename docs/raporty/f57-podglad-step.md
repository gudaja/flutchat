# f57 podgląd STEP: raport

Zakres: pozycja MED-21 (podgląd plików STEP), ciąg dalszy próby z
[f55-proba-step.md](f55-proba-step.md). Czytnik jest własny, w Dart, w
`lib/src/preview/model/step/`. Nie korzysta z OpenCASCADE ani z żadnej nowej biblioteki,
a `pubspec.yaml` się nie zmienił. Pozycji MED-21 w `docs/BACKLOG.md` nie odhaczam.

Pliki próbne to modele z biblioteki KiCada i 2 przykłady OpenCASCADE, leżące w katalogach
systemowych komputera. Mają własne licencje, więc żaden nie trafił do repozytorium. Testy
używają tylko małych plików z generatora `test/preview/model/step/step_samples.dart`.
Wzorcem był ten sam FreeCAD co w f55. Liczył objętość, pole, gabaryty i zamkniętość powłok
i posłużył wyłącznie jako zewnętrzny przyrząd. Z FreeCAD ani z OpenCASCADE niczego nie
kopiowałem.

## 1. Co działa

**Formaty.** Podgląd otwiera pliki `.step` i `.stp` (wielkość liter bez znaczenia) oraz pliki,
dla których serwer podaje typ `model/step`, `application/step`, `application/stp`,
`application/p21`, `model/x-step` albo `application/x-step`. Formaty `.stpZ` (STEP w gzip),
`.stpx` i STEP-XML (`model/step+zip`, `model/step+xml`) podglądu nie mają, tak jak inne
nieznane pliki. Plik z rozszerzeniem `.step`, który w środku jest XML-em, kończy się
komunikatem o uszkodzonym pliku. Rejestr pozostałych formatów (STL, 3MF, OBJ, PLY) się nie
zmienił, co sprawdzają testy.

**Geometria.** Czytnik obsługuje:
- powierzchnie: płaszczyzny, walce, stożki, kule, torusy (także wrzecionowe), B-spline
  (wymierne i okresowe), powierzchnie obrotowe i wyciągane, a także przycięte
  (`RECTANGULAR_TRIMMED_SURFACE`, `CURVE_BOUNDED_SURFACE`). Powierzchni ofsetowych
  nie obsługuje: takie ściany są pomijane i liczone w uwadze;
- krzywe: odcinki, łamane, okręgi, elipsy, parabole, hiperbole, B-spline (także Béziera),
  krzywe przycięte, złożone i krzywe na powierzchni;
- bryły: `MANIFOLD_SOLID_BREP`, `BREP_WITH_VOIDS`, `FACETED_BREP` i powłoki w
  `SHELL_BASED_SURFACE_MODEL`, a także gotowe siatki AP242.

Każda krawędź jest dzielona raz i ten sam podział trafia do obu sąsiednich ścian, więc bryła
jest szczelna. Ściany powstają przez triangulację z ograniczeniami w przestrzeni parametrów
i zagęszczanie po krawędziach (odchylenie środka od powierzchni, kąt normalnych).
Tolerancja to 15° i cięciwa 5·10⁻⁴ przekątnej modelu, tyle samo w pomiarach i w aplikacji.

**Podgląd.** Ten sam renderer co dla STL i 3MF: obrót, powiększenie, wymiary w pasku i
krawędzie. Szczegóły:
- **Krawędzie** pochodzą z krawędzi brył (`EDGE_CURVE`), a nie z trójkątów. Szwów walców i
  kul nie rysuję. Dla gotowych siatek AP242 krawędzie liczy się jak w STL.
- **Kolory** ścian i części są brane z `STYLED_ITEM`.
- **Złożenia** są składane z przekształceniami. Ten sam element w tym samym miejscu jest
  pokazany raz.
- **Jednostki** w milimetrach, calach i metrach są przeliczane. Wymiary w pasku są w
  jednostce pliku. Plik zapisany w metrach pokazuje więc np. „0,00894 × 0,0079 × 0,0041 m”.
- **Dostępność** jak w innych modelach: etykieta „Model 3D nazwa: wymiary…” i komunikaty
  ogłaszane czytnikowi ekranu.

**Model niepełny.** Uwagi są czerwone (`fontDanger`), w pasku nad modelem, ogłaszane jako
region na żywo:
- „Model jest niepełny: pominięto N ścian z M, których podgląd nie umie pokazać. Całość
  zobaczysz w programie CAD po „Zapisz” albo „Otwórz w innej aplikacji”.”
- przerwanie po limicie czasu: pokazuję policzone dotąd części z uwagą, że model jest
  niepełny;
- limit trójkątów: pokazuję części, które się zmieściły, z uwagą.

Gdy nie ma nic do pokazania, użytkownik dostaje osobny komunikat dla każdego przypadku:
- sam rysunek 2D albo plik bez brył: „Plik nie zawiera brył…”;
- wszystkie ściany pominięte: „Podgląd nie obsługuje geometrii tego pliku”;
- za dużo encji, cykl w złożeniu, za głębokie złożenie albo wykładnicza liczba kopii:
  komunikat o zbyt złożonym modelu.

Teksty są w `lib/l10n/app_pl.arb` i `app_en.arb`, a pliki wygenerował `flutter gen-l10n`.

**Wątki.** Na komputerach i telefonach czytanie idzie w osobnym izolacie, który po
zamknięciu podglądu jest zabijany (mechanizm istniał już dla STL i 3MF). Na web czytanie
idzie kawałkami w wątku interfejsu. Czytnik oddaje sterowanie po każdej ścianie i co 1 MB
pliku przy indeksowaniu, a silnik dzieli pracę na odcinki po ok. 12 ms.

**Limity** (`StepLimits` w `model_mesh.dart`):

| | komputer, telefon | web |
|---|---|---|
| encje | 4 000 000 | 1 000 000 |
| czas siatkowania | 20 s | 30 s |
| punkty zagęszczania w całym modelu | 4 194 304 | 1 048 576 |
| trójkąty (wspólny limit podglądu) | 4 000 000 | 1 000 000 |
| wystąpienia w złożeniu | 65 536, a kroków przejścia złożenia 4× tyle | tak samo |

Jedna ściana zagęszcza się najwyżej do 20 000 punktów plus 4 na punkt brzegu. Gdy
wyczerpie się limit punktów całego modelu, kolejne ściany pomijam i liczę w uwadze. Po
limicie czasu kończę bieżącą bryłę tym, co już policzone, i pokazuję wynik z uwagą.

## 2. Bramka: próba 300 losowych modeli

Kryterium jest to samo co w f55 i nie zmieniałem go. Plik jest poprawny, gdy:
- wszystkie ściany są podzielone;
- każda bryła jest szczelna: każda krawędź ma dokładnie dwa trójkąty w przeciwnych
  kierunkach, sprawdzane osobno dla każdego wystąpienia;
- objętość i pole różnią się od wzorca o najwyżej 1%;
- gabaryty różnią się o najwyżej 1% przekątnej.

Próba to 300 plików losowanych równomiernie ze wszystkich modeli STEP w `/usr/share/kicad`,
z `random.seed(5757)`, czyli innym ziarnem niż próba robocza (2026). Wylosowałem ją raz, przed
pierwszym pomiarem, i potem jej nie zmieniałem. Pomiar idzie na końcowym kodzie, z tolerancją
taką jak w aplikacji, w 4 procesach, z limitem 120 s na plik.

| wynik | plików | udział |
|---|---|---|
| **poprawny** | **294** | **98,0%** |
| nieszczelny | 4 | 1,3% |
| pominięte ściany | 1 | 0,3% |
| pole albo objętość poza 1% | 1 | 0,3% |

**Bramka (≥90%) jest spełniona.**

Błędy, plik po pliku:
- **Nieszczelne:** `SW_SPST_B3U-1000P-B` (4 złe krawędzie), `TerminalBlock_Ningbo-Kagnex_HB9500M`
  1x09 i 1x06 (po 2), `L_Wurth_WE-HCFT-2012_LeadDiameter1.5mm` (4). Objętość i pole mieszczą się
  w 0,1%. Model wygląda poprawnie, ale nie spełnia ścisłego warunku szczelności.
- **Pominięte ściany:** `L_Coilcraft_2222SQ-161`. Cztery ściany płaskie mają brzeg, który sam
  siebie przecina w przestrzeni parametrów („obszar”). Podgląd pokazuje uwagę o niepełnym
  modelu.
- **Pole i objętość:** `434121025816`, różnica 50%. FreeCAD liczy tu każdą bryłę dwa razy, bo
  części są w pliku zarówno korzeniami, jak i elementami złożenia. Mój czytnik pokazuje je raz.
  To najpewniej błąd wzorca, ale liczę go jako błąd, żeby nie dopasowywać kryterium do wyniku.

Wariant pomocniczy, nie zastępuje ścisłego kryterium: gdyby pominąć warunek szczelności przy
objętości i polu w 1%, poprawnych byłoby 298 z 300 (99,3%).

Pozostałe zbiory, ten sam kod i to samo kryterium:

| zbiór | plików | poprawnych |
|---|---|---|
| próba robocza KiCada (`random.seed(2026)`), na niej poprawiałem błędy | 300 | 297 (99,0%) |
| pliki spoza OpenCASCADE (inny program w `FILE_NAME`) | 40 | 25 (62,5%) |
| przykłady OpenCASCADE (`/usr/share/opencascade/data/step`) | 2 | 2 (100%) |
| pliki szczególne (największe, kule, toroidy, złe `same_sense`) | 25 | 21 (84%) |

**Pliki spoza OpenCASCADE** (40). Błędy:
- pominięte ściany: 7, głównie cewki Würth WE-HCFT z płaskimi ścianami o
  samoprzecinającym się brzegu i jedna ściana z trzema pętlami owiniętymi wokół walca;
- nieszczelne: 5 (LQSH-2010, HCFT-2012 ×2, ESP32-C6, Smolhaj);
- pole albo objętość: 2 (`434121025816` jak wyżej i HCFT-3540 1,3 mm, 1,1%);
- gabaryty: 1 (`471511051.stp`, 2,3% przekątnej).

Ten zbiór jest mały i nie był losowany. Wynik pokazuje, że pliki z innych programów CAD są
wyraźnie trudniejsze.

**Pliki szczególne.**
- Wszystkie 12 kondensatorów `C_Disc` (bieguny kul) są poprawne.
- `BM4B` i `BM6B` (31 ścian z odwrotnym `same_sense`) są poprawne.
- Samtec 8,9 MB jest poprawny w 2,2 s, BGA-1295 (1,25 mln trójkątów) w 4,7 s.
- Toroidy L39.4 i L41.9 mają 8 i 6 pominiętych ścian: drobne, zdegenerowane ściany płaskie
  o samoprzecinającym się brzegu.
- hailo8 (25 MB) ma 2 pominięte ściany, 10 s i 577 MB.

## 3. Czas i pamięć

Cały odczyt: indeks, struktura, siatka i krawędzie. Program AOT, jeden wątek na plik, 4 pliki
naraz. Pamięć to szczytowy RSS całego procesu.

| zbiór | czas: mediana | p90 | najgorszy | RSS: mediana | p90 | najgorszy |
|---|---|---|---|---|---|---|
| bramka (300) | 62 ms | 270 ms | 4,4 s | 23 MB | 63 MB | 204 MB |
| próba robocza (300) | 48 ms | 194 ms | 2,5 s | 22 MB | 63 MB | 134 MB |
| spoza OpenCASCADE (40) | 263 ms | 2,3 s | 12,8 s (hailo8, 25 MB) | 64 MB | 131 MB | 577 MB |
| szczególne (25) | 89 ms | 2,2 s | 10,0 s (hailo8) | 37 MB | 169 MB | 577 MB |

W bramce mediana trójkątów to 4744, p90 28 748, a najwięcej 651 178. Czasy na web nie są
zmierzone (punkt 7).

## 4. Pliki złośliwe i uszkodzone

Testy są w `test/preview/model/step/step_hostile_test.dart`. Każdy ma limit czasu testu
(60 s) i własną granicę czasu odczytu. Po każdym odczycie test sprawdza szczytową pamięć
procesu (RSS) z granicą 1,5 GB. Najwyższy zmierzony szczyt to 976 MB, po pliku z milionem
punktów B-spline (sam plik ma kilkadziesiąt MB).

| przypadek | wynik |
|---|---|
| plik obcięty w połowie | część modelu albo komunikat, bez wyjątku |
| cykl odwołań w krzywej złożonej | ściana pominięta, komunikat |
| cykl w złożeniu | komunikat o cyklu |
| milion encji | indeks w limicie, potem „brak brył”; ponad limit encji: „zbyt złożony” |
| B-spline stopnia 1000 | ściana pominięta, komunikat |
| B-spline z milionem punktów | siatka w limicie czasu |
| malejące węzły, NaN, nieskończoność, promień zero (okrąg, walec) | bez wyjątku, ściana pominięta albo komunikat |
| złożenie 40 poziomów po 2 kopie (2⁴⁰) | „zbyt złożony” bez liczenia kopii |
| limit czasu zero | część modelu z uwagą o przerwaniu |
| limit trójkątów | część modelu z uwagą |
| sam rysunek 2D | „brak brył” |

## 5. Decyzje

- **Kierunek ściany z pętli.** Ścianę kieruję według pętli, a nie według `same_sense`, bo
  niektóre programy zapisują błędny `same_sense` przy spójnych pętlach (BM4B, BM6B: objętość
  różniła się o 46–49%). Wyjątek stanowią ściany ze szwem, gdzie pętla nie wyznacza kierunku.
  Potem sąsiednie ściany głosują nad kierunkiem w powłoce, a zamknięta bryła o ujemnej
  objętości jest odwracana w całości.
- **Biegun bez normalnej.** Gdy jedna z pochodnych znika, normalna jest nieokreślona. Bez tego
  znak normalnej na biegunie zależał od zaokrągleń i zagęszczanie szło w nieskończoność ku
  biegunowi (`C_Disc`).
- **Zagęszczanie przy brzegu.** Nowego punktu nie wstawiam, gdy widzi odcinek brzegu pod kątem
  ponad 150°. Inaczej powstawała kaskada podziałów wzdłuż długiej prostej krawędzi
  (`CP_Radial_Tantal`).
- **Okresowe B-spline.** Krzywe i powierzchnie okresowe zawijam do zakresu węzłów.
- **Duplikaty.** Ten sam element w tym samym miejscu pokazuję raz. Plik `10164227` miał tę samą
  powłokę w dwóch reprezentacjach i wychodził podwójnie.
- **Wymiary w jednostce pliku**, zgodnie z zadaniem, także gdy jest to metr.
- **Kryterium bramki** zostało ścisłe. Wariant bez szczelności podaję tylko pomocniczo.
- **Ściana, której nie umiem podzielić,** jest pomijana i liczona w uwadze. Nie próbuję jej
  „łatać” w sposób, który mógłby udawać kompletny model.

## 6. Obejrzane obrazy

- **Wzorce.** Złożenie z płaszczyzn, walca, kuli, torusa z obrotu i stożka B-spline, w pięciu
  motywach, na komputerze i na ekranie dotykowym: `test/preview/goldens/preview/step_*.png`.
  Obejrzałem jasny (komputer), ciemny (dotyk) i wysoki kontrast.
- **Prawdziwe modele.** 14 modeli renderowanych tym samym podglądem, obrazy tylko w katalogu
  tymczasowym. Wśród nich:
  - USB-C HRO (w metrach) i obudowa przekaźnika;
  - `C_Disc` (kula), `CP_Radial_Tantal` i `L_Axial` (B-spline, uzwojenie);
  - TO-220, przełącznik B3U, Würth LQSH (torus) i kwarc HC49;
  - DSUB-9 (torusy, wygięte piny) i Phoenix GMSTBA;
  - toroid L39.4 (uwaga o 8 pominiętych ścianach z 408 widoczna) oraz `screw.step` i
    `linkrods.step` z OpenCASCADE.

  Wszystkie wyglądają zgodnie z kształtem części.
- **Uwaga o toroidzie.** Obok uwagi o ścianach pokazuje też istniejącą notkę o 626 pominiętych
  trójkątach o zerowym polu. Pochodzą z tych samych zdegenerowanych ścian.

## Wyniki testów

Wszystkie uruchomione na końcowym kodzie:
- `dart format`: bez zmian;
- `dart analyze .`: bez uwag;
- `flutter test test/preview test/architektura test/l10n`: 758 testów, wszystkie przechodzą,
  w tym wzorce;
- `flutter test --enable-impeller --exclude-tags golden,live,live-e2e test/preview`: 649
  testów, wszystkie przechodzą.

Nowe testy:
- `test/preview/model/step/step_brep_test.dart`: geometria, kierunek ścian, bieguny, torusy,
  stożki;
- `test/preview/model/step/step_hostile_test.dart`: 12 testów plików złośliwych;
- testy widżetów STEP w `test/preview/model/model_preview_test.dart`: wymiary i etykieta
  dostępności, uwaga o pominiętych ścianach, brak brył, STEP-XML, rejestr formatów;
- wzorce `step_*` w `test/preview/model_preview_golden_test.dart`.

Każda poprawka geometrii ma test, który bez niej nie przechodzi. Wyjątkiem jest okres
parametru powierzchni obrotowej (punkt niżej). Poprawkę bieguna pokrywa test stożka B-spline.

## Czego nie sprawdziłem

- Czasu i płynności na web w przeglądarce. Testy idą przez silnik w wątku interfejsu z
  podziałem na kawałki, ale nie mierzyłem, jak długo na web trwa odczyt dużego pliku i jak
  bardzo przycina interfejs.
- Pamięci aplikacji z dużym modelem (hailo8: 1,77 mln trójkątów) razem z rendererem. Mierzyłem
  tylko odczyt w osobnym procesie.
- Uruchomienia na telefonie i w zbudowanej aplikacji. Sprawdzałem tylko testy widżetów i
  wzorce.
- Plików z programów CAD innych niż te ~40 ze zbioru KiCada: Creo, NX, CATIA i SolidWorks są
  w próbie prawie nieobecne.
- Powierzchni rzadkich w zbiorze: `RECTANGULAR_TRIMMED_SURFACE`, `CURVE_BOUNDED_SURFACE` i
  ofsetów krzywych mogą się pojawić w nieprzetestowanych odmianach.
- AP242 z siatką: w zbiorze nie ma takich plików, więc działają tylko na własnych próbkach.
- Poprawki okresu parametru dla powierzchni obrotowej nie pokrywa żaden osobny test.
