# f49: podgląd tabel (csv, tsv, xlsx, ods)

Zakres: MED-15 (podgląd arkuszy i plików z danymi w tabeli).
Stan: **gotowe**. Braki i rzeczy niesprawdzone opisuję w punkcie 5.

Kod jest w `lib/src/preview/table/`. Format dochodzi do wspólnej listy w `preview_formats.dart`
(jedna pozycja, na początku listy, żeby csv i tsv trafiały do tabeli, a nie do podglądu tekstu).
Nowe zależności to tylko `archive` i `xml` (z listy zaakceptowanych; wcześniej były przechodnie).

## 1. Co działa

### Formaty

- **csv i tsv** (także `.tab` i typ z serwera, gdy plik nie ma rozszerzenia). Separator rozpoznany
  z pierwszych 100 rekordów (przecinek, średnik, tabulator, kreska pionowa; wygrywa ten, który daje
  stałą liczbę pól). Przycisk „Separator: X” zmienia go ręcznie. Cudzysłowy, `""` w polu, nowe
  wiersze w polu, CRLF. Kodowanie bierze się z istniejącego `text_charset.dart` (BOM, UTF-16,
  UTF-8, Windows-1250, ISO-8859-2) i da się je zmienić przyciskiem „Kodowanie: X”. Przełącznik
  „Tabela / Źródło” pokazuje surowy plik w istniejącym podglądzie tekstu (z jego szukaniem i
  kodowaniem). Plik binarny pod nazwą `.csv` (np. PNG) dostaje komunikat jak w podglądzie tekstu.
- **xlsx** (także `xlsm` i OOXML Strict). Wszystkie arkusze z danymi jako zakładki. Arkusze ukryte
  i „bardzo ukryte” są pokazane z dopiskiem „(ukryty)” kursywą; na start otwiera się aktywny arkusz
  z pliku, a gdy jest ukryty, pierwszy widoczny. Arkusze wykresów i makr są pomijane. Wspólne napisy
  (także z formatowaniem częściowym: pokazywany jest sam tekst, bez wymowy `rPh`), napisy w
  komórce, liczby, daty i godziny według formatu komórki (systemy 1900 i 1904, fikcyjny 29 lutego
  1900 jak w Excelu), procenty, waluty, sekcje formatu i warunki (`[>=1000]`), ułamki, notacja
  wykładnicza, skala `,`, wartości logiczne (PRAWDA/FAŁSZ po polsku), błędy (`#DIV/0!`, wyśrodkowane),
  zapisany wynik formuły (formuł nie liczę), scalenia, linki zewnętrzne komórek. Znaki `_xHHHH_`
  są rozkodowane.
- **ods**: arkusze (ukryte przez `table:display="false"` jak wyżej), typy wartości (float,
  percentage, currency, date, time, boolean, string, błąd z `calcext:value-type`), style liczb
  zamieniane na kody formatu Excela (liczby, grupowanie, dzielnik tysięcy `display-factor`, ułamki,
  notacja wykładnicza, procenty, waluty, daty, czas z `[h]`, sekcje z `style:map`), style kolumn,
  powtórzenia wierszy i kolumn (puste powtórzenia tylko przesuwają licznik, więc
  `number-rows-repeated="1048000"` nic nie kosztuje; komórki z treścią powtarzane do budżetu,
  kolumny najwyżej 1024 razy), scalenia (`number-columns/rows-spanned`), akapity, `text:s`,
  tabulatory, łamania wierszy, pierwszy link `text:a`. Komentarze, rysunki i formularze są
  pomijane. Daty ods liczę od 30 grudnia 1899 bez fikcyjnego dnia, więc działają też daty sprzed
  1900 (jak w LibreOffice).
- **xls** (stary format binarny) i **pliki z hasłem** (xlsx w kontenerze OLE z `EncryptedPackage`,
  ods z `encryption-data` w manifeście): komunikat „Ten plik … Otwórz go w innej aplikacji.”;
  przycisk „Otwórz w innej aplikacji” jest na pasku podglądu. Uszkodzony plik: komunikat, bez
  wyjątku. Makr nic nie uruchamia ani nie czyta; wykresów i obrazów też nie.

### Widok

- Siatka z nagłówkami kolumn (A, B, … XFD) i wierszy, zawsze widocznymi. Przewijanie w obu osiach
  (`TwoDimensionalScrollable`), rysowane są tylko widoczne komórki (jeden `RenderBox`, pamięć
  podręczna `TextPainter`). Paski przewijania w obu osiach.
- Szerokość kolumn dobrana do treści pierwszych 100 wierszy (4–40 znaków); zmiana przeciągnięciem
  granicy w nagłówku (kursor zmiany rozmiaru) albo Alt+←/→.
- Liczby i daty do prawej, tekst do lewej, błędy i wartości logiczne na środku. Tekst za szeroki
  ucina się na granicy komórki. Format liczb i dat według języka interfejsu (separator dziesiętny,
  grupowanie, nazwy miesięcy i dni z `intl`), formaty „systemowe” Excela (14, 22) jako krótka data
  danego języka.
- Zaznaczenie komórki lub zakresu: klik, Shift+klik, przeciągnięcie myszą, długie przytrzymanie na
  ekranie dotykowym, klik w nagłówek kolumny/wiersza, narożnik = całość, Ctrl+A. Ctrl+C i przycisk
  „Kopiuj” kopiują zakres z tabulatorami i nowymi wierszami (pola z tabulatorem/cudzysłowem w
  cudzysłowach), tak jak wkleja arkusz. Pasek pod siatką pokazuje adres i pełną treść zaznaczonej
  komórki (do zaznaczenia i skopiowania), dla zakresu „Zaznaczono A1:C3”.
- Szukanie: te same skróty co w podglądzie tekstu (Ctrl/Cmd+F, Enter i F3 dalej, Shift+Enter i
  Shift+F3 wstecz, Esc zamyka), bez rozróżniania wielkości liter, w pokazywanym tekście (czyli
  „1 234,50”, a nie „1234.5”). Najwyżej 10 000 trafień, z informacją.
- Zakładki arkuszy na dole; licznik „Wiersze: N, kolumny: M”.
- Linki: z linku komórki xlsx/ods albo z treści będącej adresem http/https/mailto pojawia się
  przycisk „Otwórz link …”, który idzie tą samą drogą co linki w wiadomościach (`content.onLink`, z
  ostrzeżeniem przy niezgodnym tekście). Nic z pliku nie jest pobierane samo.

### Dostępność

- Klawiatura: strzałki, Ctrl+strzałki (do pierwszego albo ostatniego wiersza lub kolumny), Home/End,
  Ctrl+Home/End, PageUp/Down; Shift z każdym z nich rozszerza zaznaczenie; Esc zamyka podgląd.
  Fokus trafia do siatki po wczytaniu i po zmianie arkusza.
- Czytnik ekranu: siatka to jeden węzeł z etykietą „Tabela” i wartością „B3: treść”; pasek treści
  komórki i komunikaty (obcięcie pliku, skopiowano, za duże do skopiowania) są w regionach na żywo
  z `container: true`.
- Okno 320 px przy skali tekstu 2 bez przepełnień (test). Siatka jest zawsze od lewej do prawej
  (jak w arkuszach), reszta ekranu idzie za kierunkiem języka.

## 2. Duże i złośliwe pliki

- Odczyt idzie w osobnym wątku (`compute`). Komórki są w tablicach typowanych (wiersz, kolumna,
  rodzaj, format, wartość: 16 B na komórkę), napisy w jednym ciągu z przesunięciami, csv jako
  przesunięcia pól w surowych bajtach (pole rozkodowane dopiero przy rysowaniu).
- Duże części zip (arkusze xlsx, wspólne napisy, `content.xml` i `styles.xml` ods) są
  rozpakowywane kawałkami w trakcie czytania: w pamięci jest okno około 1 MB wokół bieżącego
  elementu, a nie cały XML (dla ods z 200 tys. wierszy to 500 MB).
- Limity: 64 MB pliku (web 16 MB, wspólny limit podglądu), 6 mln komórek z treścią (web 1 mln),
  1 048 576 wierszy, 16 384 kolumny, 20 000 scaleń i linków, 20 000 pozycji w zip. Gdy plik ma
  więcej, pokazuję początek i informację „Arkusz jest za duży: widać tylko pierwsze N wierszy.”.
- Bomba zip: bajty po rozpakowaniu liczone w trakcie rozpakowywania (każdy zapis i każdy kawałek
  strumienia), nie z nagłówka; limit 1 GB na plik (web 192 MB), potem komunikat „za duży”. Test:
  64 MB zer z budżetem 8 MB i nagłówek z fałszywym rozmiarem. Uwaga: jeden kawałek 64 KB danych
  skompresowanych może się rozwinąć do około 66 MB naraz (tak działa dekoder `archive`).
- XML: własny skaner bajtów; DOCTYPE jest pomijany razem z encjami, rozwijane są tylko encje
  wbudowane i numeryczne, więc „miliard śmiechów” i encje zewnętrzne zostają tekstem, a nic nie
  jest pobierane. Małe części (workbook, rels, style xlsx) idą przez pakiet `xml` z limitem 16 MB.
- Uszkodzony XML albo zip: odczyt kończy się w miejscu błędu albo daje komunikat, bez wyjątku.
- Komórka w wierszu 1 048 576 (np. `XFD1048576`): przewinięcie i Ctrl+End działają (test).

### Pomiary

Maszyna deweloperska, `flutter test` (JIT, odczyt w wątku testu, czyli bez kopiowania między
wątkami), pliki wygenerowane skryptem: 200 000 wierszy × 20 kolumn (liczby, daty, tekst).

| plik | rozmiar | odczyt | szukanie (bez trafień) | tablice komórek | RSS po odczycie | szczyt RSS procesu |
|---|---|---|---|---|---|---|
| csv | 34 MB | 0,34 s | 4,5 s | 16 MB | +39 MB | 360 MB |
| xlsx (XML 184 MB po rozpakowaniu) | 20 MB | 2,6 s | 3,2 s | 51 MB | +219 MB | 471 MB |
| ods (XML 509 MB po rozpakowaniu) | 19 MB | 8,9 s | 3,2 s | 51 MB | +205 MB | 477 MB |

- Przed czytaniem kawałkami xlsx zajmował +409 MB (szczyt 720 MB), a ods w ogóle się nie otwierał
  (509 MB XML ponad ówczesny limit 384 MB).
- Szukanie w tle (`compute`) na tych plikach: wątek interfejsu zajęty 45–50 ms przy starcie
  (kopiowanie arkusza do wątku roboczego), potem najdłuższa przerwa pętli zdarzeń 6–7 ms, czyli bez
  zamrożenia. Wartości z próbek (np. „249 999,75 | 3.09.2028 | Gdańsk 5”) zgadzają się z
  generatorem.

### Sprawdzenie z LibreOffice

Skoroszyt 15 wartości × 27 formatów (liczby, grupowanie, procenty, wykładnicze, ułamki, daty,
czas, `[h]`, AM/PM, waluta, sekcje i warunki, skala, tekst), zapisany jako xlsx; LibreOffice
(osobny HOME) przekonwertował go do ods oraz oba pliki do csv „jak wyświetlono” (en-US). Mój odczyt
porównany z tym csv:

- xlsx: 302 z 405 komórek zgodne. Różnice to miejsca, w których Excel i LibreOffice się różnią, a
  ja trzymam się Excela: 35 dni przed 1 marca 1900 (Excel ma dzień 0 i 29 lutego 1900), 20 ujemnych
  i za dużych wartości z formatem daty (Excel pokazuje `####`, ja liczbę, LibreOffice datę albo
  `#FMT`), 20 ułamków (LibreOffice dopełnia spacjami, ja nie), 5 „Ogólnych” (Excel 10 cyfr
  znaczących), 5 sekund (Excel zaokrągla, LibreOffice ucina), jeden format z warunkiem i liczbą
  ujemną w drugiej sekcji (nie wiem, kto ma rację).
- ods napisany przez LibreOffice: 355 z 405 zgodne; różnice z tych samych grup (ułamki, `#FMT`,
  sekundy, „Ogólny”). To sprawdzenie znalazło trzy błędy, poprawione z testami: daty ods sprzed
  marca 1900, ułamki ods z częścią całkowitą i dzielnik tysięcy `display-factor`.

## 3. Decyzje

- Ukryte arkusze pokazuję z oznaczeniem zamiast je pomijać: podgląd ma pokazać, co jest w pliku,
  także to, czego autor nie chciał pokazywać. Ukryte wiersze i kolumny są pokazane zwyczajnie.
- Szerokości kolumn liczę z treści, a nie z pliku (szerokości z Excela w punktach i znakach źle
  przenoszą się na czcionkę aplikacji i skalę tekstu).
- Formatowanie częściowe tekstu, kolory, czcionki, obramowania: bez nich (pokazuję sam tekst).
- Wartości csv to surowy tekst; wyglądające na liczby są tylko wyrównane do prawej (bez
  przeformatowania, żeby nie zmieniać treści).
- Na web `compute` działa w tym samym wątku, więc limity są mniejsze (16 MB pliku, 1 mln komórek,
  192 MB po rozpakowaniu).
- Formuł nie liczę; brak zapisanego wyniku = pusta komórka.

## 4. Testy

- `test/preview/table_format_test.dart`: silnik formatów liczb i dat.
- `test/preview/table_readers_test.dart`: csv, xlsx, ods, limity, bomba zip, encje, stary xls,
  szyfrowanie, uszkodzenia, czytanie kawałkami (te same elementy przy kawałkach 1–64 B i oknie 8 B,
  zapamiętany tekst przy przesuwaniu bufora, arkusze większe od okna), szukanie i kopiowanie.
- `test/preview/table_preview_test.dart`: widżet (klawiatura, mysz, zmiana szerokości, semantyka,
  zakładki, szukanie, linki, wiersz 1 048 576, limit komórek, komunikaty problemów, separator i
  kodowanie, Tabela/Źródło, 320 px przy skali 2).
- `test/preview/table_golden_test.dart`: 10 goldenów (5 motywów × komputer i dotyk) w
  `test/preview/goldens/table/`, obejrzane.

Wyniki (lokalnie): `dart analyze` bez uwag; `flutter test -j 4 test/preview test/downloads
test/room/content test/l10n test/about`: 417 testów, wszystkie przechodzą (z tego tabele: 12 + 31 +
17 + 10); `tool/build.sh linux web`: oba OK.

## 5. Czego nie zrobiłem albo nie sprawdziłem

- Nie uruchamiałem aplikacji na żywo (zalogowanie, karta pliku w pokoju, przejście do podglądu);
  podgląd sprawdzają testy widżetów i goldeny.
- Nie mierzyłem na telefonie ani w buildzie release; pomiary są z `flutter test` na komputerze.
  Na web duży plik zatrzyma interfejs na czas odczytu (to samo dotyczy podglądu tekstu).
- Szukanie kopiuje arkusz do wątku roboczego przy każdym wyszukaniu (45–50 ms wątku interfejsu i
  chwilowo druga kopia w pamięci). Stały wątek trzymający arkusz byłby lepszy.
- Czytnik ekranu: sprawdzone drzewo semantyki w testach, nie TalkBack/NVDA/Orca.
- `table:null-date` z ods (inny dzień zero) jest pomijany; LibreOffice zapisuje go tylko na
  życzenie użytkownika.
- „Ogólny” w ods pokazuje 10 cyfr znaczących jak Excel (LibreOffice pokazuje więcej).
- Obrazy, wykresy, komentarze, walidacja danych, filtry, ukrywanie wierszy, zamrożone panele i
  kolory komórek nie są pokazywane.
