# f47-pdf: podgląd PDF (MED-14)

Serwer do prób: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych). Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj. Konta i pokoje, które utworzysz, na koniec usuń. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer.

Podstawa jest gotowa: `docs/raporty/f46-podglad-i-pobrania.md`, punkt 2 (jak dodać format). Jedyna nowa biblioteka to `pdfrx` (zatwierdzona, z zależnościami); innych nie dodawaj.

1. **Format PDF** w `lib/src/preview/pdf/`: strony przewijane w pionie, powiększanie (szczypanie, Ctrl+kółko, przyciski, dopasuj do szerokości), numer strony i skok do strony, szukanie z przejściem do następnego (te same skróty co w podglądzie tekstu), zaznaczanie i kopiowanie, spis treści dokumentu, gdy jest. Rozpoznanie po sygnaturze `%PDF-`, nie tylko po rozszerzeniu.
2. **Hasło:** pytanie o hasło, zła próba z komunikatem, anulowanie. Hasła nigdzie nie zapisuj ani nie loguj.
3. **Pokoje szyfrowane:** dokument otwierany z bajtów w pamięci. Sprawdź w źródłach `pdfrx`, czy nie zapisuje treści, stron ani czcionek na dysk; jeśli tak, wyłącz to albo opisz.
4. **Sieć:** podgląd nie może sam łączyć się z obcym adresem (czcionki zastępcze, moduł WASM z CDN, formularze). Wyłącz pobieranie czcionek z sieci; na web moduł ma pochodzić z naszej aplikacji. Sprawdź to na żywo listą połączeń albo pośrednikiem, bez tshark. Linki z dokumentu otwieraj tą samą drogą co w wiadomościach, z ostrzeżeniem. JavaScriptu z dokumentu nie wykonuj.
5. **Miniatura w wiadomości:** pierwsza strona na karcie pliku tylko wtedy, gdy bajty i tak są już na urządzeniu; niczego nie pobieraj dla samej miniatury. Jeśli koszt jest nieproporcjonalny, pomiń i napisz dlaczego.
6. **Duże i uszkodzone pliki:** kilkaset stron, strona A0, plik obcięty i losowe bajty po nagłówku. Interfejs nie staje, pamięć wraca po zamknięciu (zmierz kilka otwarć i zamknięć).
7. **Rozmiar i budowanie:** zmierz przyrost wydania Linux, Android arm64 i web. Zanotuj, czego wymaga Windows (dowiązania symboliczne) w `docs/`, tam gdzie opisane jest budowanie. Wpisy licencji `pdfrx`, PDFium i dołączonych składników widoczne w ekranie licencji (`lib/src/about/bundled_resources.dart`, jeśli pakiet nie niesie ich sam).

Równolegle ktoś inny przegląda wspólną część podglądu (`lib/src/preview/file_preview_page.dart`, `preview_load.dart`, `text/`) i pobieranie plików, a jeszcze ktoś dodaje inny format. Tych plików nie zmieniaj ponad niezbędne minimum, a w `preview_formats.dart` tylko dopisz swój format.
Dostępność jak w f46: klawiatura, Esc zamyka, komunikaty w regionach na żywo z `container: true`. Teksty w ARB pl i en, zachowaj układ pliku, potem `flutter gen-l10n`. Każda zmiana zachowania: test, który bez niej nie przechodzi. Goldeny nowego widoku (5 motywów × desktop i touch), obejrzyj je. `tool/check.sh --golden` przechodzi; wydania Linux i web oraz `tool/build.sh apk-release` się budują. Niezależne wolne polecenia puszczaj równolegle, bez przeciążania komputera. Na żywo: Linux, wydanie, własny Xvfb, odizolowane HOME i XDG. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów. Zrzutów ani katalogów `failures/` i `build/` nie zapisuj w repozytorium. Licencji SDK nie akceptuj.
Raport: `docs/raporty/f47-pdf.md`: co działa, pomiary, decyzje, czego nie sprawdzono.
