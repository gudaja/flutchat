# f52-prezentacje-i-archiwa: podgląd pptx i odp oraz spis zawartości archiwów (MED-18)

Serwer do prób: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych). Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj. Konta i pokoje, które utworzysz, na koniec usuń. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer.

Podstawa jest gotowa: `docs/raporty/f46-podglad-i-pobrania.md`, punkt 2 (jak dodać format), i `docs/raporty/f51-dokumenty.md` (model dokumentu, czytniki zip i XML, widok). Bez nowych bibliotek: są `archive` i `xml`. Wykorzystaj istniejący model i widok dokumentu, nie pisz drugiego.

## Prezentacje (pptx, ppsx, pptm, odp)

1. Cel: treść slajdów da się wygodnie przeczytać po kolei. Wiernego układu, animacji i przejść nie odtwarzamy i mówimy o tym jednym zdaniem, z „Otwórz w innej aplikacji” pod ręką, jak w dokumentach.
2. Kolejność slajdów z `presentation.xml` i relacji, nie z nazw plików. Slajd ukryty: pokaż z oznaczeniem. Każdy slajd: numer, tytuł jako nagłówek (symbol zastępczy `title` i `ctrTitle`; gdy go nie ma, sam numer), potem treść.
3. Kolejność treści na slajdzie: według położenia (z góry na dół, potem w kierunku czytania), gdy kształty mają współrzędne, także dziedziczone z układu; inaczej kolejność z pliku. Zagnieżdżone grupy z przeliczeniem współrzędnych.
4. Tekst z akapitami, poziomami, wypunktowaniem i numeracją (także dziedziczoną z układu i wzorca), wyróżnieniami i linkami; tabele ze scaleniami; obrazy; notatki prelegenta pod slajdem, wyraźnie oddzielone. SmartArt: tekst z części danych. Wykres: tytuł i dane jako tabela, gdy są w pliku, inaczej ramka z informacją. Tekstów zastępczych z układu („Kliknij, aby dodać tytuł”) nie pokazuj.
5. Pasek: poprzedni i następny slajd, numer slajdu z liczbą wszystkich, spis slajdów, szukanie, kopiowanie i powiększanie tekstu, jak w dokumentach. Klawisze PageUp i PageDown nadal przewijają.

## Archiwa (zip, jar i podobne, tar, tar.gz, tgz, gz)

6. Tylko spis zawartości: ścieżka jako drzewo folderów, rozmiar, data, liczba plików i rozmiar razem. Niczego nie wypakowuj na dysk. Pliku w środku nie otwieraj: to osobna decyzja, zapisz ją w raporcie jako możliwość.
7. zip czytaj z katalogu centralnego, bez rozpakowywania treści: zip64, nazwy UTF-8 i CP437, wpisy zaszyfrowane oznaczone kłódką z tekstem dla czytnika ekranu. tar: nagłówki ustar, pax i GNU (długie nazwy), rozpakowanie gz strumieniem z limitem. Sam gz: nazwa z nagłówka i rozmiar.
8. Nazwy z pliku są danymi niezaufanymi: `../`, ścieżki bezwzględne, znaki sterujące i zmieniające kierunek tekstu pokaż jawnie, nie wykonuj. 7z, rar, bz2, xz: bez podglądu, jak dotąd.
9. Kolejność w `preview_formats.dart` i rozpoznawanie: docx, xlsx, odt, epub i 3mf to też zip, ale mają swoje podglądy i mają je zachować. Dopisz test na to.

## Wspólne

10. Pliki trudne: obcięte, losowe, z hasłem (OLE), stary `.ppt` pod nazwą `.pptx`, bomba zip i bomba gz, 5000 slajdów, archiwum z milionem wpisów, folder w folderze 10 000 razy, pętla w relacjach. Praca poza wątkiem interfejsu (na web w kawałkach), rysowane tylko widoczne wiersze, limity z komunikatem, pamięć wraca po zamknięciu.
11. Nic z pliku nie jest pobierane z sieci. Linki idą przez `content.onLink`. Kolory z pliku pomiń: tekst ma być czytelny w pięciu motywach.
12. Dostępność: nagłówki jako nagłówki, obraz z opisem z pliku, drzewo z poziomem i stanem rozwinięcia dla czytnika ekranu, wszystko z klawiatury, skala tekstu 2, okno 320, tekst od prawej do lewej.
13. Sprawdzenie poprawności: pliki próbne generuj skryptem albo LibreOffice, jeśli jest zainstalowany (niczego nie instaluj; osobny profil przez `-env:UserInstallation`), a archiwa poleceniami `zip` i `tar`. Cudzych plików nie pobieraj. Własności jednego akapitu lub kształtu nie mogą przechodzić na następny: dopisz test.

Klawiatura ekranowa: trafienie szukania musi być widoczne po zmianie wysokości (test z `viewInsets`). Położenie przycisków szukania nie może zależeć od długości licznika.
Telefony rysują Impellerem: `flutter test --enable-impeller test/preview` też ma przechodzić, a kreski rysowane na płótnie nie mogą mieć szerokości 0.
Równolegle ktoś inny przegląda i poprawia czytniki dokumentów. Wspólnych plików podglądu nie zmieniaj ponad niezbędne minimum, a w `preview_formats.dart` tylko dopisz swoje formaty.
Klawiatura, Esc zamyka, komunikaty w regionach na żywo z `container: true`. Teksty w ARB pl i en, zachowaj układ pliku, potem `flutter gen-l10n`. Każda zmiana zachowania: test, który bez niej nie przechodzi. Goldeny nowych widoków (5 motywów × desktop i touch), obejrzyj je. Testy z `test/architektura` i `test/l10n` też mają przechodzić. `tool/check.sh --golden` przechodzi; wydania Linux i web oraz `tool/build.sh apk-release` się budują, ale nie w tym samym czasie co testy w tym samym katalogu. Niezależne wolne polecenia puszczaj równolegle, bez przeciążania komputera. Na żywo: Linux, wydanie, własny Xvfb, odizolowane HOME i XDG. Każde polecenie próby na żywo ma mieć limit czasu. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów. Zrzutów ani katalogów `failures/` i `build/` nie zapisuj w repozytorium. Licencji SDK nie akceptuj.
Raport: `docs/raporty/f52-prezentacje-i-archiwa.md`: co działa, pomiary, decyzje, czego nie sprawdzono.
