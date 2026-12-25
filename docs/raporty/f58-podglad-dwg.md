# f58-podglad-dwg: pełny podgląd rysunków DWG (MED-23)

Pliki `.dwg` otwierają się w tym samym `DrawingPreview` co DXF. Plik czyta własna biblioteka
[cad_drawing_reader](https://github.com/gudaja/cad_drawing_reader) (czysty Dart, MIT, kod
odczytu na podstawie ACadSharp), przypięta jako zależność git na commit
`1803ed33f843ff46cb9333a72640910a937b39cc`. Adapter `lib/src/preview/drawing/dwg_adapter.dart`
zamienia jej model na model DXF, a resztę robi istniejący rysownik.

## 1. Co działa

- Formaty AutoCAD 2000–2018 (AC1015, AC1018, AC1021, AC1024, AC1027, AC1032): przestrzeń
  modelu, wszystkie arkusze z rzutniami, warstwy, kolory (ACI, prawdziwe, JakWarstwa,
  JakBlok), rodzaje linii i LTSCALE, style tekstu, jednostki (`INSUNITS`).
- Elementy: linie, łuki, okręgi i elipsy (kąty z radianów na stopnie, OCS), polilinie
  z wybrzuszeniami i szerokościami (także stała szerokość), polilinie 2D/3D i siatki,
  splajny (z punktów kontrolnych i z punktów dopasowania ze stycznymi), TEXT, MTEXT,
  wstawienia z atrybutami (także wieloliniowymi z AutoCAD 2018), wymiary i tabele przez blok
  anonimowy, kreskowanie z wzorem i pętlami krawędzi, SOLID, 3DFACE, XLINE, RAY, LEADER,
  MULTILEADER (blok z liniami odniesienia, grotem, półką oraz tekstem albo blokiem),
  bloki zewnętrzne (xref) jak w DXF.
- Elementy, których biblioteka albo rysownik nie zna (MESH, MLINE, TOLERANCE, 3DSOLID,
  REGION, IMAGE, WIPEOUT, SHAPE, PDFUNDERLAY), są w uwadze „Pominięto”; obiekty uszkodzone
  i ostrzeżenia biblioteki (poza nieczytelną miniaturą) dają uwagę jak urwany DXF.
- Wczytanie: natywnie w osobnym wątku (`compute`), na web w kawałkach po 12 ms
  z przerwaniem (zamknięcie podglądu przerywa też odczyt w bibliotece).
- Gdy pliku nie da się odczytać, zostaje ekran miniatury z powodem po polsku i angielsku:
  format sprzed AutoCAD 2000 albo nieznany, hasło, za dużo danych, plik uszkodzony, inny
  błąd. „Otwórz w innej aplikacji” i „Zapisz” są na obu ekranach.
- Licencja: nota ACadSharp (`THIRD_PARTY_NOTICES.md` biblioteki) w
  `assets/licenses/LICENSE-ACadSharp.txt`, na liście licencji i na liście zasobów w „O
  programie” (test pilnuje zgodności z plikiem pakietu). Zdanie o znaku towarowym DWG
  (Autodesk, Inc.) w „O programie”.

## 2. Limity danych po rozpakowaniu

| Urządzenie | Limit | Uzasadnienie |
|---|---|---|
| komputer | 256 MiB | domyślny limit biblioteki; plik do 64 MiB |
| telefon | 128 MiB | pamięć dla aplikacji kilka razy mniejsza niż na komputerze |
| web | 64 MiB | plik do 16 MiB, praca w wątku interfejsu, liczby w JS zajmują więcej |

Zmierzone na próbkach: dane po rozpakowaniu to 1,0 (AC1015, bez kompresji), 1,25–2,6
rozmiaru pliku (AC1018–AC1032), dla małych plików do 4,5. Limit około 4 × największy plik
podglądu przepuszcza prawdziwe rysunki z zapasem i zatrzymuje pliki, które z kilku MB
rozwijają się w setki.

## 3. DWG a DXF tej samej próbki

Narzędzie `tool/dwg_dxf_compare.dart` buduje rysunek z `sample_AC10xx.dwg` i z jego
bliźniaka `sample_AC10xx_ascii.dxf` (próbki ACadSharp, w repozytorium ich nie ma) i
porównuje warstwy, przestrzenie, liczby elementów, granice i każdy prymityw z tolerancją
1e-6 rozmiaru przestrzeni. Wynik jest taki sam w sześciu wersjach:

- Model: 163/163 elementy, granice zgodne; zgodne 1403 odcinki, 24 krzywe, 20 wypełnień,
  40 punktów, 69 tekstów.
- Arkusze Layout1, Layout2, MyLayout: po 2/2 elementy, 4 odcinki i rzutnia zgodne.
- Pominięte w obu to samo (MESH 2, MLINE 3, WIPEOUT 1, TOLERANCE 3, SHAPE 1, IMAGE 1,
  PDFUNDERLAY 1, 3DSOLID 2, REGION 1); gradient jako jednolite wypełnienie: 2 w obu od
  AC1018 (w AC1015 gradientów nie ma). Żaden nie jest urwany.

Różnice, które zostają, i dlaczego:

1. **MULTILEADER (15 elementów) jest tylko w DWG.** Rysownik DXF go nie zna (pominięty
   w uwadze), adapter DWG go rysuje: 29 odcinków (AC1015–AC1021) albo 30 (AC1024 i nowsze),
   15 grotów, 15 tekstów. Stąd też różnica liczby elementów warstwy 0 (58–59). Odcinek mniej
   w starszych wersjach: w tych plikach jeden MULTILEADER ma zapisaną długość półki 0 (to
   samo mówi ich DXF), więc to różnica plików, nie odczytu.
2. **LEADER na warstwie LAYER1: w DXF 2 odcinki, w DWG 1.** DXF ma zapisany dodatkowy
   wierzchołek haczyka (hook line) długości strzałki z wymiarowania (2,5). Biblioteka nie
   podaje flagi haczyka ani DIMASZ (zgłoszone niżej), więc DWG pokazuje odnośnik bez
   haczyka.
3. **Jeden odcinek kreskowania długości ok. 0,0024 tylko w DXF.** Dane kreskowania zgadzają
   się do 1e-13 (zapis dziesiętny DXF); linia wzoru ociera się o narożnik obrysu i przy
   takim zaokrągleniu raz daje, raz nie daje odcinka tej długości.

Przy porównaniu poprawione zostały (każde z testem):

- rysownik DXF: elementy aktywnego arkusza bez kodu 410 dostawały pusty arkusz, bo obiekty
  LAYOUT są po sekcji ENTITIES (MyLayout był bez nazwy);
- atrybuty wieloliniowe (AutoCAD 2018) w obu ścieżkach pokazywały tylko pierwszy wiersz;
- splajny z punktów dopasowania (AC1027, AC1032): styczne w DWG to pochodne względem
  długości cięciw sprowadzonej do [0, 1]; po podzieleniu przez długość cięciw punkty
  kontrolne zgadzają się z tymi z DXF (wcześniej odchyłka 1,2 na krzywej ok. 9 × 10).

Test w repozytorium porównuje tak samo parę `BLOCKVISIBILITYPARAMETER.dwg` / `.dxf`
(dynamiczny blok AutoCAD 2018, ACadSharp, pochodzenie w `test/fixtures/dwg/README.md`):
pełna zgodność. Para `BLOCKPOLARPARAMETER` z tego samego katalogu nie jest wiernym
bliźniakiem (DXF zapisany po innej zmianie, wstawienia odwołują się do innych bloków).

Obejrzane obrazy (render tym samym podglądem, 2000 × 1300): DWG i DXF próbki AC1032
wyglądają tak samo poza MULTILEADER, które są tylko w DWG; przybliżenie MULTILEADER:
groty na początku linii, półki i tekst przy półce (także tekst wielowierszowy i obrócony).

**Uzupełnienie (biblioteka 0.1.1 z pub.dev):** różnica 2 zniknęła. Zaczep jest wyliczany
z długości strzałki stylu wymiarowania (`hookLineEnd`), a strzałka LEADER ma w DWG i w DXF
rozmiar ze stylu, nie z nagłówka (w próbkach 2,5 zamiast 0,18). Wszystkie 6 par próbek:
tylko w DXF zostaje jeden odcinek, ten z punktu 3. Nadpisania stylu na pojedynczej linii
nie są czytane. LWDEFAULT to ustawienie programu, w pliku DWG go nie ma.

## 4. Czasy

Natywnie (Linux, `dart run`, po rozgrzaniu, średnia z 5; komputer zajęty innymi
programami, więc rozrzut): odczyt biblioteki 6–17 ms, budowa rysunku 4–20 ms, DXF tej
samej próbki 8–58 ms (próbki ok. 1,1–1,3 MB).

Chrome (headless, dart2js release, `tool/dwg_web_perf.dart`, interfejs bez animacji):

| Próbka | W kawałkach (3 przebiegi) | Najdłuższa przerwa | Jednym krokiem | Przerwanie |
|---|---|---|---|---|
| AC1015, 1,3 MB | 18–30 ms | 18–30 ms (bez podziału) | 14 ms | po wczytaniu |
| AC1018, 1,1 MB | 34–48 ms | 12–25 ms | 27 ms | 5 ms |
| AC1021, 1,1 MB | 44–45 ms | 15–28 ms | 31 ms | 5 ms |
| AC1032, 1,1 MB | 42–69 ms | 14–21 ms | 33 ms | 5 ms |

Pierwszy przebieg jest najwolniejszy (optymalizacja JS). AC1015 czyta się w jednym kawałku
(krok biblioteki dla AutoCAD 2000 trwa dłużej niż 12 ms), co przy tej wielkości i tak mieści
się w dwóch klatkach. Wyniki w przeglądarce są takie same jak natywnie: zgodny „odcisk”
(liczby i sumy współrzędnych prymitywów) i ten sam raport porównania z DXF, więc liczby
53-bitowe i operacje bitowe 32-bitowe w JS nie psują odczytu. Kompilacja dart2wasm (próba
przy `flutter build web`) przechodzi.

## 5. Uwagi do biblioteki (wersja 0.1.0; pierwsza i trzecia załatwione w 0.1.1)

- W nagłówku brak DIMASZ, DIMSCALE i LWDEFAULT, a LEADER nie podaje flagi haczyka: haczyk
  odnośnika z DXF jest nie do odtworzenia (różnica 2 w rozdziale 3). Odtworzenie: próbka
  `sample_AC1032.dwg`, LEADER na warstwie LAYER1 (DXF: wierzchołek 737,90; 14,07).
- `DwgCancelToken` jest `final`: aplikacja przekazuje przerwanie słuchaczem
  `DrawingPacer.onCancel`. Wystarcza, ale prostsze byłoby przyjęcie funkcji „czy przerwać”.
- Znaczenie stycznych splajnu z punktów dopasowania nie jest opisane (to pochodne względem
  długości cięciw sprowadzonej do [0, 1], z długością). Warto dopisać w dokumentacji
  `DwgSpline.startTangent`.
- Klasa `DwgThumbnail` biblioteki ma tę samą nazwę co klasa aplikacji; aplikacja importuje
  z biblioteki tylko potrzebne nazwy (to nie błąd biblioteki).
- Dla AutoCAD 2000 odczyt w kawałkach nie dzieli pracy (jeden krok ponad 12 ms na próbce
  1,3 MB). Przy większych plikach R2000 przerwa w przeglądarce może być dłuższa.

## 6. Czego nie sprawdzono

- Telefony (Android, iOS): limit 128 MiB i czas odczytu nie mierzone na urządzeniu.
- Pliki DWG większe niż próbki (kilkadziesiąt MB) i prawdziwe pliki z hasłem: brak
  próbek; hasło sprawdzone plikiem z ustawioną flagą, limit próbką z obniżonym limitem.
- Wydanie release na Linux z `tool/drawing_perf.dart` dla DWG (płynność przesuwania
  i pamięć procesu) nie było uruchamiane.
- Wygląd rysunku z MULTILEADER nie porównany z AutoCAD (brak programu); porównany z danymi
  DXF i opisem formatu.
