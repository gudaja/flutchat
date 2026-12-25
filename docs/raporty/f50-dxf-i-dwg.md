# f50-dxf-i-dwg: podgląd rysunków DXF i miniatura DWG (MED-19, MED-20)

Gałąź `pc2/f50-dxf-i-dwg`. Własny czytnik DXF (tekstowy i binarny) z widokiem kafelkowym oraz
miniatura z pliku DWG. Bez nowych bibliotek i bez kodu GPL: czytnik powstał na podstawie
publicznej dokumentacji DXF (kody grup, sekcje, OCS, NURBS), a miniatura na podstawie opisu
nagłówka DWG (adres obrazu podglądu).

## Commity

| Commit | Zakres |
|---|---|
| `2ccc62b9` Podgląd DXF i miniatura DWG: czytnik, budowanie, widok i testy | punkty 1–6 |
| `ff680cbb` Testy miniatury DWG i widoku, fokus skrótów na stronie | 2, 5, 6 |
| `c0766c26` Tło jak motyw, kontrast kolorów, goldeny | 2, 6 |
| `c35a30ad` Długie łamane w kawałkach, skrypt plików próbnych | 3, 7 |
| `c53a565d` Kafelki jako tekstury, pomiar w wydaniu release | 3 |
| `6bae55d3` Tekstury w pikselach urządzenia, wyrównane do siatki | 3 (z próby na żywo) |
| `d57cf26e` Koniec pętli klatek przy widoku na granicy kafelków | 3 (z próby na żywo) |
| `f0e1dd4f` Zgodność z testami architektury | bramka |

## Co działa

Kod w `lib/src/preview/drawing/`. Wspólne pliki zmienione tylko w niezbędnym zakresie:
- w `preview_formats.dart` dopisane dwa formaty (import i wpis na liście);
- w ARB pl/en dodana grupa `drawing*`/`dwg*` po `previewImageShow`;
- pliki l10n wygenerowane przez `flutter gen-l10n`.

1. **Czytnik DXF**
   - `dxf_tags.dart`: strumieniowy tokenizer tekstu i formatu binarnego (`AutoCAD Binary DXF`,
     kody 1- i 2-bajtowe).
   - Kodowanie: UTF-8 od AC1021; wcześniej `$DWGCODEPAGE`, z tablicami stron kodowych
     generowanymi przez `tool/gen_dxf_codepages.py`. Obsługiwane `\U+XXXX`.
   - `dxf_reader.dart`, `dxf_entities.dart`: sekcje HEADER, TABLES (warstwy, rodzaje linii,
     style, VPORT), BLOCKS, ENTITIES i OBJECTS (układy).
   - Elementy: LINE, CIRCLE, ARC, ELLIPSE, LWPOLYLINE i POLYLINE z R12 (łuki `bulge`, szerokość
     stała i zmienna, siatki polyface i M×N jako krawędzie), SPLINE (NURBS i same punkty dopasowania),
     TEXT, MTEXT (formatowanie: `\P \L \O \K \H \C \f \S`, wyrównanie, szerokość ramki), ATTRIB
     i ATTDEF, INSERT i MINSERT (zagnieżdżenie, skala, obrót, szyki), HATCH (pełne, wzory z pliku,
     krawędzie łukowe, eliptyczne i splajnowe, wyspy), SOLID, TRACE, 3DFACE, POINT, LEADER,
     DIMENSION (z bloku geometrii `*D`), XLINE, RAY, VIEWPORT.
   - Kierunek wyciągnięcia 210/220/230 i OCS według „arbitrary axis algorithm”.
   - Warstwy wyłączone i zamrożone; kolor z indeksu ACI, prawdziwy kolor (420), JakWarstwa
     i JakBlok; rodzaje linii z tablicy LTYPE (z `$LTSCALE` i skalą elementu); grubości
     z 370, JakWarstwa i JakBlok.
   - Każdy pominięty albo uszkodzony element jest liczony i wymieniony pod paskiem, np.
     „Pominięto 3 elementy: MESH ×2, uszkodzony ×1”.
   - Wczytywanie idzie w osobnym isolate (`compute`). Na web w kawałkach z oddawaniem pętli
     (`DrawingWork`, `pacer`).
2. **Budowanie** (`drawing_builder.dart`)
   - Rozwijanie bloków iteracyjnie, z wykrywaniem cykli.
   - Wspólna reprezentacja krzywych NURBS (łuki jako wymierne kwadratowe) i tesselacja
     z tolerancją 0,3 px dla bieżącej skali (`drawing_curves.dart`).
   - Drzewo k-d kafelków: początek kafelka w podwójnej precyzji, dane względem niego we float32.
     Dzięki temu duże współrzędne nie drżą.
3. **Widok** (`drawing_preview.dart`, `drawing_painter.dart`)
   - Przesuwanie (mysz, palec, strzałki), powiększanie względem kursora (kółko) i środka gestu
     (dwa palce), przyciski i klawisze `+ − 0`.
   - Lista warstw z włączaniem i z opisem stanu z pliku (klawisz `L`).
   - Jasne i ciemne tło (klawisz `B`). Na start tło idzie za motywem, a kolor 7 zmienia się
     razem z tłem.
   - Wymiary całości z jednostką z `$INSUNITS`. Bez jednostki pasek mówi „jednostka
     nieokreślona w pliku”.
   - Układy (przestrzeń papieru z rzutniami) jako zakładki („Model”, „Arkusz 1”…,
     PageUp/PageDown).
   - Fonty SHX zastąpione krojem mono z motywu; `%%c`, `%%d`, `%%p` jako Ø, °, ±.
4. **Miniatura DWG** (`dwg_thumbnail.dart`, `dwg_preview.dart`)
   - Wersja z sześciu pierwszych znaków („Rysunek DWG z AutoCAD 2018 (AC1032)”).
   - Miniatura z adresu w nagłówku: BMP bez nagłówka pliku (dokładany), PNG. WMF pomijany.
   - Położenie i rozmiary są sprawdzane przed użyciem.
   - Wyjaśnienie, że to tylko miniatura, z odesłaniem do „Zapisz” i „Otwórz w innej aplikacji”.
     Gdy miniatury nie ma, komunikat mówi to wprost.
5. **Dostępność**
   - Opis dla czytnika ekranu: nazwa, wersja, wymiary, liczba elementów i warstw.
   - Wszystkie działania dostępne z przycisków (z podpowiedziami i skrótami) i z klawiatury.
   - Esc zamyka najpierw listę warstw, potem podgląd.
   - Komunikaty w regionach na żywo z `container: true`.
   - Sprawdzone przy szerokości 320 i tekście ×2. Cele dotykowe 48 px, przy myszy 24 px
     (WCAG 2.5.8).
   - Kolory z pliku o kontraście z tłem poniżej 3:1 (WCAG 1.4.11) są przesuwane w stronę koloru
     pierwszoplanowego, np. niebieski na ciemnym tle i żółty na białym.

## Wyniki testów

- `tool/check.sh --golden`: **wszystkie kroki OK**: pub get, format, analyze, testy flutchat
  i pakietów `rc_core`, `rc_data`, `rc_e2ee`, `rc_realtime`, `rc_rest`, `rc_ui`. Przebieg po
  commicie `f0e1dd4f`; potem usunięty jeszcze tylko omyłkowo dodany plik pomocniczy
  `zz_debug_test.dart`.
- Testy w `test/preview/drawing/`:
  - `drawing_curves_test.dart`: punkty łuków, elips, `bulge` i splajnów liczone niezależnie
    od czytnika, z wzorów zamkniętych i algorytmu de Boora;
  - `drawing_reader_test.dart`: tokenizer, kodowania, elementy, OCS, kolory, warstwy, układy,
    jednostki, geodezja;
  - `drawing_hard_test.dart`: ucięte i losowe bajty, mutacje, NaN, cykle bloków, zagnieżdżenie
    wykładnicze, ogromne szyki, splajn z milionem węzłów, limity, anulowanie;
  - `dwg_thumbnail_test.dart`: dekodowanie BMP i PNG, WMF, uszkodzone adresy;
  - `drawing_preview_test.dart`: gesty, klawiatura, warstwy, zakładki, zero klatek
    w spoczynku, budżet klatki, zwalnianie pamięci, gęstość ×2, granica kafelków, dostępność,
    Esc, DWG;
  - `drawing_golden_test.dart`: 10 goldenów (5 motywów × desktop i dotyk), obejrzane.
- Każda poprawka zachowania ma test, który bez niej nie przechodzi. Sprawdziłem to cofnięciem
  zmiany dla: geodezji, kreskowania, `_select`, fokusu na stronie, tekstur ×2 i granicy
  kafelków.
- Fuzzing (tymczasowy, nie w repo): około 480 tys. mutacji próbek, 0 wyjątków i 0 zawieszeń.
  Najwolniejszy przypadek trwał około 2,5 s (milion wstawień przy limicie wierzchołków).
- Wydania: `flutter build linux --release`, `flutter build web --release` i
  `tool/build.sh apk-release` (50 MB) zbudowane po ostatniej zmianie kodu.

## Próba na żywo (Linux release)

Próba szła na własnym Xvfb, z odizolowanymi HOME, XDG i szyną sesji z
`test/helpers/linux_session_bus.conf`. Do tego serwer testowy z własnymi kontami i pokojem,
usuniętymi po próbie.

Wysłałem pliki z `tool/gen_drawing_samples.py` i otworzyłem je z kart plików w rozmowie:
- `duzy_200k.dxf`:
  - przesuwanie, kółko, `0`, `L`, `B`;
  - Esc najpierw zamknął warstwy, potem podgląd.
- `geodezja.dxf`: powiększenie ×20000 w okolicy (7 512 000, 5 543 000) m.
- `r12_cp1250.dxf`: „Zażółć gęślą jaźń Ø20” z CP1250 i łuk `bulge`.
- `losowy.dxf`: „rysunek jest pusty” oraz komunikat o pliku urwanym albo uszkodzonym.
- `rysunek_png.dwg`, `rysunek_bmp.dwg`: miniatura, wersja i wyjaśnienie.
- `rysunek_bez.dwg`: komunikat o braku miniatury.

Próba znalazła dwa błędy, oba poprawione z testami:
- **Rozmyte linie.** Tekstury kafelków powstawały w pikselach logicznych, więc na ekranach ×2–3
  byłyby rozmyte. Do tego ułamkowe przesunięcie rozmywało je filtrowaniem. Teraz tekstury
  powstają w pikselach urządzenia, a w spoczynku są kopiowane piksel w piksel. Zielona linia na
  ciemnym tle: szczyt (20,171,25) przed poprawką, (8,222,10) po niej.
- **Pętla klatek.** Po dużym powiększeniu widok wychodził poza kafelek, a przycięty obraz
  „okolic widoku” nigdy go nie pokrywał. Tekstura budowała się w każdej klatce (aplikacja
  zużywała ~1000% CPU w spoczynku), a sąsiedni kafelek zostawał z rozmytą teksturą z innej
  skali. Po poprawce w spoczynku jest 0,5% CPU, a obie linie są ostre.

## Pomiary

Wydanie release. Xvfb bez GPU, Impeller OpenGLES na llvmpipe, okno 1280×720. Punkt wejścia
`tool/drawing_perf.dart` w każdej klatce przesuwa rysunek (4 s), powiększa i pomniejsza (4 s),
przesuwa po powiększeniu ×20 (2 s), potem stoi. Czasy z `FrameTiming`.

| Plik | Wczytanie | Przesuwanie | Powiększanie | Po ×20 | Spoczynek 0–3 s / 3–6 s |
|---|---|---|---|---|---|
| `duzy_200k.dxf` (200 tys. odcinków, 7,1 MB) | 189 ms | 46 kl./s, budowanie p50 0,5 ms, raster p50 13 ms | 43 kl./s | 18 kl./s, całość p50 48 ms, p90 206 ms | 0 / 0 klatek |
| `geodezja.dxf` | 117 ms | 49 kl./s | 46 kl./s | 40 kl./s | 3 / 0 (dopracowanie tekstur) |
| `r12_cp1250.dxf` (2 elementy, odniesienie) | – | 46 kl./s, raster p50 16 ms | 45 kl./s | 42 kl./s | 0 / 0 |

- Przed teksturami rysunek 200 tys. odcinków miał 800 ms rasteryzacji na klatkę (1 kl./s).
  Teraz przesuwanie i powiększanie dorównują rysunkowi z dwoma elementami. Na llvmpipe sufit
  wyznacza programowe GL samego okna: około 46–50 kl./s także dla pustego rysunku.
- Przesuwanie po powiększeniu ×20 jest wolniejsze, bo programowe GL buduje nowe tekstury
  okolic widoku. Na GPU to kosztuje ułamek tego czasu, ale tego nie mierzyłem.
- Budowanie klatki po stronie Darta: p99 ≤ 1,5 ms.
- Pamięć (VmRSS):
  - przed otwarciem około 280 MB, po wczytaniu 200 tys. odcinków około 410 MB, z rysunkiem
    około 830 MB;
  - przy 5 kolejnych otwarciach i zamknięciach RSS rośnie coraz wolniej (911 → 965 → 983 →
    989 → 995 MB), więc nie ma przecieku;
  - RSS nie spada po zamknięciu, bo silnik i llvmpipe trzymają pulę. Test sprawdza, że
    zamknięcie zwalnia wszystkie obrazy kafelków (`DrawingRenderer.live`, `cached`).
- Czytnik w debug (test): `duzy_200k` 105 ms, binarny 42 ms, `splajn_1m` 345 ms (odrzucony
  limitem), `zagniezdzone` 540 ms (do limitu).

## Decyzje

- **Limity.**
  - Plik do 64 MB (web 16 MB).
  - `DrawingLimits`: 4 mln wierzchołków, 1 mln wstawień, głębokość 64, splajn 200 tys.
    punktów, kreskowanie 200 tys. odcinków i 20 tys. linii wzoru, tekst 10 tys. znaków. Na
    web limity są czterokrotnie niższe.
  - Po przekroczeniu widać część rysunku z komunikatem „Rysunek przekracza limit podglądu:
    widać tylko część. Całość otworzysz w innej aplikacji.”, a pominięte elementy są
    policzone.
- **Uszkodzone dane.**
  - Nieczytelna liczba czyni element błędnym (liczonym jako uszkodzony), zamiast cicho
    stawać się zerem.
  - Brak `EOF` oznacza plik ucięty.
- **Renderer.**
  - Kafelki są rasteryzowane do tekstur (`Picture.toImageSync`): cały kafelek do 2048 px,
    większy tylko okolice widoku do 4096 px, jeszcze większy jako obraz wektorowy okolic.
  - W trakcie zmiany skali używane są tekstury z bliskiej skali (×¼–×4). Po 150 ms spokoju
    jedna klatka dopracowuje je w dokładnej skali.
  - Budżety na klatkę: 10 ms, 15 tys. wierzchołków, 3 mln pikseli. Pamięć tekstur 128 MB
    (web 96 MB), LRU.
- **Długie łamane** są dzielone po 512 punktów, żeby kafelki dało się pomijać. Ciągłość wzoru
  linii przerywanej zaczyna się od nowa co 512 punktów.
- **Wypełnienia** idą pod liniami. Gradient jest rysowany jako jednolite wypełnienie, a zbyt
  gęsty wzór kreskowania jako sam obrys.
- **Teksty.**
  - Obrót MTEXT w stopniach (kod 50), kierunek z 11/21, gdy jest.
  - ATTDEF w blokach ukryty (widać tylko ATTRIB), poza blokami pokazany.
  - Tekst niższy niż 1,5 px jest pomijany jako nieczytelny.
- **Format binarny.** Kody 280–289 mają w niektórych plikach 1 bajt, a w innych 2. Czytnik
  wybiera wariant, przy którym następny kod grupy jest poprawny.
- **Zamrożona warstwa wstawienia** ukrywa cały blok. Wyłączona ukrywa tylko elementy
  z warstwy 0.
- **Rzutnie** obsługują widok z góry, skalę i przycięcie prostokątem. Obrót rzutni (twist)
  jest liczony, ale niesprawdzony na prawdziwym pliku. Rzutni z perspektywą i przycięciem
  wielobokiem nie ma.
- **DWG: „Zapisz” i „Otwórz w innej aplikacji”** są wskazane w tekście wyjaśnienia, bo
  przyciski już są na pasku strony podglądu. Dzięki temu wspólne pliki zostały bez zmian.
- **Tło** na start idzie za jasnością motywu. Przełącznik `B` zmienia tylko tło rysunku.
- **Testy architektury.** Kolor z pliku rysunku (`fileColor`) i styl tekstu rysunku (kolor
  i wysokość z pliku) mają uzasadnione wyjątki `rc-token-ok`. Kierunek tekstu rysunku ltr ma
  wyjątek `rc-kierunek-ok`, bo położenie wyznacza punkt wstawienia z pliku, a nie język.
- **Narzędzia.** Próbki generuje `tool/gen_drawing_samples.py` (sama biblioteka standardowa).
  `ezdxf` i LibreCAD nie są zainstalowane. FreeCAD jest, ale go nie użyłem: wersja snap pisze
  do katalogu domowego użytkownika, poza izolacją. Cudzych rysunków nie pobierałem.

## Czego nie zrobiono

- Pozostałe typy elementów (np. 3DSOLID, REGION, BODY, MESH, IMAGE, WIPEOUT, MLINE, TABLE,
  MULTILEADER) nie są rysowane. Pasek liczy je z nazwą typu. Xrefy są liczone osobno
  z opisem, że to odwołanie do innego pliku.
- Kształty i teksty w definicjach rodzajów linii (kod 74 w LTYPE): zostają same kreski.
- Sekwencje MTEXT `\M+` (znaki dwubajtowe stron kodowych azjatyckich).
- Grubość linii w jednostkach papieru według skali wydruku: grubości są w pikselach ekranu
  (1 mm = 3,78 px, najwyżej 8 px).
- `docs/BACKLOG.md` (MED-19, MED-20) nie odhaczony: plik wspólny, zostawiam scalającemu.

## Czego nie sprawdzono

- Wydajności na prawdziwym GPU: pomiary pochodzą z llvmpipe na Xvfb.
- Na żywo na web, Androidzie, iOS, Windows i macOS. Web i APK tylko się budują, a ścieżka
  web jest przetestowana jednostkowo (wczytywanie w kawałkach).
- Prawdziwych plików z AutoCAD-a, BricsCAD-a czy LibreCAD-a: wszystkie próbki pochodzą
  z mojego generatora, zgodnie z zakazem pobierania cudzych rysunków.
- Rzutni z obrotem i rysunków z blokami dynamicznymi (anonimowe bloki `*U` są czytane jak
  zwykłe, ale bez próby na prawdziwym pliku).
- Czytnika ekranu na żywo (Orca, TalkBack): semantyka jest sprawdzona tylko testami.
