# f54-przeglad-tabel-i-rysunkow: niezależny przegląd podglądu tabel i rysunków

Przegląd `lib/src/preview/table/` (csv, tsv, xlsx, ods) i `lib/src/preview/drawing/` (DXF,
miniatura DWG) po f49, f50 i f53. Poprawki z f53 (szerokości kolumn, ucięte liczby, przyciski
wyszukiwania, grubość linii DXF w Impeller, `TableZip.read`) nie są tu powtarzane.

Jak sprawdzano:

- **Tabele:** xlsx z 33 wartościami w 48 kodach formatu (plus wariant 1904) i ten sam arkusz
  zapisany przez LibreOffice jako ods; LibreOffice (osobny profil) eksportował oba do csv
  „jak wyświetlono”, porównanie komórka po komórce z modelem podglądu. csv w UTF-8 (z BOM i
  bez), UTF-16 z BOM, UTF-16BE bez BOM, cp1250 porównane z modułem `csv` Pythona.
- **Rysunki:** 37 przypadków DXF zapisanych przez ezdxf (łuki przez zero, OCS z normalną -Z,
  wybrzuszenia ujemne i pełne koło, elipsy, splajny wymierne i okresowe, bloki obrócone,
  z ujemną i nierówną skalą, zagnieżdżone, MINSERT, wymiary, kreskowania z wyspami i
  krawędziami łuków, elips i splajnów). Odcinki po spłaszczeniu porównane z wzorcem z ezdxf
  (narzędzie użyte jak LibreOffice, nic nie skopiowane): zgodne co do 0,05 jednostki.
- **Wrogie pliki:** budowane ręcznie, każda próba z limitem czasu, a próby z pamięcią z
  twardym limitem pamięci; maxRss procesu testów (sam proces bez pliku ok. 830 MB).

## 1. Co naprawiono (od najważniejszego)

Każda poprawka ma test, który na kodzie sprzed poprawki się wywraca albo przekracza limit
czasu (sprawdzone uruchomieniem na starym kodzie).

1. **Mały plik ods zajmował ponad 20 GB pamięci.** Jedna komórka z milionami
   `<text:s text:c="1000"/>` (0,5 MB pliku). Tekst komórki ma teraz najwyżej 32 768 znaków z
   wielokropkiem (`maxCellChars`, `CellTextBuffer`); to samo dla xlsx (wspólne napisy,
   przebiegi, `<is>`, `<v>`). Teraz 834 MB, 18 s (czas w większości na rozpakowanie i XML).
2. **Wrogie xlsx i ods: gigabajty i zawieszenia.**
   - jeden element XML 400 MB spakowany do 400 KB albo wartość `<v>` przypięta w buforze:
     bufor czytnika rósł do 1,1–1,9 GB; teraz element ponad 16 MB (`maxTableXmlTokenBytes`)
     to „za duży” po 0,4 s;
   - setki milionów pustych `<si/>`: 1,2 GB tablicy; teraz najwyżej 16 mln napisów i 128 mln
     znaków (na webie 2 mln i 32 mln), potem „za duży”;
   - `number:display-factor="Infinity"` w ods: pętla bez końca;
   - `decimal-places` / `min-integer-digits` rzędu miliarda: gigabajtowy kod formatu;
   - setki tysięcy `table:table-column` ze stylem: szukanie stylu kolumny po kolei;
   - `<v>` z tysięcy kawałków sklejany kwadratowo.
3. **Wrogi DXF: gigabajty i minuty.**
   - kreskowanie z 500 tys. pełnych łuków (20 MB): 25 s i 6,1 GB, zanim limit wierzchołków
     je odrzucał; teraz obrys liczony tylko do limitu: 1,3 s, 464 MB;
   - kreskowanie wzorem po zygzaku 200 tys. krawędzi (3,7 MB): ponad 4,5 min i ponad 12 GB
     (przerwane limitem pamięci); przecięcia z liniami wzoru liczone przed budową kubełków,
     ponad limit od razu obrys: 0,55 s;
   - tysiące napisów z kodami `%%nnn` (20 MB): 15,5 s, teraz 0,25 s (każdy kod kopiował
     resztę napisu do wyrażenia regularnego).
4. **Rysunek daleko od zera z jednym elementem przy zerze tracił szczegóły (zły obraz).**
   Punkty kafelka są w float32 względem jego środka; mapa w PL-2000 z zabłąkaną linią w
   (0, 0) trafiała do jednego kafelka z dokładnością pół metra (we współrzędnych 1e8 odcinki
   0,25 stawały się punktami). Kafelek, którego połowa jest ponad 100 razy mniejsza od
   całości, jest dzielony dalej (najwyżej 4096 dodatkowych podziałów na przestrzeń). Próbki z
   `tool/gen_drawing_samples.py` mają tyle samo kafelków co przedtem, czasy bez zmian.
5. **Miniatura DWG: PNG o ogromnych wymiarach.** DWG 250 KB z miniaturą PNG 16000 × 16000
   dekodował się do gigabajta pikseli (maxRss 2,4 GB w teście dekodera). Wymiary z IHDR mają
   ten sam limit 4096 co BMP; inaczej miniatura uszkodzona (BMP obok nadal pokazywany).
6. **Długa komórka zamrażała widok tabeli.** Pole csv z niezamkniętym cudzysłowem to cała
   reszta pliku; po zaznaczeniu pasek treści układał je w wątku interfejsu (1 mln znaków 47 s,
   4 mln ponad 10 min). Pasek i opis dla czytnika ekranu pokazują najwyżej 10 000 znaków z
   wielokropkiem (346 ms); kopiowanie bierze całość jak dotąd.
7. **Złe liczby i czasy w zwykłych arkuszach (porównanie z LibreOffice).**
   - zaokrąglenie od wartości binarnej: 2,675 → 2,67, 0,285 jako `0%` → 28%,
     99 999,995 → 99 999,99; teraz od zapisu 15 cyframi jak w arkuszach (2,68, 29%,
     100 000,00);
   - `# ?/100`, `?/10`: sama część całkowita zamiast ułamka;
   - zapis inżynierski: 1e15 jako 1000,0E+12 zamiast 1,0E+15 (xlsx), ods bez
     `exponent-interval`;
   - `[mm]:ss` w ods pokazywało minuty w godzinie zamiast narastających; `[hh]:mm` i `[mm]`
     bez dwóch cyfr; ujemny czas narastający ods: -0,01 dnia to 0:45:36 zamiast -0:14:24;
   - `AM/PM` po polsku jako „a”/„p”; teraz jak w kodzie formatu;
   - kod formatu dłuższy niż 1024 znaki traktowany jak ogólny (sklejanie było kwadratowe).

   Różnice z LibreOffice spadły z 419 do 308 (xlsx) i z 287 do 138 (ods) na 1584 komórkach;
   pozostałe są opisane w punkcie 2.

## 2. Co świadomie zostawiono

- **Pozostałe różnice formatów z LibreOffice:** daty przed 1 marca 1900 (Excel liczy
  nieistniejący 29 lutego, LibreOffice nie: pokazujemy jak Excel), skrócone nazwy miesięcy
  (`sty` z ustawień regionalnych, LibreOffice w eksporcie `I`), `#.##` dla liczby całkowitej
  („1,” jak Excel, LibreOffice „1”), wyrównanie ułamków spacjami, ogólny format z 10 cyframi,
  liczby ujemne i ogromne z formatem daty (LibreOffice pokazuje `###`), zaokrąglenie sekund
  przy części ułamkowej. To kwestie wyświetlania, nie złe wartości.
- **Komórka ods z milionami spacji** jest teraz mała, ale czytanie trwa 18 s (pętla po
  elementach `text:s` mimo pełnego bufora). Pominięcie już przy pełnym buforze to zmiana w
  czytniku wspólnym z dokumentami; nie wpływa na pamięć.
- **DXF:** szerokie polilinie rysujemy obrysem (ezdxf środkiem), kreskowanie wzorem
  porównane tylko co do obrysu; splajn okresowy liczymy jako okresowy (ezdxf jako zaciśnięty;
  nasz punkt startowy sprawdzony ręcznie wzorem jednorodnego B-splajnu).
- MTEXT `\H10x;` powtórzone setki razy daje nieskończoną wysokość przebiegu, ale malarz
  przycina wysokość do 20 razy; bez skutku dla obrazu i pamięci.

## 3. Czego nie sprawdzono

- Tylko z czytania kodu: kąt obrotu MTEXT (kod 50) w stopniach i kierunek łuków kreskowania
  zgodnych z zegarem (oba zgodne z ezdxf na próbkach, ale nie z plikami z AutoCAD-a).
- Nie porównywano z KiCad (`kicad-cli`); wzorcem było ezdxf.
- Rysowanie kafelków po podziale z punktu 1.4 sprawdzone na danych modelu i w testach
  złotych bez zmian, nie na ekranie urządzenia.
- Miniatury DWG z prawdziwych plików AutoCAD-a (tylko pliki z generatora i ręczne).
- Pliki xlsx z Excela (wzorcem był LibreOffice; xlsx zapisywane skryptem i przez LibreOffice).
