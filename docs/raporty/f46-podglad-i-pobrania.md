# f46: podgląd plików, tekst i kod, menedżer pobrań

Zakres: MED-12 (ekran podglądu pliku), MED-13 (tekst i kod, Markdown), SYS-09 (menedżer pobrań).
Stan: **gotowe**. Braki i rzeczy niesprawdzone opisuję niżej.

## 1. Co działa

### Ekran podglądu (MED-12)

- Dotknięcie karty pliku w wiadomości albo wiersza na liście plików pokoju otwiera podgląd, jeśli
  format jest obsługiwany. Inne pliki działają jak dotąd (pobierz, otwórz). Karta z podglądem jest
  celem dotyku i klawiatury z etykietą „Podgląd pliku X”.
- Pasek: nazwa, rozmiar, „Zapisz” (z postępem i przerwaniem, wspólne pobieranie z kartą),
  „Otwórz w innej aplikacji” (bez zmian w regułach dla plików wykonywalnych), „Pokaż w folderze”
  po zapisie na komputerze, „Zamknij”. Nie ma „Udostępnij”: w aplikacji nie ma biblioteki do
  udostępniania, a zlecenie zabrania nowych.
- Okno na cały ekran, na komputerze i na telefonie, jak przeglądarka obrazów.
- Wczytywanie z postępem i „Anuluj”. Błędy z „Ponów”: brak sieci, brak uprawnień (401/403), plik
  usunięty z serwera (404/410), uszkodzony plik z pokoju szyfrowanego.
- Rodzaj pliku rozpoznaje rozszerzenie i treść, nie typ z serwera. Znane formaty binarne (PNG,
  JPEG, PDF, ZIP, ELF…) po sygnaturze nie trafiają do podglądu tekstu, nawet z rozszerzeniem `.txt`.
- Treść bierze się tylko na żądanie: z pamięci podręcznej, kopii archiwum (ARC-03) albo pliku już
  zapisanego na dysku (podgląd z listy pobrań).
- Limit: 64 MB (w przeglądarce 16 MB). Większy plik dostaje komunikat z rozmiarem i obejściem
  („Zapisz” albo „Otwórz w innej aplikacji”) i nie jest pobierany.
- Pokoje szyfrowane: treść odszyfrowana tylko w pamięci (`MediaLoader.loadDecrypted`); na dysku
  zostaje szyfrogram w pamięci podręcznej, jak dotąd. „Otwórz w innej aplikacji” z podglądu zapisuje
  treść do `flutchat-open` w katalogu tymczasowym, który jest czyszczony przy wylogowaniu i przy
  starcie, tak jak pozostałe pliki do otwarcia.
- Dostępność: Esc zamyka, fokus wraca na kartę pliku. Stan wczytywania, błędy i wynik szukania są
  w regionach na żywo (`container: true`). Działa szerokość 320 px przy skali tekstu 2.

### Tekst i kod (MED-13)

- Rozszerzenia: txt, log, csv, tsv, json, xml, yaml, toml, ini, conf, env, md jako źródło, html i
  svg jako tekst źródłowy oraz typowe źródła (dart, kt, java, swift, py, js, ts, go, rs, c, cpp,
  sh, sql…). Pliki bez rozszerzenia przechodzą po typie `text/*` z serwera.
- Kodowanie: BOM (UTF-8, UTF-16 LE/BE), UTF-16 bez BOM z rozkładu zer, poprawny UTF-8, a w
  pozostałych przypadkach Windows-1250 albo ISO-8859-2 z oceny polskich liter. Przycisk
  „Kodowanie: X” pozwala wybrać kodowanie ręcznie. Tabele obu kodowań są własne i test porównuje je
  znak po znaku z `iconv`.
- Duże pliki: bajty zostają w jednym `Uint8List`. Indeks wierszy to przesunięcia bajtów
  (`Uint32List`), a wiersz ekranu ma najwyżej 1000 kolumn (bez zawijania) albo szerokość okna (z
  zawijaniem). Lista ma stałą wysokość wiersza i rysuje tylko widoczne wiersze, które dekoduje w
  chwili rysowania. Analiza, podział, szukanie i kolorowanie idą w osobnym wątku (`compute`).
  Kolorowanie obejmuje pliki do 512 KB, większe są pokazywane bez kolorów z informacją o tym.
- Zawijanie, numery wierszy, szukanie (Ctrl+F, Enter i F3 to następne, Shift+Enter i Shift+F3
  poprzednie, „1 z N”), zaznaczanie i kopiowanie, „Kopiuj wszystko” (do 8 MB).
- Uszkodzony albo binarny plik pokazuje komunikat z obejściem. Ręczny wybór kodowania i tak
  wymusza pokazanie tekstu.

### Markdown

- Domyślnie widok sformatowany, przełącznik „Sformatowany / Źródło”. Renderer to ten sam co dla
  wiadomości (`markdownToMd` + `RcMessageBody`, po jednym bloku na wiersz listy). Nagłówki h5/h6 i
  nagłówki setext są wcześniej sprowadzane do gramatyki wiadomości.
- Nagłówki, listy, zadania, cytaty, bloki kodu z kolorami, tabele, linki (ta sama droga co w
  wiadomościach, razem z ostrzeżeniem o linku podszytym). HTML jest pokazywany jako tekst.
- Obrazy: w `rc_ui` doszła opcja `RcMessageOptions.imageBuilder`. Obraz z obcego adresu pokazuje
  tylko adres i przycisk „Pokaż obraz”. Adresy serwera konta idą przez klienta konta.
- Widok sformatowany obsługuje dokumenty do 1 MB. Większe są pokazywane jako źródło z informacją o
  tym.

### Menedżer pobrań (SYS-09)

- Jedna lista pobrań wszystkich otwartych kont, od najnowszych. Przy więcej niż jednym koncie każdy
  wpis ma podpis „użytkownik · serwer”.
- Wpis: ikona rodzaju, nazwa, stan (postęp z paskiem i rozmiarem, „Zapisano · rozmiar · data”, „Nie
  udało się pobrać”, „Przerwano”, „Przerwane przez zamknięcie aplikacji”, „Pliku nie ma w zapisanym
  miejscu…”). Akcje: przerwij, ponów (ten sam wpis), podgląd (z pliku na dysku albo z serwera),
  otwórz, „Pokaż w folderze” (komputery), a w menu „Usuń z listy” i „Usuń plik z dysku” (po
  potwierdzeniu). W nagłówku: „Wyczyść zakończone” i „Zamknij”, Esc zamyka listę.
- Wzorem był menedżer pobrań Rocket.Chat.Electron: jedna lista, wpis z postępem i akcjami na
  wierszu. Pominąłem filtry i wyszukiwanie.
- Wejście: przycisk ze strzałką pobierania na górnym pasku listy pokoi, obok przycisków widoku
  (w wąskim pasku pozycja menu). Pokazuje się dopiero, gdy lista ma jakiś wpis, więc nie zmienia
  istniejących ekranów ani ich goldenów. Trwające pobrania wyróżnia aktywny stan przycisku i
  odznaka z ich liczbą, a etykieta dla czytnika podaje „Pobrane pliki, trwa N pobierania”.
- Lista przetrwa restart. Wpis, który trwał przy zamknięciu, wraca jako „przerwany przez
  zamknięcie aplikacji” i można go ponowić. Plik przeniesiony albo usunięty poza aplikacją jest
  oznaczony przy otwarciu listy i można go pobrać jeszcze raz.
- Wylogowanie usuwa wpisy konta razem z jego bazą.
- Zapis: tabela `server_cache` w bazie konta (rodzaj `download`), więc **bez zmiany schematu i bez
  migracji**. Przy włączonym szyfrowaniu bazy (f42) nazwy plików są szyfrowane razem z nią. Test
  otwiera zaszyfrowaną bazę konta i szuka nazwy w surowym pliku i w `-wal`.
- Web: pobieranie obsługuje przeglądarka i ono na liście nie jest. Podgląd działa z limitem 16 MB.

## 2. Jak dodać kolejny format podglądu

1. Klasa `final class XPreviewFormat extends PreviewFormat` (`lib/src/preview/`): `matches(ext,
   mime)` (rozszerzenie wygrywa z typem z serwera), `maxBytes`, `accepts(bytes)` (sprawdzenie treści,
   np. sygnatury) i `build(context, PreviewContent)`, czyli widżet z bajtami w pamięci.
2. Dopisać ją do `previewFormats` w `preview_formats.dart` przed ogólniejszymi formatami (kolejność
   decyduje, np. Markdown jest przed tekstem).
3. Wczytywanie, limit, błędy, pasek, klawiatura i fokus daje `FilePreviewPage`, więc nowy format
   nie musi ich obsługiwać.

## 3. Pomiary dużych plików

Testy jednostkowe (`test/preview/text_rows_test.dart`, JIT, ta sama maszyna):

| Plik | Podział na wiersze | Szukanie |
|---|---|---|
| 53 MB, 1 000 000 wierszy | 218 ms | 783 ms (do 10 000 trafień) |
| jeden wiersz 10 MB | 37 ms (10 000 wierszy ekranu) | — |

Na żywo (Linux, wydanie, Xvfb, llvmpipe), log 56 MB i 600 000 wierszy z serwera testowego:

- od dotknięcia karty do widocznej treści mniej niż 4 s, razem z pobraniem przez lokalny serwer;
  w trakcie interfejs reagował (postęp się zmieniał);
- RSS procesu przed otwarciem 596 MB, po 719 MB (+123 MB przy pliku 56 MB, czyli bajty pliku,
  indeks wierszy i kopia w pamięci podręcznej mediów);
- szukanie frazy z ostatniego wiersza: wynik „1 z 1” i przeskok na koniec pliku w mniej niż 2 s;
- podgląd tego samego pliku z dysku (z listy pobrań) otwierał się od razu, także przy sieci
  zdławionej do 50 KB/s.

## 4. Wyniki testów i budowania

- `tool/check.sh --golden`: **wszystkie kroki OK** (format, analyze, testy flutchat i pakietów
  rc_core, rc_data, rc_e2ee, rc_realtime, rc_rest, rc_ui, goldeny).
- `flutter build linux --release` i `flutter build web --release`: oba się budują (po ostatnich
  poprawkach Linux zbudowany jeszcze raz).
- Nowe testy:
  - `test/preview/text_charset_test.dart`: wykrywanie kodowań, tabele porównane z `iconv`, UTF-8 z
    błędami, UTF-16;
  - `test/preview/text_rows_test.dart`: wiersze, taby, długie wiersze, szukanie, pomiary;
  - `test/preview/file_preview_test.dart`: rejestr, otwarcie z karty, Esc i powrót fokusu, postęp,
    przerwanie i ponowienie, 404, brak sieci, brak uprawnień, za duży plik, PNG jako `.txt`, binarny
    log, Windows-1250 i ręczne ISO-8859-2, Ctrl+F, zawijanie, 320 px przy skali 2, Markdown
    z obcym obrazem, przełącznik źródła;
  - `test/downloads/downloads_test.dart`: lista (zapis, restart, uszkodzone wpisy, kolizje id,
    rozmiar), `FileDownload` z listą (zapis, okno zamknięte, błąd, ponowienie, przerwanie, serwer
    bez długości), ekran (dwa konta, postęp, przerwanie, Esc, restart i ponowienie, brakujący plik,
    otwórz, folder, usunięcie pliku z potwierdzeniem, usunięcie wpisu, wylogowanie, wejście
    z odznaką);
  - `packages/rc_data/test/device_store_test.dart`: wpisy pobrań w bazie, wyczyszczenie, spóźniony
    zapis po wyczyszczeniu;
  - `test/session/open_account_encryption_test.dart`: lista pobrań w zaszyfrowanej bazie bez jawnych
    nazw plików, po ponownym otwarciu wpis jest na miejscu;
  - goldeny: `test/preview/preview_golden_test.dart` (kod z kolorami i numerami, dokument Markdown)
    i `test/downloads/downloads_golden_test.dart` (lista z dwóch kont we wszystkich stanach), 5
    motywów × komputer i dotyk. Obejrzałem obrazy.

### Na żywo

Linux, wydanie, własny Xvfb, szyna z `linux_session_bus.conf` (`test/helpers/linux_live_session.sh`),
odizolowane HOME i XDG. Na serwerze testowym założyłem jednorazowe konta i pokój prywatny
(`rc_fixture.py`). Aplikacja łączyła się przez własny pośrednik TCP z dławieniem pobierania i
zrywaniem połączeń. Okno zapisu obsłużyła atrapa portalu `FileChooser.SaveFile`, a domyślną
aplikacją była atrapa zapisująca ścieżkę. Narzędzia leżały poza repozytorium i zostały usunięte.

| Próba | Wynik |
|---|---|
| `.txt` w Windows-1250 | rozpoznane „Windows-1250”, polskie litery poprawne; ręczne ISO-8859-2 daje znaki zastępcze tam, gdzie kodowania się różnią |
| log 56 MB, 600 000 wierszy | otwarcie, przewijanie, szukanie (pomiary wyżej) |
| `.md` z tabelą i obcym obrazem | tabela, zadania, cytat, kod z kolorami, HTML jako tekst; obraz tylko jako adres, po „Pokaż obraz” komunikat błędu (adres nie istnieje); przełącznik na źródło z kolorami |
| uszkodzony `.json` (losowe bajty) | komunikat „Tego pliku nie da się pokazać…” z obejściem |
| pobranie z przerwaniem | przerwanie z listy: „Przerwano”, bez pliku na dysku |
| zerwane połączenie | „Nie udało się pobrać” z „Ponów” |
| restart w trakcie pobierania | po starcie „Przerwane przez zamknięcie aplikacji”; „Ponów” dokończył ten sam wpis, plik zgodny bajt w bajt z oryginałem (`cmp`) |
| otwórz, plik usunięty poza aplikacją, usunięcie wpisu | atrapa aplikacji dostała ścieżkę; brak pliku oznaczony, z możliwością ponownego pobrania; wpis usunięty z menu |

Poprawki po tej próbie (z testami, które bez nich nie przechodzą):

- po zamknięciu szukania Esc nie zamykał podglądu, bo fokus znikał razem z polem;
- gotowy wpis bez długości z serwera nie miał rozmiaru, a serwer testowy nie podaje
  `Content-Length` dla plików;
- przy braku długości postęp liczy się teraz z rozmiaru podanego w wiadomości;
- brakujący plik nie miał przycisku ponownego pobrania.

Na koniec usunąłem konta, pokój, zrzuty i katalog próby. Zamknąłem aplikację, Xvfb, szynę,
pośrednik i atrapę portalu. W logach aplikacji były tylko ostrzeżenia Mesa.

Błędy znalezione przy goldenach:

- kolorowanie kodu ginęło, gdy w trakcie liczenia zmieniał się podział na wiersze;
- id nowego pobrania po restarcie mogło trafić na stary wpis (licznik zaczyna od zera);
- `CodeHighlighting.runs` czekał na wspólną przyszłość z poprzedniego testu.

## 5. Decyzje

- **Bez zmiany schematu bazy.** Wpisy leżą w istniejącej tabeli `server_cache` konta (rodzaj
  `download`), zapisywane przez `SyncedAccount` jak inne dane konta. Dlatego nie ma migracji ani
  ryzyka dla historii. Wpis to JSON, nieczytelny zapis jest pomijany i usuwany.
- Postęp trafia tylko do pamięci. Na dysk idą początek i koniec pobrania.
- Dla pliku z pokoju szyfrowanego wpis zawiera klucz pliku (JSON z `encryption` i `hashes`, jak
  w wiadomości), żeby po restarcie dało się ponowić pobranie. Leży w tej samej bazie co odszyfrowane
  wiadomości, więc nie obniża ochrony.
- Pobrania z przeglądarki obrazów nie mają klucza w wpisie, więc obrazu z pokoju szyfrowanego nie da
  się ponowić po restarcie (pozostałe akcje działają).
- Podgląd nie jest wpisem na liście pobrań: to nie zapis pliku.
- „Otwórz w innej aplikacji” z podglądu na komputerze zapisuje wczytane bajty, zamiast pobierać plik
  drugi raz.
- Ekran podglądu i lista pobrań to osobne trasy na cały ekran w głównym nawigatorze. Link do innej
  wiadomości otwarty z podglądu przechodzi do pokoju pod podglądem.
- Szukanie działa w wierszach ekranu. W pliku z wierszami dłuższymi niż 1000 kolumn (bez
  zawijania) fraza na granicy dwóch kawałków nie zostanie znaleziona. Szukanie zatrzymuje się na
  10 000 trafień („1 z ponad 10000”).
- Analiza w osobnym wątku na chwilę dostaje kopię bajtów, więc szczyt pamięci to około dwa razy
  rozmiar pliku. Na web wszystko idzie w jednym wątku, dlatego limit jest mniejszy.
- Kolumna numerów wierszy to osobna lista zsynchronizowana z przewijaniem treści.
- Udostępniania nie ma (brak biblioteki).

## 6. Czego nie zrobiłem albo nie sprawdziłem

- Na żywo nie sprawdziłem pokoju szyfrowanego ani Androida, iOS, macOS i Windows. Podgląd z treści
  odszyfrowanej i lista z kluczem pliku mają tylko testy.
- Na żywo nie sprawdziłem pliku przeniesionego (tylko usuniętego), „Pokaż w folderze” (atrapa nie
  obsługiwała katalogów), czytnika ekranu (AT-SPI) ani skali tekstu 2 (te dwie mają testy
  widżetów).
- Po przerwaniu z listy i pobraniu z karty tego samego pliku karta dostała wspólny obiekt
  pobierania utworzony wcześniej z listy. Ten nie znał rozmiaru, więc postęp był bez procentów. Przy
  zwykłym pobraniu z karty rozmiar jest przekazywany.
- Połączenie, które przestaje odpowiadać bez zamknięcia (bez FIN), zostawia pobranie w stanie
  „Pobieranie…” bez końca. Klient plików nie ma limitu bezczynności (to sprzed tego zlecenia).
  Pomaga „Przerwij”.
- Karta pliku po restarcie nie pamięta, że plik był zapisany. Pamięta to tylko lista pobrań.
- Na liście pobrań nie ma filtrów ani wyszukiwania.
- Formatów innych niż tekst, kod i Markdown (PDF, obrazy w nowym ekranie, audio) zlecenie nie
  obejmowało.
- Pozycji w `docs/BACKLOG.md` nie odhaczałem, zostawiam to scalającemu.
