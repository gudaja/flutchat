# f26-automat-historii: historia zbiera się sama we wszystkich pokojach (ARC-07)

Stan: gotowe; `tool/check.sh --live --golden` przechodzi,
próba na żywo warstwy danych i aplikacji Linux na jednorazowym serwerze przeszła.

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
- **Pokój opuszczony** (po uzgodnieniu listy pokoi z serwerem) i zaproszenie tracą zlecenie od
  razu. Jego historię usuwa z urządzenia już istniejący kod: `LocalStore._deleteRoomData`
  usuwa przy zniknięciu subskrypcji pokój, wszystkie jego wiadomości, także te zachowane po
  terminie, kosz, stan synchronizacji i znaczniki. Tego nie zmieniałem. Wybór „wyłączony” dla
  tego pokoju zostaje.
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
   po godzinach. Wiadomość wysłana tuż przed upływem terminu (np. 3 miesiące minus kilka
   godzin) w pokoju z końca kolejki może zostać usunięta wcześniej. Runda nie ma kolejności
   według terminu, ma ją tylko pierwsze pobranie.
3. Pierwsze pobranie dużego konta trwa godziny (patrz pomiary). Z ruchliwych pokoi czekających
   w kolejce serwer w tym czasie dalej usuwa najstarsze wiadomości. Kolejność to ogranicza,
   ale tempo zostaje.
4. Pokój wyłączony: nowych wiadomości się nie zbiera (zgodnie z wyborem).
5. Pokój opuszczony: jego historia znika z urządzenia razem z pokojem (zachowanie sprzed zmiany).
6. Edycja albo reakcja starszej wiadomości w pokoju bez innych zmian dochodzi najpóźniej po
   dobie. Jeśli serwer usunie wiadomość wcześniej, zostaje jej poprzednia wersja.
7. W przeglądarce: włączenie w innej karcie ta karta zobaczy przy najbliższej zmianie
   subskrypcji albo po przeładowaniu. Przeglądarka może sama usunąć dane (ostrzeżenie na
   ekranie było już wcześniej).
8. Dobowe sprawdzenie wszystkich pokoi skupia się w jednej rundzie, bo pokoje pobrane jednego
   dnia razem przekraczają dobę. Przy 500 pokojach to kilka godzin pracy w tle raz na dobę.

## Czego nie zrobiłem

- Strona szukania (`local_search_page.dart`, poza zakresem plików) ma nadal przycisk „Pobierz
  całą historię”, który prowadzi do ekranu historii. Przy działającym automacie warto go ukryć
  albo zmienić na „Historia na tym urządzeniu”.
- Licznik „pobrane wiadomości” liczy tylko strony pobrane przez archiwum, bez pierwszej
  strony pokoju z `ensureRoomState`. Małe pokoje pokazują więc 0 pobranych (tak było i przed
  zmianą).
- Runda uzgadniania nie układa pokoi według terminu (punkt 2 ograniczeń).
- Pokoje szyfrowane sprawdziłem testami na atrapie, nie na żywo (próba wymagałaby kluczy E2EE).
- Nie zmieniałem `docs/BACKLOG.md` (poza zakresem plików).

## Co można odhaczyć

- **ARC-07** Pełny automat: włączenie zachowywania historii samo pobiera wszystkie pokoje i
  obejmuje nowe, z możliwością wyłączenia pojedynczego pokoju.
