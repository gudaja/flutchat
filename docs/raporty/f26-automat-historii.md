# f26-automat-historii: historia zbiera się sama we wszystkich pokojach (ARC-07)

Stan: gotowe; `tool/check.sh --live --golden` przechodzi,
próba na żywo warstwy danych i aplikacji Linux na jednorazowym serwerze przeszła.
Dopisane później: historia opuszczonego pokoju zostaje na urządzeniu (ARC-09) oraz kolejność
rundy uzgadniania, rozłożone dobowe sprawdzenie i licznik z pierwszą stroną (ARC-08), sekcja
„ARC-09 i ARC-08”. Potem domknięcie przeglądu ARC-09 (ARC-11), sekcja „ARC-11”, i drobiazgi
z przeglądu ARC-11 (ARC-12), sekcja „ARC-12”.

## Jak działa

**Automat = włączone zachowywanie.** Nie ma osobnego ustawienia: gdy w `server_cache` jest
`archive/enabled`, archiwum (`SyncedMessageArchive`) samo zleca pobranie każdego pokoju konta.
Nowy kod jest w `packages/rc_data/lib/src/archive_auto.dart`, a w `archive.dart` są miejscowe
haczyki.

- **Obejmowanie pokoi** (`_enroll`): po starcie, po włączeniu, po przywróceniu wyłączonego
  pokoju i po każdym zapisie tabeli `subscriptions` (zmiany na żywo, uzgodnienie listy pokoi po
  połączeniu i po starcie). Dlatego dochodzą pokoje dołączone, nowe rozmowy bezpośrednie,
  pokoje dodane przez kogoś, także z innego urządzenia albo przy wyłączonej aplikacji. Objęte
  są wszystkie subskrypcje (kanały, grupy, rozmowy bezpośrednie, dyskusje, zespoły i ich kanały,
  pokoje szyfrowane), bez zaproszeń czekających na odpowiedź. Przyjęte zaproszenie dochodzi przy
  zmianie subskrypcji. Sprawdzenie po zwykłej zmianie subskrypcji to jedno zapytanie o kolumnę
  `rid`; treść subskrypcji czyta tylko dla pokoi jeszcze nieobjętych. Zlecenia zapisuje jedną
  paczką `insertOrIgnore`, więc nie nadpisuje postępu prowadzonego przez inną kartę przeglądarki.
- **Pokój opuszczony** traci zlecenie od razu, a przy włączonym zachowywaniu jego historia
  zostaje na urządzeniu (ARC-09, sekcja „ARC-09 i ARC-08”). Zaproszenie traci zlecenie od
  razu. Wybór „wyłączony” dla pokoju zostaje.
- **Wyłączenie pokoju** (`setRoomExcluded`, wpis `archive/skip:<rid>`): usuwa zlecenie, a pobrane
  wiadomości zostają jak zwykła pamięć podręczna. Wybór jest trwały: zostaje po ponownym
  dołączeniu i po wyłączeniu i włączeniu całości. Znika dopiero przy wylogowaniu razem z
  `server_cache`.
- **Wyłączenie całości** usuwa wszystkie zlecenia (pobrane zostają), wybory pokoi zostają.
- **Kolejność** (`planDownloads`, `downloadOrder`): dla pokoju z polityką `RetentionPolicy.of`,
  która usuwa wiadomości, termin to czas najstarszej wiadomości pokoju w bazie (bez niej:
  ostatnia aktywność `lm`) plus termin przechowywania, nie wcześniej niż teraz. Wszystko
  niepobrane jest starsze, więc serwer usunie najstarszą niepobraną wiadomość najpóźniej w tej
  chwili. Pokoje są sortowane według terminu z dokładnością do doby, potem według ostatniej
  aktywności (najnowsza pierwsza). Pokoje bez terminu idą na końcu, też według aktywności.
  Termin pokoju w toku tylko się przybliża, więc pokój zaczęty zostaje na czele. Kolejka jest
  układana na nowo po zmianie zleceń i co 10 minut.
- **Tempo** bez zmian: jedno żądanie, potem `archiveRequestDelay` (12 s), budżet
  `chat.syncMessages` (5 na minutę, wspólny ze sprawdzaniem usunięć). Przy długim pobieraniu
  uzgadnianie idzie na zmianę z pobieraniem, a nie dopiero po nim.
- **Uzgadnianie bez zbędnych żądań** (`_unchanged`): runda (co godzinę, po każdym połączeniu
  i po zakończeniu pobierania wszystkich pokoi) pomija pokój, gdy jego odcisk się nie zmienił
  i od ostatniego uzgodnienia minęło mniej niż `archiveFullCheckInterval` (doba). Odcisk to
  `_updatedAt` subskrypcji, `_updatedAt` pokoju, `lm` oraz `_id` i `_updatedAt` ostatniej
  wiadomości. Decyzje zapadają dopiero po uzgodnieniu listy pokoi w bieżącym połączeniu
  (`SyncEngine.roomListLive`). Odcisk jest zapamiętany sprzed żądań, więc zmiana w trakcie
  daje uzgodnienie w następnej rundzie. Start pobierania zapisuje odcisk i czas, bo znaczniki
  uzgadniania pochodzą z tej chwili.
- **Stan „aktualna”**: koniec rundy, która przeszła bez błędu przy pobranych wszystkich
  pokojach, zapisuje `archive/checked` i pokazuje go w postępie (`checkedAt`).

### Co zmienia pokój na serwerze (9.1.2, zbadane na serwerze testowym)

| zdarzenie | `_updatedAt` pokoju | `lm` | `_updatedAt` subskrypcji |
|---|---|---|---|
| nowa wiadomość | tak | tak | tak |
| odpowiedź w wątku bez kanału | tak (`msgs`) | nie | tak |
| usunięcie wiadomości ze środka | tak (`msgs`) | nie | nie |
| `rooms.cleanHistory` | tak | nie | nie |
| czyszczenie po terminie (zadanie co minutę) | tak (próba na żywo) | nie | nie |
| przypięcie | tak (wiadomość systemowa) | nie | nie |
| edycja ostatniej wiadomości | tak (`lastMessage`) | nie | nie |
| **edycja starszej wiadomości** | **nie** | nie | nie |
| **reakcja na starszą wiadomość** | **nie** | nie | nie |

Edycje i reakcje starszych wiadomości w pokoju bez innych zmian trafiają na urządzenie
najpóźniej po dobie. Atrapa serwera w testach zmienia teraz `_updatedAt` pokoju przy
usunięciu tak samo jak serwer.

## Ekran i panel pokoju

„Historia na tym urządzeniu” (`device_history_page.dart`, lista: `device_history_rooms.dart`):

- jeden główny przełącznik „Zachowuj historię na tym urządzeniu”, domyślnie wyłączony. Opis
  mówi, co się zbiera (wszystkie pokoje, także szyfrowane, z wątkami, i pokoje dołączone
  później), że zostają wiadomości usunięte po terminie, a ręcznie usunięte znikają, że
  pobieranie trwa tylko przy działającej aplikacji i że wylogowanie usuwa kopię;
- przed włączeniem okno: treść, także z pokoi szyfrowanych, będzie w bazie bez własnego
  szyfrowania (domyślny przycisk to „Anuluj”);
- przy włączonym: „Pobieranie historii” z paskiem postępu, stanem (trwa / czeka na sieć /
  wstrzymane / „Historia aktualna, sprawdzona 23 gru 2026 21:45.”) i „Wstrzymaj”/„Wznów”, bez
  „Pobierz” i „Przestań pobierać”;
- lista „Pokoje” z przełącznikiem przy każdym pokoju (także ukrytym, bez zaproszeń),
  stanem „Pobrany” / „Czeka na pobranie” / „Wyłączony, pobrane wiadomości zostają”,
  szukaniem i „Pokaż więcej” po 50. Nad listą napis: „Wyłączenie pokoju zatrzymuje pobieranie
  jego historii. Wiadomości już pobrane zostają na urządzeniu.”;
- zajęte miejsce i usuwanie zachowanych bez zmian.

Panel informacji o pokoju ma jeden wiersz (`device_history_room_toggle.dart`): „Zachowuj historię
tego pokoju na urządzeniu” z tym samym opisem. Widać go tylko przy włączonym zachowywaniu i
poza zaproszeniami. Widżety mają kolory i rozmiary z motywu, odstępy `EdgeInsetsDirectional`,
a wiersze przełączników scalone etykiety semantyczne (`PreferenceToggle`).

## Konta sprzed zmiany

- Włączone zachowywanie: po aktualizacji automat sam obejmuje wszystkie pokoje. Test buduje
  bazę poprzedniej wersji z samym wpisem `enabled`.
- Pobieranie wybranych pokoi bez zachowywania: zlecenia zostają, nowe pokoje nie dochodzą,
  a ekran pokazuje jak dotąd sekcję „Pobierz całą historię” z „Pobierz”, „Wstrzymaj” i
  „Przestań pobierać”.

## Pomiary

**Żądania pierwszego pobrania na pokój** (domyślne strony: oś 50, archiwum 100; zmierzone na
atrapie, `archive_auto_perf_test.dart`): pokój z 0–50 wiadomościami 1, z 200 wiadomościami 3,
z 1000 wiadomościami 11, każdy wątek ceil(odpowiedzi/100) (150 odpowiedzi: 2). Po każdym
żądaniu jest przerwa 12 s, a samo żądanie trwa zwykle ułamek sekundy, więc liczę 12 s na
żądanie:

| pokoje | małe (≤50 wiad.) | średnie (200 wiad.) | duże (1000 wiad.) | mieszane (80% małych, 16% średnich, 4% dużych) |
|---|---|---|---|---|
| 50 | 10 min | 30 min | 1 h 50 min | ok. 17 min (86 żądań) |
| 200 | 40 min | 2 h | 7 h 20 min | ok. 1 h 9 min (344 żądania) |
| 500 | 1 h 40 min | 5 h | 18 h 20 min | ok. 2 h 52 min (860 żądań) |

Do tego dochodzą wątki i uzgadnianie w trakcie pobierania. Pokój zmieniony od poprzedniej
rundy kosztuje 2 żądania i 2 przerwy, czyli ok. 24 s. Dla przykładu 20 zmienionych pokoi na
godzinę wydłuża pobieranie o ok. 15%. Pokoje bez zmian nie kosztują żądań.

**500 pokoi** (`archive_auto_perf_test.dart`, baza w pliku):

- start konta do pierwszej pełnej listy pokoi: 16 zapytań do bazy z 500 zleceniami wobec 14
  bez archiwum (dochodzi odczyt zleceń). Najlepszy z 3 pomiarów: 19–53 ms wobec 14–36 ms
  (zależnie od obciążenia maszyny). Obejmowanie i układanie kolejki idą po starcie, w tle;
- przerwa po pobraniu połowy, potem restart: pokoje pobrane przed przerwą nie dostają ani
  jednego żądania historii ani uzgadniania, reszta kończy się od miejsca przerwania.

**Stały rytm po pobraniu**: co godzinę tylko pokoje zmienione (2 żądania na pokój), raz na dobę
każdy pokój. Przy 500 pokojach to 1000 żądań na dobę, ok. 3 h 20 min pracy w tle w tempie
12 s na żądanie i 5 `chat.syncMessages` na minutę.

## Próby na żywo

**Warstwa danych** (`packages/rc_data/test/archive_auto_live_test.dart`, tag `live`, serwer
jednorazowy, baza w pliku, DDP przez pośrednika). Przeszło, 1 min 53 s:

| krok | wynik |
|---|---|
| włączenie bez „Pobierz” | 2 grupy (230 wiadomości, wątek z 5 odpowiedziami) pobrane w ok. 2 s |
| nowa grupa i nowa rozmowa bezpośrednia | objęte i pobrane w ok. 1 s |
| zamknięta aplikacja: wiadomość w pobranym pokoju i nowa grupa | po starcie obie na urządzeniu bez otwierania pokoi |
| wyłączony pokój | zero żądań do niego, wiadomość wysłana po wyłączeniu nie trafia na urządzenie |
| brak sieci (zerwane połączenie) | wiadomość z przerwy trafia po połączeniu |
| restart w trakcie pobierania pokoju z 350 wiadomościami | po restarcie mniej niż 4 strony, czyli dokończone od miejsca przerwania |
| czyszczenie po terminie (własna polityka pokoju 0,001 dnia, zadanie co minutę) | serwer usunął 230 wiadomości, na urządzeniu wszystkie zostały, oznaczone jako zachowane |

Na czas próby na serwerze 3200 były włączone `RetentionPolicy_Enabled` i
`RetentionPolicy_Advanced_Precision` z zadaniem `* * * * *`. `RetentionPolicy_AppliesTo*`
zostały wyłączone, więc serwer czyścił tylko pokój testu z własną polityką. Zapis ustawień
wymaga potwierdzenia hasłem (`x-2fa-method: password`). Po próbie ustawienia wróciły do
poprzednich wartości, a konto i pokoje są usunięte (sprawdzone).

**Aplikacja Linux** (własny Xvfb, `linux_live_session.sh`, serwer jednorazowy przez
`flaky_proxy.py`, konta i pokoje z pomocnika z f22, na koniec usunięte):

- ekran przed włączeniem: przełącznik wyłączony, opis, brak „Pobierz” i listy pokoi;
- po kliknięciu okno o braku szyfrowania, potem „Włącz”: od razu „Pokoje: 0 z 2… Trwa
  pobieranie.” i lista pokoi;
- nowy kanał i nowa rozmowa bezpośrednia od drugiego konta: po chwili „Pokoje: 2 z 4”, oba na
  liście;
- wyłączenie kanału na liście: „Wyłączony, pobrane wiadomości zostają”, w bazie wpis
  `skip:<rid>`, licznik spadł do 3;
- restart aplikacji, gdy grupa miała 50 ze 120 wiadomości. Przy zamkniętej aplikacji wiadomość
  w objętym kanale i w wyłączonym. Po starcie grupa dokończona (120), wiadomość z objętego
  kanału jest, z wyłączonego nie;
- `flaky_proxy.py` na `down`, dwie wiadomości (kanał i rozmowa bezpośrednia), potem `up`: obie
  na urządzeniu;
- po rundzie: „Pokoje: 3 z 3, pobrane wiadomości: 71. Historia aktualna, sprawdzona 23 gru
  2026 21:45.”;
- panel informacji o kanale: wiersz „Zachowuj historię tego pokoju na urządzeniu” z opisem.

Czyszczenia po terminie nie powtarzałem w aplikacji. Ta sama ścieżka (REST, DDP, baza w pliku)
przeszła w próbie warstwy danych.

## Testy

Nowe (każdy bez zmiany nie przechodzi):

- `packages/rc_data/test/archive_auto_test.dart`: wszystkie rodzaje pokoi bez zaproszeń; nowe
  pokoje (dołączenie, rozmowa bezpośrednia, przyjęte zaproszenie, pokój dodany bez
  połączenia); pokój i wiadomości przy wyłączonej aplikacji oraz stan „aktualna” po restarcie;
  opuszczony pokój; trwałe wyłączenie pokoju; wyłączenie całości; konta sprzed zmiany (oba
  przypadki); kolejność (funkcja i integracja: cichy pokój bliski utraty historii przed
  aktywnym, rozmowa bez polityki na końcu); runda pomija niezmienione, a uzgadnia nową
  wiadomość, usunięcie i odpowiedź w wątku; edycja starszej wiadomości najpóźniej po „dobie”;
  `checkedAt`; uzgadnianie w trakcie długiego pobierania.
- `packages/rc_data/test/archive_auto_perf_test.dart`: 500 pokoi (start, lista pokoi, restart)
  i liczba żądań na pokój.
- `packages/rc_data/test/archive_auto_live_test.dart`: próba na żywo (tag `live`, sama się
  pomija bez `RC_AUTO_URL`).
- `test/local_search/device_history_page_test.dart`: opis i okno przed włączeniem (z
  anulowaniem), automat bez „Pobierz” z postępem, „aktualna” z datą i wstrzymaniem, lista
  pokoi (wyłączenie, przywrócenie, szukanie, brak zaproszeń, ukryte, „Pokaż więcej”), tryb
  sprzed automatu, brak przepełnień przy 320 px i tekście ×2 także z automatem.
- `test/room_info/room_panels_flow_test.dart`: wiersz panelu tylko przy włączonym
  zachowywaniu, wyłączenie i przywrócenie pokoju.

Zmienione: testy ARC-01 ścieżki „pokój bez pobierania” w `archive_test.dart` wyłączają pokój
z automatu. Inaczej włączenie zmieniałoby je w test pokoju pobieranego, a tamta ścieżka nadal
istnieje dla pokoi wyłączonych. Test odstępów w `archive_download_test.dart` zmienia w przerwie
oba pokoje, bo pokój bez zmian jest teraz pomijany. `fastConfig` atrapy ma
`archiveRequestDelay: 0`, bo włączenie archiwum samo pobiera. Wzorce zrzutów szukania
lokalnego odświeżone (nowy opis i lista pokoi).

Wyniki: `tool/check.sh --live --golden`: wszystkie kroki OK. Testy na żywo z innych etapów
same się pomijają bez swoich zmiennych. Mój test na żywo uruchomiłem osobno na serwerze
jednorazowym: przeszedł. W pierwszym przebiegu bramki raz nie przeszedł
`search_deletions_test.dart: po odmowie z powodu limitu serwera sprawdza ponownie`. Ten test
zależy od czasu (czeka 50 ms na ponowienie po 20 ms) i nie włącza archiwum. Osobno przeszedł
3 razy z 3, w powtórzonej bramce też.

## Decyzje

- Automat to samo ustawienie `enabled`, bez osobnego wpisu. Dzięki temu punkt 4 nie wymaga
  migracji.
- Wyłączenie całości usuwa też zlecenia wybranych pokoi sprzed automatu. Kto pobierał wybrane
  pokoje, potem włączył i wyłączył zachowywanie, traci te zlecenia, a pobrane wiadomości
  zostają.
- Okno o braku szyfrowania pokazuję przy każdym włączeniu z wyłączonego, nie tylko pierwszym:
  mniej stanu, a po wylogowaniu i tak trzeba by pytać od nowa.
- Bez zachowywania i bez zleceń ekran nie ma już sekcji „Pobierz”. Pobieranie zaczyna się
  głównym przełącznikiem.
- Wyłączony pokój nie jest uzgadniany. Dlatego jego pobrane wiadomości to zwykła pamięć
  podręczna: przy pobraniu pokoju od nowa (duża luka) mogą zniknąć te młodsze niż termin. Te
  usunięte przez serwer po terminie zostają, jak w ARC-01.
- „Wyłączony” jest zapisany przy pokoju, nie przy subskrypcji: zostaje po opuszczeniu i ponownym
  dołączeniu.
- Termin utraty liczę z najstarszej wiadomości w bazie, czyli najpóźniejszy możliwy. Wcześniejszego
  nie da się ustalić bez żądania. Kolejka woli więc pokoje, które za chwilę stracą całą
  historię (cichy pokój z ostatnią wiadomością sprzed prawie terminu) niż ruchliwe, które
  tracą ją po kawałku tak czy inaczej.
- Lista pokoi na ekranie pokazuje też pokoje ukryte, bo archiwum je obejmuje. Do listy dochodzi
  `watchRooms(includeHidden: true)`.
- W panelu pokoju przełącznik jest osobnym widżetem, a w `info_panel.dart` dochodzi jeden wiersz
  i import.

## Ograniczenia: kiedy wiadomość może jednak zginąć

1. Aplikacja nie działała dłużej niż termin przechowywania: serwer usunął wiadomości, zanim
   urządzenie mogło je pobrać.
2. Po starcie runda uzgadnia zmienione pokoje po kolei: 2 żądania i ok. 24 s na pokój, przy
   budżecie 5 `chat.syncMessages` na minutę. Przy setkach zmienionych pokoi ostatni dochodzi
   po godzinach. Runda idzie teraz według terminu utraty, jak pierwsze pobranie (ARC-08), więc
   pokój bliski terminu jest na początku. Pokoje z tym samym terminem (z dokładnością do doby)
   mogą jednak dalej czekać godzinami.
3. Pierwsze pobranie dużego konta trwa godziny (patrz pomiary). Z ruchliwych pokoi czekających
   w kolejce serwer w tym czasie dalej usuwa najstarsze wiadomości. Kolejność to ogranicza,
   ale tempo zostaje.
4. Pokój wyłączony: nowych wiadomości się nie zbiera (zgodnie z wyborem).
5. Pokój opuszczony: historia zostaje (ARC-09), ale tylko do chwili wyjścia. Zmian w pokoju
   po wyjściu urządzenie nie widzi. Wiadomości z czasu nieobecności dochodzą dopiero po
   powrocie do pokoju, jeśli serwer jeszcze je ma.
6. Edycja albo reakcja starszej wiadomości w pokoju bez innych zmian dochodzi najpóźniej po
   dobie. Jeśli serwer usunie wiadomość wcześniej, zostaje jej poprzednia wersja.
7. W przeglądarce: włączenie w innej karcie ta karta zobaczy przy najbliższej zmianie
   subskrypcji albo po przeładowaniu. Przeglądarka może sama usunąć dane (ostrzeżenie na
   ekranie było już wcześniej).
8. Dobowe sprawdzenie jest rozłożone (ARC-08): każdy pokój ma stałą porę w dobie, zależną od
   jego id, i jest sprawdzany raz na dobę po jej minięciu. Pokoje pobrane jednego dnia nie
   wpadają więc razem w jedną rundę.

## Czego nie zrobiłem

- Strona szukania (`local_search_page.dart`, poza zakresem plików) ma nadal przycisk „Pobierz
  całą historię”, który prowadzi do ekranu historii. Przy działającym automacie warto go ukryć
  albo zmienić na „Historia na tym urządzeniu”.
- Licznik „pobrane wiadomości” obejmuje pierwszą stronę pokoju (ARC-08) i od ARC-11 jest
  liczbą wiadomości pokoju w bazie, więc wiadomość pobrana dwa razy liczy się raz. Od ARC-12
  zmienia się też po uzgodnieniu, powrocie do pokoju i każdej innej zmianie wiadomości pokoju.
- Pokoje szyfrowane sprawdziłem testami na atrapie, nie na żywo (próba wymagałaby kluczy E2EE).
- Nie zmieniałem `docs/BACKLOG.md` (poza zakresem plików).

## Co można odhaczyć

- **ARC-07** Pełny automat: włączenie zachowywania historii samo pobiera wszystkie pokoje i
  obejmuje nowe, z możliwością wyłączenia pojedynczego pokoju.

## ARC-09 i ARC-08

### Historia opuszczonego pokoju (ARC-09)

**Dane** (`packages/rc_data`): przy zniknięciu subskrypcji z włączonym zachowywaniem
`LocalStore` nie kasuje pokoju, tylko zapisuje wpis `archive/left:<rid>` (chwila wyjścia,
subskrypcja, pokój bez ostatniej wiadomości, stan zlecenia). Wiadomości pokoju dostają
`archivedAt` = chwila wyjścia, więc żadne uzgadnianie ich nie usunie. Pokój znika z listy,
liczników, zleceń i rundy. `SyncEngine` nie otwiera go, nie pobiera historii ani okien przy
skoku do wiadomości (starsze strony czyta tylko z bazy). Czy pokój jest opuszczony, sprawdza
zbiór w pamięci, odświeżany po zapisie tabeli `server_cache`, więc zwykłe pokoje nie mają
dodatkowych zapytań (`plain_perf_test` bez zmian).

- Wyjście tutaj, wyrzucenie, wyjście na innym urządzeniu i przy zamkniętej aplikacji działają
  tak samo, bo wszystkie kończą się zniknięciem subskrypcji (zdarzenie albo lista pokoi).
- **Skasowanie pokoju** usuwa historię. Serwer 9.1.2 wysyła przy `rooms.delete` tylko
  usunięcie subskrypcji, jak przy wyjściu. Dlatego `removedRoomCheckDelay` (2 s) po takim
  zdarzeniu silnik pobiera zmiany listy pokoi (`rooms.get` z `remove`) i kasuje pokoje z tej
  listy. Skasowanie pokoju już opuszczonego wychodzi przy najbliższej synchronizacji listy,
  a po przerwie dłuższej niż kosz serwera przez `rooms.info` (ARC-11).
- **Powrót do pokoju**: wpis znika, zlecenie wraca jako pobrane (bez pobierania od nowa) i od
  razu idzie do uzgadniania: zmiany i usunięcia od chwili wyjścia trafiają na urządzenie.
  Zlecenie powstaje w tej samej transakcji, w której znika wpis (ARC-11), a pokój wyłączony
  dostaje zlecenie tylko na uzgodnienie czasu nieobecności.
- **Szyfrowanie**: odszyfrowana treść zostaje, nieodszyfrowane wiadomości i klucz pokoju
  znikają. Wpis opuszczonego pokoju (a z nim eksport) nie ma kluczy pokoju (`E2EKey`,
  `E2ESuggestedKey`, `oldRoomKeys`, `suggestedOldRoomKeys`) ani szkiców.
- **Usuń historię** (`deleteLeftRoom`), wyjście z zaznaczonym „Usuń też historię”, wylogowanie
  i usunięcie zachowanych kasują wpis i wiadomości. Kopie plików z tych pokoi usuwa
  `FileKeeper` (`missingMessages`). Eksport i przywracanie przenoszą opuszczone pokoje
  (`ArchiveBatch.left`), a pokój w innym stanie niż w pliku rozstrzyga ARC-11.

**Aplikacja**:

- „Historia na tym urządzeniu”: sekcja „Opuszczone pokoje” (nazwa, data wyjścia, liczba
  wiadomości, „Otwórz” i „Usuń historię” z potwierdzeniem). Pokazuje się tylko, gdy są takie
  pokoje.
- Ekran pokoju: oś z bazy i pasek „Kopia historii na tym urządzeniu. Pokój opuszczono …” w
  miejscu pola pisania. W nagłówku zostają tylko szukanie i wątki. Menu wiadomości ma samo
  kopiowanie. Bez oznaczania jako przeczytany, obecności, ról, paska połączenia i
  obserwowania wątków. Opuszczony kanał publiczny (bez kodu dołączenia) ma na pasku
  „Dołącz”, bo katalog i odnośniki otwierają ten sam widok. Powrót do pokoju na otwartym
  ekranie otwiera zwykły pokój.
- Szukanie: opuszczone pokoje są w wynikach z dopiskiem „(opuszczony)”, w filtrze pokoju i w
  `w:`. Szukanie w panelu opuszczonego pokoju działa tylko na urządzeniu.
- Okno wyjścia przy włączonym zachowywaniu mówi, że historia zostanie, i ma pole „Usuń też
  historię z tego urządzenia” (domyślnie odznaczone).

### Uzgadnianie (ARC-08)

- Runda układa zmienione pokoje według terminu utraty (`planDownloads`), jak pierwsze
  pobranie.
- Pełne sprawdzenie pokoju bez zmian jest raz na dobę, o stałej porze wyliczonej z id
  pokoju.
- Licznik „pobrane wiadomości” dolicza pierwszą stronę pokoju. Od ARC-11 to liczba
  wiadomości pokoju w bazie po każdej stronie, nie suma stron, a od ARC-12 także po
  uzgodnieniu (sekcja „ARC-12”).

### Co zmienia pokój na serwerze przy wyjściu (9.1.2)

| zdarzenie | strumień użytkownika | `rooms.get` `remove` |
|---|---|---|
| `rooms.leave`, wyrzucenie | usunięta subskrypcja | nie |
| `rooms.delete` | usunięta subskrypcja (bez usunięcia pokoju) | tak |
| `teams.delete` | zmiana pokoju i usunięta subskrypcja | tak |
| skasowanie pokoju już opuszczonego | nic | tak, do 30 dni (kosz) |
| jak wyżej, po ponad 30 dniach | nic | nie; `rooms.info`: 400 `error-room-not-found` (ARC-11) |

### Próba na żywo aplikacji Linux

Serwer jednorazowy 9.1.2 (własny projekt compose, na koniec usunięty z wolumenami), własny
Xvfb przez `linux_live_session.sh`, renderowanie bez Impellera. Konta i pokoje z prefiksem
testu, na koniec usunięte.

| krok | wynik |
|---|---|
| włączenie zachowywania, 5 pokoi po 30 wiadomości | „Pokoje: 5 z 5, pobrane wiadomości: 150” (licznik z pierwszą stroną) |
| wyjście z kanału z okna (pole odznaczone) | kanał znika z listy, w „Opuszczone pokoje” 31 wiadomości (z wiadomością o wyjściu) |
| wyrzucenie z grupy przez właściciela | grupa w „Opuszczone pokoje”, 30 wiadomości |
| skasowanie grupy na serwerze | znika z listy i z urządzenia, nie ma jej w „Opuszczone pokoje” |
| wyrzucenie przy zamkniętej aplikacji | po starcie pokój w „Opuszczone pokoje” |
| „Otwórz” | oś z paskiem i datą wyjścia, tylko szukanie w nagłówku, menu wiadomości z samym kopiowaniem |
| szukanie | wyniki z „(opuszczony)”, filtr pokoju z czterema opuszczonymi, `w:f30a-kanal` |
| serwer zatrzymany | opuszczony kanał otwiera się, skok do wyniku i „Przejdź do najnowszych” działają |
| powrót do pokoju (zaproszenie), w czasie nieobecności usunięta wiadomość i nowa | pokój wraca na listę, usuniętej nie ma, nowa jest |
| wyjście z zaznaczonym „Usuń też historię” | pokoju nie ma w „Opuszczone pokoje” |
| „Usuń historię” | pokój znika z sekcji |
| skasowanie pokoju już opuszczonego, restart | pokój znika z sekcji |
| wylogowanie | baza konta pusta, także wpisy `left:` |

Próba znalazła błąd: opuszczony kanał pytał serwer o role (`rooms.roles`) przy otwarciu i po
powrocie połączenia. Poprawione w `room_page.dart`: role pobierają się dopiero, gdy wiadomo,
że pokój nie jest opuszczony.

Druga próba (przegląd, osobny serwer jednorazowy i konta `f30r-`) dodatkowo:

| krok | wynik |
|---|---|
| wyjście z kanału, kanał z katalogu | widok opuszczonego kanału z „Dołącz”, po dołączeniu zwykły pokój bez powtórzeń |
| czyszczenie przez serwer (krótki termin tylko na serwerze jednorazowym) przy opuszczonym kanale, potem zaproszenie | 12 wyczyszczonych wiadomości zostaje jako archiwalne, nowa dochodzi, bez powtórzeń |
| „Usuń historię”, wyjście z „Usuń też historię” | w pliku bazy nie ma treści tych pokoi |

Przegląd poprawił: klucze pokoju i szkice we wpisie opuszczonego pokoju (i w eksporcie),
brak „Dołącz” (z katalogu otwierał się tylko widok opuszczonego kanału), dzwonek
obserwowania wątku w opuszczonym pokoju (żądanie do serwera) i pełne sprawdzenie częstsze niż
raz na dobę.

### Testy ARC-09 i ARC-08

- `packages/rc_data/test/archive_left_test.dart` (13): wyjście bez żądań do pokoju,
  usunięcie przez kogoś (także przy wyłączonej aplikacji), bez zachowywania jak dotąd, pokój
  wyłączony, szyfrowanie, skasowanie pokoju (zdarzenie i lista pokoi), powrót ze scaleniem,
  „Usuń historię”, wyjście z „Usuń też historię”, usunięcie zachowanych, pliki, eksport i
  przywracanie, wylogowanie.
- `archive_auto_test.dart`: wyjście zostawia historię, kolejność rundy, rozłożone sprawdzenie,
  licznik z pierwszą stroną.
- `test/room/left_room_test.dart`, `test/local_search/left_rooms_test.dart`: ekran pokoju,
  sekcja, szukanie, okno wyjścia, klawiatura, czytnik ekranu, 320 px i tekst ×1,5 i ×2.
- `test/local_search/left_rooms_golden_test.dart`: 5 motywów × desktop/dotyk (sekcja, ekran
  pokoju, okno wyjścia).
- `room_panels_flow_test.dart` (wyjście z zaznaczonym polem), `file_keeper_test.dart`
  (kopie plików zapomnianych pokoi).

### Ograniczenia ARC-09

- Obrazy w opuszczonym pokoju bez kopii pliku na urządzeniu ładują się dalej z adresu na
  serwerze (o ile serwer je wyda). Awatary tak samo.
- Pokój wyłączony z zachowywania też zostaje po wyjściu (to, co już było w bazie). Od ARC-11
  zostaje też po powrocie, z odpowiedziami w wątkach.
- Skasowanie pokoju już opuszczonego aplikacja rozpoznaje przez `remove` z `rooms.get`, a po
  przerwie dłuższej niż kosz serwera (30 dni) przez `rooms.info` (ARC-11).
- „Dołącz” jest tylko w opuszczonym kanale publicznym bez kodu dołączenia. Do grupy
  prywatnej albo kanału z kodem wraca się przez zaproszenie.

## ARC-11: domknięcie przeglądu ARC-09

Jedna zasada dla wszystkich miejsc, które kasują wiadomości (`forgetWindowlessReplies` po
pobraniu najnowszej strony, `resetRoomMessages`, `ageArchiveCandidates`): historii pokoju
z zleceniem archiwum nie kasują (`_kept`). ARC-11 dba, żeby pokój z zachowaną historią
miał zlecenie w każdej chwili, także w trakcie powrotu. Zlecenie jest sprawdzane w tej
samej transakcji co usunięcie, więc powrót nie wejdzie między sprawdzenie a usunięcie.

1. **Wyścig przy powrocie.** Odtworzony testem z kolejnością zdarzeń: po `takeRejoined`,
   a przed zapisem zlecenia, `forgetWindowlessReplies` z `_loadLatest` kasował zachowane
   odpowiedzi w wątkach (test: 0 zamiast 3). Teraz `takeRejoined` zapisuje zlecenie w tej
   samej transakcji, w której zdejmuje `archivedAt` i wpis opuszczonego pokoju. Bez
   zachowywania pokój wraca jak dotąd (bez wpisu historii nie było). Przegląd znalazł
   jeszcze węższe okno: `forgetWindowlessReplies` i `resetRoomMessages` sprawdzały
   zlecenie przed swoją transakcją, więc powrót między sprawdzeniem a usunięciem kasował
   odpowiedzi w wątkach albo całą historię pokoju (test wstawia powrót dokładnie w to
   miejsce przez `QueryInterceptor` bazy: 0 zamiast 3 odpowiedzi, 0 zamiast 11
   wiadomości). Teraz sprawdzenie jest w transakcji usunięcia.
2. **Pokój wyłączony, opuszczony i odzyskany.** Odtworzone: odpowiedzi w wątkach znikały.
   Teraz taki pokój dostaje zlecenie „raz” (`once`): ta sama transakcja, uzgodnienie zmian
   i usunięć z czasu nieobecności, potem ustawienie zwykłego stanu pokoju i zdjęcie zlecenia.
   Pokój zostaje wyłączony, nie liczy się do postępu, a pobrane wiadomości zostają, jak
   obiecuje opis. Usunięte ręcznie w czasie nieobecności znikają.
3. **Przywrócenie pliku na urządzeniu w innym stanie pokoju.** Pokój dołączony w pliku,
   a tu nieznany albo opuszczony: trafia do „Opuszczone pokoje” z dopiskiem „Przywrócono
   z pliku, stan z …” (data zapisu pliku z opisu pliku, bo chwili wyjścia nie znamy), bez
   wiersza pokoju i zlecenia; na pasku w pokoju „Kopia historii przywrócona z pliku, stan
   z …”. Gdy tu pokój jest opuszczony, wiadomości dostają datę wyjścia z tego urządzenia.
   Odwrotnie (opuszczony w pliku, tu dołączony): wiadomości zwykłe, bez wpisu. Mapa zmian
   dat (`_rewrite`) jest czyszczona przy każdym nowym pliku (`beginRestore`). Wpis pokoju
   z pliku ma zlecenie ze znacznikami eksportu: gdy subskrypcja przyjdzie później
   (przywrócenie przed pierwszą listą pokoi, bez sieci albo ze starą listą), powrót
   uzgadnia zmiany i usunięcia od chwili zapisu pliku jak zwykłe przywrócenie. Wcześniej
   wracał bez znaczników i wiadomości usunięte w tym czasie zostawały (test). Bez listy
   pokoi takie pokoje do pierwszej synchronizacji listy widać w „Opuszczone pokoje”.
4. **Opuszczony pokój i wiadomości z archiwum bez żądań, które muszą zawieść.** Wątek
   opuszczonego pokoju nie pyta serwera wcale (także o wiadomość początkową i starsze
   odpowiedzi); bez wiadomości początkowej w bazie widok od ARC-12 pokazuje zachowane
   odpowiedzi i nad nimi „Wiadomości, od której zaczął się wątek, nie ma na tym
   urządzeniu.”. Wątek
   pokoju dołączonego, którego wiadomości początkowej serwer nie zna, a odpowiedzi zachowało
   archiwum, jest tylko lokalny (serwer odmówiłby listy odpowiedzi). Bloki UiKit wiadomości
   z archiwum są widoczne, ale bez akcji, blok rozmowy wideo nie pyta
   `video-conference.info` (zostaje karta „Rozmowa wideo”), a początek wątku nad odpowiedzią
   z kanału szuka tylko w bazie (`findMessage(local: true)`). Oznaczanie jako przeczytane
   i reakcje były już wyłączone. Ankiety to bloki UiKit aplikacji, więc obejmuje je to samo.
5. **Skasowanie pokoju opuszczonego ponad 30 dni temu.** Źródła 9.1.2 (obraz
   `rocket.chat:9.1.2`): `rooms.info` szuka pokoju przez `findRoomByIdOrName`, który dla
   nieistniejącego rzuca 400 `error-room-not-found`, a brak dostępu to 403
   `error-forbidden`; kosz (`rocketchat__trash`) ma indeks TTL 30 dni. Sprawdzone też na
   żywo (grupa bez dostępu: 403, po skasowaniu i id nieistniejący: 400). Dlatego po
   przerwie w synchronizacji listy dłuższej niż 29 dni (`roomTrashKeep`, znacznik
   `roomListAt`) silnik pyta `rooms.info` o każdy opuszczony pokój i kasuje historię tylko
   przy `error-room-not-found`. Każda inna odpowiedź i błąd sieci zostawia historię. Bez
   takiej przerwy żadnych dodatkowych żądań.
6. **Licznik pobranych** to liczba wiadomości pokoju w bazie (strony na styku i odpowiedzi
   pokazane też na kanale liczą się raz); od ARC-12 odświeżany po każdej zmianie wiadomości
   pokoju, nie tylko po stronie. Automat na koncie bez pokoi pokazuje „Konto nie
   ma teraz żadnych pokoi. Historia pokoi, do których dołączysz, będzie pobierana sama.”
7. **Przywracanie** (f31): licznik pobranych zaraz po przywróceniu jest z bazy, a liczby
   „Miejsce na urządzeniu” odświeżają się po przywróceniu. Kopie większe niż limit jednego
   pliku na tym urządzeniu: po sprawdzeniu pliku, przed zapisem, okno „Duże pliki
   w archiwum” mówi, ile ich jest i ile zajmują, z wyborem „Przywróć mimo limitu” albo
   „Pomiń duże pliki” (zamknięcie przerywa bez zmian). Limitu miejsca na wszystkie kopie nie
   da się pominąć, bo kopie w tle i tak usunęłyby najstarsze. Wynik podaje liczbę
   pominiętych kopii.
8. **Opuszczony pokój szyfrowany.** Na tym urządzeniu kopia pliku dalej się otwiera:
   odszyfrowana treść wiadomości zostaje z kluczem pliku. Plik archiwum nie ma kluczy
   plików, a nowe urządzenie nie ma klucza pokoju (konto już w nim nie jest), więc nie
   odtworzy klucza pliku z szyfrogramu i kopii nie otworzy. Takich kopii eksport więc nie
   zapisuje (`lockedFileMessages`), a wynik zapisu mówi, ile pominął. Kopii z pokoju
   szyfrowanego, który dopiero przywrócenie umieszcza w opuszczonych, od ARC-12 nie
   przywraca też przywracanie (sekcja „ARC-12”).

### Próba na żywo ARC-11

`packages/rc_data/test/archive_left_live_test.dart` (tag `live`) na serwerze testowym
9.1.2, na jednorazowych kontach `f33a-…` (usunięte po próbie): grupa z wątkiem
i odpowiedzią pokazaną na kanale, pobranie, wyrzucenie konta, oś i wątek opuszczonego
pokoju (także bez wiadomości początkowej w bazie) bez żadnego żądania o pokój i wątek,
zmiany w czasie nieobecności, zaproszenie z powrotem: baza równa serwerowi, odpowiedzi
w wątku są, nic nie zostaje archiwalne. Potem eksport, wyrzucenie i przywrócenie na nowym
urządzeniu: pokój w opuszczonych z `fromFile` i datą zapisu pliku, bez żądań o pokój;
plik z opuszczonym pokojem przywrócony na urządzeniu, które wróciło: bez wpisu i bez
wiadomości archiwalnych. Przeszło.

Aplikacja Linux (debug, własny Xvfb, osobny katalog domowy) na tym samym serwerze,
z podglądem żądań HTTP (tshark): włączenie zachowywania, grupa z wątkiem pobrana („pobrane
wiadomości: 10” przy 10 wiadomościach, z odpowiedzią pokazaną też na kanale), wyrzucenie:
sekcja „Pobieranie historii” mówi, że konto nie ma pokoi, a pokój jest w „Opuszczone
pokoje”. Otwarcie pokoju i wątku: oś, początek wątku nad odpowiedzią z kanału i trzy
odpowiedzi, bez żadnego żądania o pokój ani wątek (jedyne to ogólne `commands.list`).
Zaproszenie z powrotem przy otwartym pokoju: zwykły pokój z polem pisania, wątek z trzema
odpowiedziami, uzgodnienie (`chat.syncMessages`, `rooms.history`, `chat.getThreadMessages`).
Przywrócenia pliku nie próbowałem w aplikacji (okna wyboru pliku); ten przypadek sprawdza
próba warstwy danych wyżej.

Przegląd powtórzył próbę aplikacji Linux (własne Xvfb, osobny katalog domowy, własna
szyna sesji z atrapą portalu wyboru plików, która zwraca stały plik) na kontach `f33r-…`:
licznik 11 przy 11 wiadomościach, po wyrzuceniu otwarcie pokoju, wątku, menu wiadomości,
nieaktywnego przycisku UiKit i karty rozmowy wideo bez żadnego żądania o pokój (tylko
`commands.list` i awatar). Powrót: oś z wiadomością z czasu nieobecności, wątek z trzema
odpowiedziami. Zapis do pliku, drugie wyrzucenie i przywrócenie na drugim urządzeniu
(czysty katalog domowy): pokój w „Opuszczone pokoje” z „Przywrócono z pliku, stan z …”
i datą zapisu pliku, 14 wiadomości, bez żądań. Usunięcie wiadomości na serwerze
i zaproszenie z powrotem: drugie urządzenie uzgodniło od znacznika z pliku
(`chat.syncMessages` z `next` z eksportu), baza równa serwerowi. Statusy `rooms.info` (403 bez dostępu, 400 po skasowaniu)
sprawdzone osobnym żądaniem na jednorazowej grupie.

### Testy ARC-11

- `archive_left_test.dart`: obie kolejności powrotu (z drugim `LocalStore` na tej samej
  bazie: `forgetWindowlessReplies` i `resetRoomMessages` po `takeRejoined`), pokój
  wyłączony przy powrocie, `rooms.info` po przerwie (brak pokoju, brak dostępu, istniejący
  kanał, bez żądań po krótkiej przerwie), wątek bez wiadomości początkowej (opuszczony
  i dołączony z archiwum), przywrócenie w każdym układzie stanów, kopie z opuszczonego pokoju
  szyfrowanego. `archive_auto_test.dart`: licznik bez podwójnego liczenia.
  `archive_transfer_test.dart` (rc_data): licznik zaraz po przywróceniu.
- Aplikacja: `archive_transfer_test.dart` (pytanie o duże pliki: zapis mimo limitu,
  pominięcie, przerwanie bez zmian, brak pytania bez dużych plików; pominięte kopie
  z opuszczonych pokoi szyfrowanych; data zapisu pliku przekazana bazie),
  `archive_transfer_ui_test.dart` (okno, wyniki, klawiatura, czytnik, 320 px przy ×1,5
  i ×2, odświeżenie miejsca), `device_history_page_test.dart` (konto bez pokoi),
  `left_rooms_test.dart` i `left_room_test.dart` (pokój z pliku, początek wątku tylko
  z bazy), `uikit_content_test.dart`, `video_conf_block_test.dart` (wiadomość z archiwum).
- Złote obrazy `archive_transfer_large_*` (5 motywów × desktop/dotyk): wynik
  z pominiętymi kopiami i okno „Duże pliki w archiwum”.
- Każdy test zmiany zachowania przechodzi tylko ze zmianą (sprawdzone na kodzie sprzed niej).
- Przegląd: `archive_left_test.dart`, „powrót między sprawdzeniem zlecenia a usunięciem”
  i „… a pobraniem pokoju od nowa” (powrót wstawiony między odczyt zlecenia i zapis) oraz
  „przywrócenie przed listą pokoi z serwera”.

### Ograniczenia ARC-11

- Wątek opuszczonego pokoju bez wiadomości początkowej w bazie: od ARC-12 pokazuje
  odpowiedzi z bazy z opisem, że początku nie ma na tym urządzeniu.
- Początek wątku nad odpowiedzią w opuszczonym pokoju, gdy wiadomości początkowej nie ma
  w bazie, to sam opis „Odpowiedź w wątku”.
- Wiadomość rozmowy wideo usunięta przez serwer po terminie w pokoju dołączonym też
  pokazuje samą kartę, choć serwer mógłby jeszcze znać rozmowę.
- Licznik „pobrane wiadomości” zmieniał się tylko przy pobieraniu stron, a kopie plików
  z pokoju szyfrowanego, który po przywróceniu trafia do opuszczonych, były przywracane.
  Oba poprawia ARC-12.

## ARC-12: drobiazgi z przeglądu ARC-11

Każdy punkt najpierw potwierdzony testem, który bez zmiany nie przechodzi.

1. **Licznik „pobrane wiadomości” po uzgodnieniu.** Odtworzone testem z powrotem do pokoju
   i wiadomością z przerwy w połączeniu: licznik 14, w bazie 15 (dokładnie jak w przeglądzie).
   Licznik liczył pokój tylko po pobranej stronie i przy powrocie, przed uzgodnieniem.
   Teraz archiwum słucha `LocalStore.messageChanges` (zbiór pokoi przy każdym zapisie
   wiadomości), zbiera pokoje ze zleceniem i po `SyncConfig.archiveCountDelay` (2 s) liczy
   każdy z nich raz (`roomMessageCount`, jedno zapytanie na pokój), dla wszystkich zmian
   z tej chwili, a nie przy każdej wiadomości. Zapis zlecenia tylko, gdy liczba się
   zmieniła. Samo liczenie czyta tylko indeks osi pokoju (po przeglądzie, niżej). Dzięki temu licznik zgadza się z bazą także po usunięciach z uzgadniania,
   po przywróceniu i po wiadomościach z otwartego pokoju. Zmiany ogłaszane bez pokoi
   (zapis innej karty przeglądarki) liczy tamta karta; własne zapisy przychodzą z pokojami.
   Zatrzymanie archiwum anuluje odliczanie i czeka na trwające liczenie.
2. **Kopie plików pokoju szyfrowanego, który po przywróceniu trafia do opuszczonych.**
   Odtworzone: przywracanie zapisywało takie kopie. Przywracanie czyta porcje wiadomości
   przed kopiami, więc przy każdej kopii pyta bazę `lockedFileMessages` (szyfrowana
   wiadomość z pokoju opuszczonego tutaj) i takiej kopii nie zapisuje. Wynik ma osobną
   liczbę `locked`, a komunikat po przywróceniu dopisuje „Pominięte kopie plików
   z opuszczonych pokoi szyfrowanych: N. Bez klucza pokoju nie dałoby się ich otworzyć.”
   (stan cubitu `locked`, wspólny z zapisem, który wcześniej trzymał tę liczbę
   w `skipped`). Gdy lista pokoi z serwera jeszcze nie przyszła (brak znaczników
   `roomListSynced` i `subscriptions`), `lockedFileMessages` nic nie blokuje: pokój bez subskrypcji może się
   okazać dołączony, a wtedy jego klucz odtworzy klucz pliku, więc kopia zostaje. Test na
   bazie: przed listą pokoi kopie nie są blokowane, a po liście pokój okazuje się dołączony;
   z listą, w której pokoju nie ma, kopie są blokowane. Pytanie o duże pliki przed zapisem
   liczy jeszcze takie kopie (sprawdzanie pliku nie zmienia bazy, więc stanu pokoju nie zna).
3. **Teksty pustych stanów.** Na koncie, którego wszystkie pokoje są wyłączone, sekcja
   „Pobieranie historii” była pusta (nie było postępu, a pokoje były). Teraz: „Wszystkie
   pokoje są wyłączone na liście niżej, więc historia nie jest pobierana. Historia pokoi,
   które tam włączysz albo do których dołączysz, będzie pobierana sama.” (obszar na żywo
   dla czytnika). Lista „Pokoje” konta bez pokoi pokazuje „Konto nie ma teraz żadnych
   pokoi.” zamiast „Żaden pokój nie pasuje.”, także przy pustym polu szukania; przed
   pierwszą listą pokoi z serwera nie pokazuje żadnego z tych tekstów.
4. **Zatrzymanie archiwum w trakcie powrotu do pokoju.** Odtworzone testem, który zatrzymuje
   archiwum zaraz po odczycie pokoi, do których konto wróciło (`QueryInterceptor` na
   zapytaniu `rejoinedRooms`): `takeRejoined` zdejmował `archivedAt` i wpis bez zlecenia,
   a potem `forgetWindowlessReplies` i `resetRoomMessages` kasowały odpowiedzi w wątkach
   i całą historię pokoju (0 zamiast 3 odpowiedzi). Teraz przy włączonym zachowywaniu
   zlecenie powstaje w tej samej transakcji zawsze, także po zatrzymaniu; zapisane czeka
   na następne uruchomienie, które uzgadnia pokój jak po zwykłym powrocie (test na pliku
   bazy z ponownym startem konta).
5. **Wątek opuszczonego pokoju bez wiadomości początkowej.** Baza dawała odpowiedzi
   (test rozszerzony), ale `ThreadCubit` bez rodzica od razu przechodził w stan
   „niedostępny”. Teraz w opuszczonym pokoju wątek bez rodzica jest gotowy: odpowiedzi
   z bazy, a w miejscu wiadomości początkowej (po wczytaniu całości) „Wiadomości, od której
   zaczął się wątek, nie ma na tym urządzeniu.”. Tytuł panelu to „Wątek”, na dole pasek
   opuszczonego pokoju. W dołączonym pokoju bez zmian („usunięta albo brak dostępu”).

### Próba na żywo ARC-12

`packages/rc_data/test/archive_left_live_test.dart` (zmienna `RC_PREFIX` ustawia przedrostek
pokoju) na serwerze testowym 9.1.2, na jednorazowych kontach `f38a-…` (usunięte po próbie):
po powrocie do pokoju licznik pobranych równy liczbie wiadomości w bazie, wątek opuszczonego
pokoju bez wiadomości początkowej w bazie ma wszystkie cztery odpowiedzi, bez żądań o pokój
i wątek. Przeszło.

Aplikacja Linux (debug, własny Xvfb, osobny katalog domowy, renderowanie bez Impellera) na
tym samym serwerze, konta `f38a-…` i pokój `f38a-watek-…` (usunięte po próbie):

| krok | wynik |
|---|---|
| włączenie zachowywania, grupa z wątkiem | „Pokoje: 1 z 1, pobrane wiadomości: 11”, w bazie 11 |
| wyłączenie jedynego pokoju | „Wszystkie pokoje są wyłączone na liście niżej…” zamiast pustej sekcji |
| wyrzucenie z grupy | „Konto nie ma teraz żadnych pokoi.” na liście „Pokoje”, pokój w „Opuszczone pokoje” |
| wiadomość początkowa usunięta z bazy (jak po czyszczeniu), „Otwórz”, „Odpowiedź w wątku” | panel wątku: opis braku początku i cztery odpowiedzi |
| wiadomość w czasie nieobecności, zaproszenie z powrotem | „pobrane wiadomości: 14”, w bazie 14 (przed ARC-12 licznik zostawał przy stanie sprzed uzgodnienia) |

Kopii plików pokoju szyfrowanego nie próbowałem na żywo (wymaga kluczy E2EE): sprawdzają je
testy bazy i przywracania.

### Testy ARC-12

- `archive_left_test.dart` (rc_data), grupa „ARC-12”: licznik po powrocie i po uzgodnieniu,
  zatrzymanie archiwum w trakcie powrotu, kopie z pokoju szyfrowanego nieznanego tutaj (z listą
  pokoi i przed nią); wątek bez wiadomości początkowej sprawdza też odpowiedzi.
- `archive_transfer_test.dart` i `archive_transfer_ui_test.dart` (aplikacja): pominięcie
  kopii z pokoju, który trafia do opuszczonych, i komunikat z ich liczbą.
- `device_history_page_test.dart`: wszystkie pokoje wyłączone (tekst, czytnik, 320 px przy
  tekście ×2, włączenie pokoju zdejmuje tekst), konto bez pokoi na liście „Pokoje”.
- `left_room_test.dart`: wątek bez początku (odpowiedzi, opis, czytnik, klawiatura, 320 px
  przy ×1,5 i ×2).
- Złote obrazy: `test/room/goldens/watek/opuszczony_*` (5 motywów × desktop/dotyk) i
  `archive_transfer_large_*` z pominiętymi kopiami obu rodzajów.
- Każdy test zmiany zachowania przechodzi tylko ze zmianą (sprawdzone na kodzie sprzed niej).

### Przegląd ARC-12

Niezależny przegląd zmian ARC-12; każdy błąd potwierdzony testem, który bez poprawki nie
przechodzi.

- **Koszt licznika na dużej bazie.** `roomMessageCount` (`rid = ? AND delivery = ?`)
  wybierał indeks `messages_delivery`, więc liczenie jednego pokoju czytało wiersze
  wszystkich wysłanych wiadomości wszystkich pokoi. Na bazie 600 tys. wiadomości (pokój
  300 tys. i sto pokoi po 3 tys.) każde liczenie trwało ok. 140 ms niezależnie od pokoju,
  a od ARC-12 licznik liczy pokój po każdej zmianie jego wiadomości (najwyżej raz na 2 s).
  Teraz liczba to wszystkie wiadomości pokoju z samego indeksu osi (`messages_timeline`,
  bez czytania wierszy) minus nieliczne niewysłane z indeksu stanu wysyłki: 15 ms dla
  pokoju 300 tys., poniżej 1 ms dla pokoju 3 tys. Test planu zapytania w
  `query_plan_test.dart` (rc_data), z poprawnością liczby przy wiadomościach wysyłanych.
- **Kopie bez klucza na koncie bez pokoi.** Znacznik `subscriptions` powstaje dopiero z
  pierwszej subskrypcji, więc na koncie bez żadnego pokoju (np. wyrzuconym ze wszystkich,
  które przywraca historię na nowym urządzeniu) `lockedFileMessages` nigdy nic nie
  blokował i bezużyteczne kopie wracały bez słowa. Teraz liczy się też znacznik
  `roomListSynced`, zapisywany przy każdej liście pokoi (jak w `watchRoomListSynced`).
  Test w grupie „ARC-12” `archive_left_test.dart`.
- **„Konto nie ma teraz żadnych pokoi.” przed listą pokoi.** Lista pokoi nic nie podaje
  przed pierwszą listą z serwera (nowe logowanie, brak sieci), więc lista „Pokoje” mówiła,
  że konto nie ma pokoi, choć ich jeszcze nie znała. Teraz tekst czeka na listę, jak tekst
  sekcji „Pobieranie historii”. Test w `device_history_page_test.dart` (atrapa
  `FakeRoomRepository.listSynced`).

Próba aplikacji Linux po poprawkach (własny Xvfb, osobny katalog domowy, bez Impellera, konta
`f38r-…` i pokój `f38r-arch-…`, usunięte po próbie): po włączeniu zachowywania
„pobrane wiadomości: 13” przy 13 w bazie; wyrzucenie, wiadomość i odpowiedź w wątku w czasie
nieobecności, zaproszenie z powrotem: 17 przy 17 w bazie; po ponownym wyrzuceniu lista
„Pokoje” mówi „Konto nie ma teraz żadnych pokoi.”, a wątek opuszczonego pokoju z wiadomością
początkową usuniętą z bazy pokazuje opis braku początku i cztery odpowiedzi.
`archive_left_live_test.dart` na tych kontach przeszedł.

### Ograniczenia ARC-12

- Wiadomości przychodzące na żywo do nieotwartego pokoju nie trafiają do bazy (dochodzą
  przy uzgodnieniu), więc licznik też je pokazuje dopiero wtedy; zawsze zgadza się z bazą.
- Kopia z pokoju szyfrowanego przywrócona przed pierwszą listą pokoi zostaje, nawet gdy
  pokój okaże się opuszczony (bez klucza się nie otworzy). Usunąć ją można przez „Usuń
  historię” pokoju albo „Usuń kopie plików”.
- Lista pokoi zapamiętana z poprzedniego uruchomienia liczy się jako lista: przywrócenie bez
  sieci, zanim przyjdzie nowa, traktuje pokój dołączony w międzyczasie na innym urządzeniu
  jak opuszczony i pomija jego kopie szyfrowane (z liczbą w komunikacie). Po połączeniu
  pokój wraca jako dołączony; pliki są wtedy na serwerze, chyba że już je usunął.
