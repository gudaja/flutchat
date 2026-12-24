# f53-przeglad-dokumentow: niezależny przegląd podglądu docx, odt, rtf i epub

Przegląd czytników z `lib/src/preview/document/` po f51 i poprawkach z 218791e4. Sprawdzane
na plikach zapisanych przez LibreOffice (FODT i HTML przekonwertowane na odt, docx, rtf, epub
i txt, osobny profil programu) i przez pandoc (odt, html, markdown), porównując model blok po
bloku z eksportem tekstowym, oraz na ręcznie zbudowanych wrogich plikach. Świadome braki z
punktu 7 raportu f51 nie są tu liczone jako błędy.

## 1. Co naprawiono (od najważniejszego)

Każda poprawka ma test, który na kodzie sprzed poprawki się wywraca (sprawdzone uruchomieniem).
Czasy zmierzone w testach na tym komputerze; czytnik działa w osobnym wątku, więc „zawieszenie”
to podgląd, który nigdy się nie otwiera, i rdzeń procesora zajęty do zamknięcia aplikacji.

1. **Duży dokument odt „uszkodzony”.** `content.xml` większy niż 4 MB (kilkaset stron
   tekstu) dawał komunikat o uszkodzonym pliku. Nieudany odczyt w całości (`TableZip.read`)
   usuwał część z archiwum, więc odczyt kawałkami nie miał czego czytać. Teraz część zostaje
   w archiwum po nieudanym odczycie. Z czytania kodu: to samo dotyczyło pierwszego rozdziału
   epub ponad 16 MB (nie sprawdzone plikiem).
2. **Wrogie pliki zawieszały podgląd (docx, odt, epub).**
   - docx z 100 tys. definicji numeracji (`w:num`, 257 KB): ponad 100 s, teraz 0,2 s
     (aktualizacja mapy przy każdej definicji była kwadratowa).
   - docx z tysiącami odwołań do jednego przypisu (17 KB): treść przypisu czytana przy każdym
     odwołaniu, ponad 100 s; teraz czytana raz, powtórne odwołanie dostaje ten sam numer.
   - docx z tysiącami zagnieżdżonych pól (`fldChar`, 38 KB): ponad 100 s, teraz 0,3 s; pola
     i linki głębsze niż 64 poziomy są liczone, ale nie zapamiętywane.
   - docx i odt z 100–200 tys. zagnieżdżonych linków: kwadratowo (17 s przy 200 tys. w odt),
     teraz ułamek sekundy.
   - akapit (albo przypis) zaczynający się setkami tysięcy odcinków samych spacji: spacje
     zdejmowane po jednej z początku listy, kwadratowo; teraz liniowo.
   - epub z arkuszem CSS pełnym niezamkniętych komentarzy (`/*`, 2 KB spakowane): 47 s na
     arkusz (do 32 arkuszy, czyli ok. 25 min); teraz 65 ms. Wyrażenie regularne zastąpione
     wyszukiwaniem `*/`.
3. **Jeden ogromny tekst zajmował ponad gigabajt pamięci (docx, odt, epub).** 400 KB docx z
   jednym tekstem 400 MB: bufor czytnika XML rósł do rozmiaru elementu (maxRss 1,35 GB).
   Element dłuższy niż 64 MB (`maxDocXmlTokenBytes`) kończy odczyt jak przekroczony limit
   rozpakowania: „za duży” albo początek z uwagą o obcięciu (maxRss 0,36 GB).
4. **Ogromny akapit zamrażał widok.** Akapit z milionami znaków (np. wiersze oddzielone tylko
   łamaniem wiersza) widok układa w całości w wątku interfejsu: 3 mln znaków to 3 s, 10 mln
   ponad 10 s bez reakcji. Budowniczy dzieli akapit dłuższy niż 4096 znaków przy końcu wiersza,
   a dłuższy niż 16384 także przy odstępie (albo w środku słowa, nie między połówkami pary
   zastępczej). Tekst i wyróżnienia zostają; 200 tys. wierszy otwiera się w ok. 1 s.
5. **Wcięcie spacjami na początku akapitu znikało (odt, docx, rtf).** Wiersze kodu z
   LibreOffice (`text:s`) i z Worda traciły wcięcie, bo budowniczy zdejmował spacje z obu
   brzegów każdego akapitu. Teraz z początku tylko w dalszym ciągu akapitu przeciętego obrazem,
   polem tekstowym albo tabelą i w przypisie (po numerze).
6. **odt: przypis i pole tekstowe dziedziczyły wyróżnienie i link z miejsca odwołania.**
   Przypis wstawiony w pogrubiony fragment albo link (LibreOffice tak zapisuje) miał całą treść
   pogrubioną albo jako link.
7. **rtf z LibreOffice: każdy obraz dwa razy.** LibreOffice zapisuje obraz kształtu jako `pib`
   i jeszcze raz jako `fillBlip`; drugi jest pomijany.
8. **docx: lista zaczynająca się od 0** (`w:start w:val="0"`) pokazywała „0., 0., 0.”, bo zero
   oznaczało też „licznik nieustawiony”.

## 2. Co świadomie zostawiono

- docx `w:position` (podniesienie tekstu, np. indeks z HTML przez LibreOffice) nie jest
  pokazywany jako indeks górny/dolny: Word używa go też do drobnego wyrównania i dałoby to
  fałszywe indeksy.
- Ukryty tekst odt (`text:display="none"`, `text:hidden-paragraph`) jest pokazywany; ukrycie
  bywa warunkowe, a pokazanie nie gubi treści.
- RTF: wcięcie `\li` zaokrąglane w dół do poziomów modelu; etykieta listy w nagłówku RTF
  bywa pomijana.
- CSS w epub tylko dodaje wyróżnienia klas (nie zdejmuje pogrubienia nagłówka itp.).
- Przełączniki właściwości Worda (toggle: `w:b` w stylu i w odcinku znosi się) nie są
  obsługiwane; w zwykłych plikach z Worda i LibreOffice nie trafiło się.
- Różnice, które nie są błędami podglądu: LibreOffice przy zapisie do docx gubi wznowienie
  listy (sam po ponownym otwarciu też liczy od nowa), epub z LibreOffice nie ma list ani spisu
  treści, zagnieżdżona tabela w RTF z LibreOffice nie ma `\cell`.
- Liczba odcinków w akapicie nie ma osobnego limitu: miliony drobnych odcinków (zmiana
  wyróżnienia co znak) mieszczą się w limitach znaków i bloków, ale zajmują dużo pamięci.
  Limit rozpakowania (512 MB) i znaków (96 mln) ogranicza najgorszy przypadek; nie mierzone.

## 3. Czego nie sprawdzono

- Plików zapisanych przez Worda i Google Docs (brak tych programów): pliki docx pochodzą
  z LibreOffice i pandoc, a cechy Worda tylko z ręcznie zbudowanych przykładów w testach.
- Widoku na urządzeniu: zamrożenie widoku przy ogromnym akapicie mierzone w teście widżetu
  z czcionką testową, nie na telefonie ani w przeglądarce.
- Wersji web (czytniki w kawałkach w wątku interfejsu): wrogie pliki mierzone tylko natywnie.
- `flutter test --enable-impeller test/preview`: wszystkie 60 goldenów podglądu (także pdf,
  tabele, rysunki) różnią się o kilka procent pikseli i tak samo na kodzie wyjściowym; reszta
  testów przechodzi. Bez Impellera goldeny przechodzą i się nie zmieniły.
