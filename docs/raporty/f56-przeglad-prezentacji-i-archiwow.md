# f56-przeglad-prezentacji-i-archiwow: niezależny przegląd prezentacji i spisu archiwów

Przegląd `lib/src/preview/presentation/` (pptx, odp), `lib/src/preview/archive/` (zip, tar,
tar.gz, gz) i zmian, które f52 wprowadził w `lib/src/preview/document/`. Poprawki z f53 i f54
nie są tu powtarzane.

Jak sprawdzano:

- **Prezentacje:** dwie talie zbudowane skryptem w LibreOffice (osobny profil) i zapisane
  jako odp, pptx i pdf: tytuły, poziomy list, dwie kolumny, slajd ukryty, tabele (także
  scalone), grupy, kształty obrócone, elipsa, odnośnik, notatki prelegenta z polami
  tekstowymi. Tekst modelu podglądu porównany slajd po slajdzie z `pdftotext`.
- **Archiwa:** pliki z `zip`, `tar` (GNU, posix, `-S`), `gzip -N` i modułów `zipfile` /
  `tarfile` Pythona: polskie nazwy w UTF-8 i CP852, zip64, wpisy bez katalogów, zdublowane
  nazwy, plik i folder o tej samej nazwie, daty 1960, 1980, 2050, 2107, pliki rzadkie,
  archiwa sklejone. Spis porównany z `unzip -l`, `zipinfo`, `tar tvf`, `gzip -lN`.
- **Wrogie pliki:** budowane ręcznie, każda próba z limitem czasu i twardym limitem pamięci
  (4 GB).

## 1. Co naprawiono (od najważniejszego)

Każda poprawka ma test, który na kodzie sprzed poprawki się wywraca albo przekracza limit
czasu (sprawdzone uruchomieniem na kopii kodu sprzed przeglądu).

1. **Notatki zapisane w zwykłym polu tekstowym znikały** (znana obserwacja). Pole tekstowe,
   kształt i grupa na stronie notatek idą teraz z notatkami w pptx i odp; pomijane są
   miniatura slajdu, nagłówek, stopka, data, numer, tekst zastępczy (`placeholder`) i
   kształty ukryte. Wynik zgodny z notatkami w pdf z LibreOffice.
2. **Cała prezentacja „uszkodzona” przez jeden kształt.** `a:xfrm` bez `a:off` / `a:ext`
   (zdarza się w plikach z generatorów) wywracał odczyt błędem typu. Kształt bez położenia
   bierze je z układu albo wzorca, jak pozostałe.
3. **Małe wrogie prezentacje zawieszały podgląd na minuty albo zajmowały gigabajty.**
   - tekst rozbity komentarzami XML na miliony kawałków (pptx i odp 24 KB): ponad 100 s
     (testy na starym kodzie 8 min), teraz 0,6 s; tekst zbierany w buforze zamiast
     kwadratowego sklejania;
   - element z milionami atrybutów: 11 s i 1,37 GB, teraz 0,28 s (najwyżej 1 mln atrybutów i
     16 mln znaków na część; część ponad limit pominięta, reszta pokazana);
   - ten sam slajd wskazany 10 000 razy (pptx): 43 s, ten sam wykres w 100 000 ramkach
     (odp): 55 s; teraz 6–8 s i komunikat „obcięty” po łącznym limicie 12 mln elementów i
     atrybutów na plik (na webie 4 mln).
4. **Długie notatki prelegenta zamrażały widok.** Notatki 12 mln znaków były jednym blokiem
   układanym w wątku interfejsu: otwarcie 49 s. Notatki dzielone są na bloki po najwyżej
   16 384 znaki i 64 akapity; nagłówek „Notatki prelegenta” tylko w pierwszym.
5. **Regresja w dokumentach: długi akapit dzielony kwadratowo.** Zmiana f52 w
   `DocBuilder.text` kopiowała resztę tekstu przy każdym podziale; akapit 15 mln znaków (docx)
   14,4 s, teraz całe czytanie mieści się w limicie testu 5 s. Miejsca podziału szukane w
   ograniczonym oknie.
6. **Grupa ukryta w pptx była pokazywana.** `cNvPr hidden="1"` na `grpSp` pomijane jak na
   pojedynczym kształcie (PowerPoint i LibreOffice jej nie pokazują).
7. **Wrogie archiwa: zawieszenie i ponad 4 GB.** tar.gz z tysiącami nazw pax po 1 MB: ponad
   100 s, wariant z głębokimi ścieżkami przerwany limitem 4 GB. Teraz najwyżej 64 mln znaków
   nazw, 1 mln węzłów i 8 mln części ścieżek (na webie 16 mln, 200 tys., 2 mln), potem „za
   dużo pozycji” z tym, co przeczytano: 3,4 s i 1,3 s / 408 MB.
8. **Złe nazwy, rozmiary i daty w zwykłych archiwach.**
   - stare zip z polskiego Windowsa (nazwy w CP852, bez flagi UTF-8): krzaczki z CP437; przy
     polskim interfejsie nazwy czytane jako CP852 (jak `unzip` w polskich ustawieniach);
   - tar z plikami rzadkimi (`tar -S`): GNU — bloki rozszerzeń brane za nagłówki, spis
     „obcięty”; pax — nazwa `GNUSparseFile.NNN/…` i rozmiar zapisanych danych. Teraz
     prawdziwa nazwa i rozmiar jak w `tar tvf`;
   - daty sprzed 1970 i po 2038: zip z polem UT pokazywał 1960 jako 2096, tar z ujemną datą
     (zapis base-256) — zły rok; czas spoza zakresu dat wywracał budowę wiersza
     (`RangeError`). Teraz zgodnie z `zipinfo` / `tar tvf`, czas spoza zakresu bez daty;
   - gz z polską nazwą w nagłówku (`gzip -N`): nazwa czytana jako Latin-1; teraz UTF-8, a
     gdy nie pasuje — Latin-1;
   - zip64 z doklejonym początkiem (archiwum sklejone, samorozpakowujące się): „uszkodzone”;
     rekord zip64 szukany też tuż przed lokalizatorem, jak w `unzip`.

## 2. Co świadomie zostawiono

- **gz z wieloma członami** (sklejone `cat a.gz b.gz`, bgzip): pokazujemy nazwę z pierwszego
  nagłówka i rozmiar z ostatniego ISIZE (w próbce 7 B, `gzip -l` podaje 9 B). Liczenie
  całości wymaga rozpakowania wszystkich członów; spis pokazuje jeden plik, więc zostawiono
  zasadę „tylko pierwszy człon” z f52.
- **CP852 tylko przy polskim interfejsie.** Zgadywanie strony kodowej po treści nazw byłoby
  zawodne; w innych językach zostaje CP437 jak w specyfikacji zip.
- **Łączny limit 12 mln (web 4 mln) elementów** może obciąć bardzo dużą, ale uczciwą
  prezentację; zwykłe talie mają setki tysięcy. Komunikat „obcięty” mówi o tym wprost.
- **Przypis z ogromną treścią** w dokumentach (jeden blok) — sprzed f52, poza zakresem.

## 3. Czego nie sprawdzono

- Tylko z czytania kodu: `mc:AlternateContent` na stronie notatek pptx mógłby dać ten sam
  tekst dwa razy (nie spotkany w plikach z LibreOffice); kształty ukryte i `draw:a` na
  stronie notatek odp.
- Pliki z PowerPointa i Keynote'a (wzorcem był LibreOffice i pliki ręczne).
- Widok na webie i na urządzeniach: limity webowe sprawdzone tylko testami na maszynie
  wirtualnej Darta, nie w przeglądarce.
- Archiwa zip zaszyfrowane, z podpisem cyfrowym i wieloczęściowe (`.z01`).
