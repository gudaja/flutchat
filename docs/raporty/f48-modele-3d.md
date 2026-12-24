# f48 modele 3D: raport

Zakres: podgląd modeli 3D w podglądzie plików (MED-17). Obsługiwane formaty to STL (binarny
i tekstowy), OBJ, PLY (tekstowy oraz binarny w obu kolejnościach bajtów) i 3MF. Rysownik jest
własny, z buforem głębi, i działa w osobnym wątku. Model obraca się, przesuwa i przybliża myszą,
dotykiem, klawiaturą i przyciskami. Pod paskiem są wymiary, jednostka (tylko z 3MF) i liczba
trójkątów.

## Co działa

**Czytniki** (`lib/src/preview/model/`). Każdy daje tę samą siatkę: `Float32List` pozycji,
`Uint32List` indeksów i opcjonalne kolory ścian. Wierzchołki o tych samych współrzędnych są łączone,
co jest potrzebne do krawędzi, zamkniętości bryły i upraszczania.
- STL. O tym, czy plik jest binarny, decyduje najpierw długość (84 + 50·n). Plik zaczynający się
  od `solid` też bywa binarny: rozpoznaje go zgodna długość albo bajt zerowy w pierwszych 4 KB.
  Liczba trójkątów z nagłówka nie rezerwuje pamięci. Czytane jest min(zapowiedź, to, co
  się mieści), a resztę sygnalizuje uwaga „plik jest obcięty”. Tekstowy STL przyjmuje wielokąty
  w `facet` i brak `endsolid` (też jako obcięcie).
- OBJ: `v` (także z kolorem), `f` w postaciach `v`, `v/vt`, `v//vn`, `v/vt/vn`, ujemne indeksy,
  grupy i obiekty, kontynuacja linii `\`. Wielokąty (też wklęsłe) dzielę metodą uszu względem
  normalnej Newella. Przy zdegenerowanych wielokątach, i od 1024 wierzchołków, dzielę wachlarzem.
  `mtllib`/`usemtl` są pomijane, czyli plik `.mtl` nie jest pobierany. Zły indeks pomija tylko
  ścianę.
- PLY: nagłówek do 64 KB, wszystkie typy skalarne, listy, dodatkowe właściwości i elementy
  (pomijane), kolory wierzchołków (bajty albo float), z których liczę średni kolor ściany.
  `vertex_indices` i `vertex_index`. Lista dłuższa niż 65 536 oznacza uszkodzony plik. Pamięć
  rośnie z tym, co faktycznie przeczytano, a nie z liczbą z nagłówka.
- 3MF: `archive` (zip) i `xml` (strumień zdarzeń, kawałkami po 256 KB). Część główną wskazuje
  `_rels/.rels`. Obsługuję jednostki modelu, obiekty z siatką i składowymi, przekształcenia
  `transform` elementów `item` i `component` (macierz 3×4), odbicia lustrzane (zmieniają kolejność
  wierzchołków), `basematerials` i `colorgroup` (kolory ścian) oraz rozszerzenie produkcyjne
  `p:path` (obiekt w innej części).
- Czytanie jest generatorem kroków (`sync*`). Na komputerach i Androidzie działa w stałym wątku
  (`Isolate.spawn`), w którym działa też rysownik. W przeglądarce idzie w wątku interfejsu
  kawałkami po ≤ 12 ms z oddaniem klatki między nimi.

**Rysownik** (`model_raster.dart`). Rasteryzuje programowo z buforem głębi. Każdy trójkąt ma
w wierszu odcinek wyliczony z półpłaszczyzn i głębię z równania płaszczyzny. Cieniowanie jest
płaskie, dwustronne: światło główne, wypełniające i odblask. Krawędzie są opcjonalne (domyślnie
włączone): kontur bryły, brzegi siatki i krawędzie o kącie ścian powyżej 30°, rysowane z
przesunięciem głębi, żeby nie migotały na własnych ścianach. Bryły zamknięte i spójnie
zorientowane mają odrzucane ściany tylne. Nieruchomy obraz jest wygładzany (2×2 próbki na piksel).
Bufory są używane wielokrotnie. Obraz jako RGBA idzie do wątku interfejsu jako
`TransferableTypedData` i trafia do `ui.decodeImageFromPixels`.

**Płynność i spoczynek.** W ruchu rozdzielczość dopasowuje się do czasu klatki: powyżej 24 ms
×0,8, najniżej 0,35, a poniżej 10 ms ×1,15. Model większy niż 200 tys. trójkątów (w przeglądarce
60 tys.) jest w ruchu zastępowany uproszczonym przez grupowanie wierzchołków w siatce (pod paskiem
jest wtedy uwaga). 160 ms po ostatnim ruchu rysuję jeden dokładny obraz w pełnej rozdzielczości.
Potem nie ma żadnych klatek: test liczy klatki silnika i ramki aplikacji, a na żywo sprawdziłem
to licznikami i CPU (niżej). W locie jest najwyżej jedna klatka, a nowsze żądanie zastępuje
czekające.

**Sterowanie.**
- Mysz: lewy przycisk obraca. Prawy, środkowy albo lewy z Shift przesuwa. Kółko przybliża
  względem kursora.
- Dotyk: jeden palec obraca, dwa przesuwają i przybliżają (szczypanie).
- Klawiatura (fokus na widoku, z obwódką): strzałki obracają o 15°, Shift+strzałki przesuwają
  o 1/10 okna, `+`/`=`/`−` przybliżają i oddalają, `0`/Home dopasowuje, `1`–`4` przełączają widok
  (przód, góra, bok, ukośny), `E` przełącza krawędzie. Esc nie jest przechwytywany, więc zamyka
  podgląd tak jak w f46.
- Przyciski na pasku (zawijany `Wrap`): menu widoku, dopasuj, przybliż, oddal, cztery strzałki
  (obrót, a w trybie przesuwania przesunięcie), przełącznik trybu przesuwania (dla dotyku jednym
  palcem i dla czytnika), krawędzie.
- Przybliżenie jest ograniczone od 1/50 do 200× dopasowania.

**Opis.** „100 × 100 × 17,91 cm · 200 978 trójkątów”. Liczby mają ok. 3 cyfry znaczące i są
formatowane według języka (separator tysięcy, przecinek). Jednostka pojawia się tylko wtedy, gdy
podaje ją plik, czyli w 3MF. Plik 3MF bez atrybutu `unit` ma milimetry, bo taką domyślną jednostkę
ustala specyfikacja. Dla STL, OBJ i PLY tekst brzmi „100 × 100 × 17,91 (plik STL nie zapisuje
jednostki)”. Oś pionowa to Z dla STL i 3MF (drukarki) oraz Y dla OBJ i PLY (taka jest zwykle
konwencja tych formatów). Wymiary są zawsze podawane w osiach pliku.

**Trudne pliki.** Każdy przypadek ma test i komunikat z drogą obejścia („Zapisz go albo otwórz
w …”).
- Uszkodzony albo innego formatu (też PNG z rozszerzeniem `.stl`): komunikat ogólny.
- Pusty (0 trójkątów): osobny komunikat. Obcięty: pokazuje to, co się dało odczytać, z uwagą.
- NaN, nieskończoność, trójkąty o zerowym polu i złe indeksy są pomijane i liczone („Pominięto
  2 uszkodzone trójkąty…”).
- Nagłówek STL/PLY zapowiada więcej, niż jest w pliku: pamięć nie jest rezerwowana, test
  sprawdza zapowiedź 4 mld trójkątów.
- Bomba zip w 3MF: zadeklarowane rozmiary są sumowane przed rozpakowaniem (limit 256 MB,
  w przeglądarce 64 MB). Archiwum, które kłamie o rozmiarze, nie rozpakuje więcej, niż
  zadeklarowało, bo `archive` 4.8 obcina wyjście do rozmiaru z nagłówka, a dalej pojawia się błąd
  sumy, czyli plik uszkodzony.
- Cykl składowych: osobny komunikat. Głębokość składowych jest ograniczona do 64. Liczby trójkątów
  i wystąpień liczę z pamięcią podręczną przed rozwinięciem, więc mała siatka powielona
  wykładniczo przez składowe trafia w limit, zanim cokolwiek zostanie zaalokowane.
- Limit trójkątów: 4 mln (w przeglądarce 1 mln). Komunikat podaje limit i radzi zapisać plik albo
  otworzyć go w programie do modeli 3D. Limit pliku dla podglądu: 128 MB (w przeglądarce 32 MB).

**Dostępność.** Widok ma `Semantics(container: true, image: true, focusable)`:
- etykieta: nazwa, wymiary i liczba trójkątów;
- wartość: „Widok ukośny, powiększenie 100%”;
- podpowiedź: skróty klawiaturowe.

Komunikaty ładowania i błędów oraz uwagi są regionami na żywo z `container: true`. Każde działanie
ma przycisk z etykietą. Test przy szerokości 320 i skali tekstu 2 sprawdza brak przepełnień
i `labeledTapTargetGuideline`. Po zamknięciu fokus wraca na kartę pliku.

**Kolory** pochodzą tylko z motywu: tło `surfaceTint`, bryła `primary.background`, krawędzie
`fontDefault`, obwódka fokusu `strokeHighlight` i `focusRingWidth`. Złote obrazy w 5 motywach ×
(desktop, dotyk) obejrzałem. Bryła i krawędzie są czytelne w każdym, w wysokim kontraście też.

## Weryfikacja

- `test/preview/model/model_readers_test.dart`. Sześcian, czworościan i kula przesunięte poza
  początek układu, każda w 9 wariantach: STL binarny, STL z nagłówkiem `solid`, STL tekstowy,
  OBJ, OBJ z ujemnymi indeksami i grupami, PLY tekstowy, binarny LE i BE, 3MF. Objętość
  (twierdzenie o dywergencji na siatce z czytnika) i wymiary są porównywane z wartościami
  policzonymi przez generator z jego własnych danych, niezależnie od czytnika. Dla kuli
  sprawdzam dodatkowo zbieżność do 4/3·πr³. 3MF z przekształceniami i składowymi daje tę samą
  objętość co bryły rozwinięte ręcznie. Do tego trudne pliki z listy wyżej.
- `model_raster_test.dart`. Zasłanianie na modelu z długimi, przecinającymi się trójkątami
  (`longTriangles` w generatorze) porównuję z emulacją sortowania malarza. Malarz daje złe piksele,
  bufor głębi daje właściwe. Do tego krawędzie widoczne i zasłonięte, kamera (widoki, dopasowanie,
  przybliżenie w punkcie), równość obrazu z odrzucaniem ścian tylnych i bez niego, upraszczanie,
  wygładzanie i tło.
- `model_preview_test.dart` (12 testów widżetu) i złote obrazy `model_preview_golden_test.dart`
  (zespół 3MF i model z długimi trójkątami, 10 plików).
- Próbki tworzy skrypt `tool/model_samples.dart` (`dart run tool/model_samples.dart <katalog>`).
  Cudzych modeli nie pobierałem.
- `tool/check.sh --golden` przechodzi. `flutter build linux --release`, `flutter build web
  --release` i `tool/build.sh apk-release` się budują.

## Pomiary

**Benchmark** (`tool/model_bench.dart`, skompilowany AOT, jeden wątek, okno 1000×700):

| model | czytanie STL | krawędzie i uproszczenie | ruch 1000×700 | ruch 500×350 | nieruchomy ×2 | drawVertices, samo przygotowanie |
|---|---|---|---|---|---|---|
| kula 200k (zamknięta) | 14 ms | 12 ms | 8,4 ms | 6,1 ms | 25 ms | 7,6 ms |
| teren 200k (otwarty, w ruchu 132 535) | 16 ms | 23 ms | 14,1 ms | 9,2 ms | 33 ms | 6,5 ms |
| teren 1M (w ruchu 173 563) | 66 ms | 86 ms | 16,4 ms | 11,4 ms | 78 ms | 6,8 ms |

**Na żywo** (Linux release z `--dart-define=FLUTCHAT_MODEL_STATS=true`, własny Xvfb 1280×800,
programowy OpenGL llvmpipe, pliki wysłane na serwer testowy do własnego pokoju):
- kula-200k.stl. Spoczynek przez 10 s: 0 klatek aplikacji, 0 klatek modelu, 0 tików CPU procesu.
  Przeciąganie przez 2 s: 100 klatek ruchu i 1 dokładna po zatrzymaniu. Klatka ruchu: mediana
  15,3 ms, p95 38,4 ms, najgorsza 46,2 ms (rozdzielczość spadła do ok. 450–590 px szerokości).
  Dokładny obraz 1280×631 rysował się 33,9 ms. Ramka aplikacji (llvmpipe): mediana 15,6 ms,
  p95 32,4 ms.
- teren-1m.stl (47,8 MB). Uwaga „Podczas obracania model jest uproszczony”. Klatka ruchu: mediana
  29,8 ms, p95 52 ms przy najniższej rozdzielczości 448×214. Dokładny obraz 1280×611: 75 ms.
- Na żywo czasy są ok. 2× dłuższe niż w benchmarku, także dla kuli. Maszyna nie była obciążona.
  Najbardziej prawdopodobna przyczyna to llvmpipe, który rysuje okno 60 razy na sekundę na
  procesorze równolegle z rysownikiem. Na prawdziwym GPU tego nie sprawdziłem.
- teren-200k.3mf: „100 × 100 × 17,91 cm · 200 978 trójkątów”. Klawiatura (widok z góry,
  przybliżenie, obrót) działa.
- Pamięć (RSS procesu):

  | moment | RSS |
  |---|---|
  | przed otwarciem modelu | 582 MB |
  | 5 cykli otwórz/zamknij teren-200k.3mf, po zamknięciu | 578–585 MB, bez wzrostu |
  | teren-1m otwarty | do 693 MB |
  | zaraz po zamknięciu teren-1m | 654 MB |
  | po dwóch kolejnych podglądach | 544 MB |

  Pamięć wraca po zamknięciu. Wątek silnika jest zamykany (`Isolate.kill`) razem z podglądem.
  Test sprawdza, że zamknięcie podglądu zwalnia silnik.
- Na żywo sprawdziłem też pliki: bomba.3mf (komunikat „po rozpakowaniu miałby ponad 600 MB”, RSS
  bez zmian), cykl.3mf, losowe.ply (uszkodzony), nan.stl („Pominięto 2…”),
  uszkodzony-naglowek.stl (pokazany sześcian i uwaga o obcięciu), kula.ply i szescian.3mf (mm).

## Decyzje

1. **Rysownik programowy z buforem głębi zamiast `Canvas.drawVertices`.** `drawVertices` nie ma
   bufora głębi, więc trzeba sortować trójkąty (malarz). Na przecinających się i długich
   trójkątach to sortowanie daje złe zasłanianie, co test pokazuje na modelu `longTriangles`.
   Poza tym `Vertices.raw` ma indeksy 16-bitowe (siatkę trzeba ciąć na kawałki), a samo
   przygotowanie danych i sortowanie zajmuje w wątku interfejsu 6–8 ms na 200 tys. trójkątów,
   zanim GPU w ogóle zacznie rysować. Rysownik w osobnym wątku robi całą klatkę ruchu 200k
   w 8–14 ms i nie zajmuje wątku interfejsu. Dzięki temu interfejs pozostaje płynny nawet wtedy,
   gdy obraz modelu nie nadąża. GPU dostaje jeden obraz.
2. **Cieniowanie płaskie.** Formaty rzadko mają spójne normalne wierzchołków (STL nie ma ich wcale).
   Płaskie cieniowanie pokazuje rzeczywistą geometrię jednakowo dla wszystkich formatów.
3. **Jednostka.** Tylko z 3MF (atrybut `unit`, a bez niego mm według specyfikacji). Dla STL,
   OBJ i PLY tekst mówi, że plik nie zapisuje jednostki, i nie zgaduje. Symbole jednostek „µm, mm,
   cm, m, in, ft” są takie same w obu językach (test zgodności ARB wymaga tych samych ramion).
4. **Oś pionowa** Z dla STL i 3MF, Y dla OBJ i PLY. Dotyczy tylko kamery, a wymiary zostają
   w osiach pliku.
5. **Domyślnie widok ukośny i krawędzie włączone.** Na jednolitym kolorze bryły krawędzie
   najlepiej pokazują kształt. Klawisz `E` i przycisk je wyłączają.
6. **Limity.** Plik 128 MB (w przeglądarce 32 MB), 4 mln trójkątów (1 mln), rozpakowany 3MF
   256 MB (64 MB), uproszczenie w ruchu od 200 tys. (60 tys.). Przy 4 mln trójkątów siatka po
   złączeniu zajmuje ok. 100 MB, a przy limicie przeglądarki ok. 25 MB.
7. **Upraszczanie przez grupowanie wierzchołków.** Jest szybkie (86 ms razem z krawędziami dla
   1M) i przewidywalne. Dokładny obraz zawsze rysuje pełną siatkę.
8. **Esc nie jest obsługiwany przez widok**, tylko przechodzi do strony podglądu, która zamyka
   podgląd tak jak w innych formatach.
9. **Strzałki w ikonach** to kierunek na ekranie, nie w tekście. Dlatego mają znacznik
   `rc-kierunek-ok` (jeden wspólny dla lewej i prawej).
10. W `preview_formats.dart` dopisałem tylko import i wpis formatu. `file_preview_page.dart`,
    `preview_load.dart` i `text/` są bez zmian.

## Czego nie sprawdziłem

- Przeglądarki na żywo. Zbudowała się, a ścieżkę „wątek interfejsu kawałkami” sprawdzają testy,
  w których silnik działa w wątku testu. Płynności w przeglądarce nie mierzyłem.
- Androida i iOS na żywo (APK się buduje), w tym dotyku na prawdziwym ekranie. Gesty sprawdzają
  testy widżetu.
- Prawdziwego GPU. Na żywo był tylko llvmpipe.
- Czytnika ekranu na żywo (Orca, TalkBack). Semantyka jest sprawdzona w testach.
- Gładzika. Szczypanie i przesuwanie obsługuje ten sam rozpoznawacz skali co dotyk, ale sesja Xvfb
  nie daje zdarzeń gładzika.
- Zgodności z plikami 3MF z innych programów (Cura, PrusaSlicer, Bambu). Zgodnie ze zleceniem
  używałem tylko plików z generatora. Rozszerzenia 3MF poza produkcyjnym `p:path` i kolorami
  (np. tekstury, belki, siatki wolumetryczne) są pomijane.
