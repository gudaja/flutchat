# f44-polozenie-w-zdjeciach: zdjęcia i filmy bez miejsca wykonania (NAP-51)

Serwer do prób: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych). Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj. Konta i pokoje, które utworzysz, na koniec usuń. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer.

Dziś aplikacja wysyła zdjęcia i filmy bez zmian, więc odbiorcy dostają współrzędne GPS z EXIF. System tego nie usuwa niezawodnie (`docs/raporty/f43-aparat-pliki-odcisk-autostart.md`, sekcja „Przegląd”). Zrób usuwanie położenia przed wysłaniem.

1. **Przełącznik** „Usuwaj położenie ze zdjęć i filmów” w preferencjach, przy ustawieniach plików i multimediów, domyślnie **włączony**, z krótkim opisem. Działa od następnego pliku.
2. **Bezstratnie**: nie dekoduj i nie koduj obrazu od nowa. Zmieniaj tylko metadane w bajtach pliku. Obrót, profil kolorów i sam obraz mają zostać identyczne. Bez nowych bibliotek: czysty Dart.
   - JPEG: katalog GPS w EXIF (APP1) oraz położenie w XMP (także rozszerzonym) i IPTC. Orientacja zostaje. Uwzględnij miniaturę w EXIF i dodatkowe obrazy za końcem pierwszego (MPF, „zdjęcia w ruchu” z doklejonym MP4).
   - PNG (`eXIf`, `iTXt` z XMP), WebP (`EXIF`, `XMP `), HEIC/HEIF i AVIF (pozycja Exif i XMP w ISOBMFF; najprościej zamazać dane GPS w miejscu, bez przesuwania odnośników), TIFF, jeśli to tani dodatek.
   - MP4, MOV, 3GP: `©xyz`, `loci`, `com.apple.quicktime.location.ISO6709` i pokrewne. Zamazuj w miejscu, żeby nie zmieniać przesunięć `stco`/`co64`. Duży plik: czytaj i zapisuj strumieniem, nie do pamięci.
   - Co poza położeniem (model aparatu, numer seryjny, data) zostaje: opisz w raporcie.
3. **Każda droga wysyłki**: aparat, galeria, wybór pliku, przeciągnięcie, wklejenie, udostępnienie z innej aplikacji, web, pokój szyfrowany (przed szyfrowaniem), ponowienie z kolejki wysyłki. Najlepiej w jednym wspólnym miejscu. Oryginalnego pliku użytkownika NIGDY nie zmieniaj: pracuj na kopii, a kopię sprzątaj po wysłaniu, anulowaniu i wylogowaniu, tak jak dzisiejsze pliki tymczasowe.
4. **Awaria**: pliku uszkodzonego albo o nieznanej budowie nie wysyłaj po cichu z położeniem, gdy położenie wykryto, a nie dało się go usunąć. Zatrzymaj wysyłkę z czytelnym komunikatem i możliwością świadomego wysłania mimo to. Plik bez położenia idzie bez zmian, bajt w bajt. Parser dostaje dane z zewnątrz: długości spoza pliku, zapętlone katalogi IFD i ogromne liczby nie mogą go zawiesić ani zająć pamięci (test na losowo uszkodzonych plikach).
5. Limit rozmiaru serwera i sumy liczone z pliku po zmianie. Ciężka praca poza wątkiem interfejsu; pomiar czasu dla zdjęcia 12 MB i filmu 200 MB w raporcie.
6. Popraw `docs/prywatnosc.md` i `docs/privacy.md` (akapit „Położenie w zdjęciach” / „Location in photos”) zgodnie z tym, co działa naprawdę.

Testy: pliki wzorcowe twórz w teście z bajtów albo małe, bez prawdziwych współrzędnych czyjegoś domu (weź np. 0°, 0° albo środek oceanu); po usunięciu sprawdzaj wynik niezależnym narzędziem, jeśli jest na komputerze (`exiftool`, `ffprobe`), a w testach własnym odczytem; obraz po zdekodowaniu ma być identyczny piksel w piksel. Na żywo (Linux, wydanie, własny Xvfb, odizolowane HOME i XDG): wyślij zdjęcie z GPS przy włączonym i wyłączonym przełączniku, pobierz je z serwera i porównaj. Uwaga: serwer ma własne ustawienie usuwania EXIF, sprawdź jego wartość i nie zmieniaj jej.
Zakres plików: `lib/src/media` (nowy kod w osobnych plikach), `lib/src/room/composer`, `lib/src/preferences`. Kodu filmów `lib/src/room/content` nie zmieniaj: pracuje nad nim ktoś inny.
Teksty w ARB pl i en, zachowaj układ pliku, potem `flutter gen-l10n`. Każda zmiana zachowania: test, który bez niej nie przechodzi. `tool/check.sh --golden` przechodzi; wydania Linux i web się budują. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów. Zrzutów ani katalogów `failures/` i `build/` nie zapisuj w repozytorium.
Raport: `docs/raporty/f44-polozenie-w-zdjeciach.md`: tabela format × co usuwane × jak sprawdzone, pomiary, czego nie sprawdzono.
