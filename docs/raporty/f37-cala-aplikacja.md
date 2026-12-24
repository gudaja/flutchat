# Raport f37: próba całej aplikacji (wydanie), pamięć i płynność

Gałąź `pc2/f37-cala-aplikacja`. Próby na wydaniu Linux (`flutter build linux --release`) pod
własnym Xvfb i na wydaniu web (`flutter build web --release`) w Chrome bez okna (Playwright),
dwa okna i dwa konta naraz. Serwer 3000 do scenariuszy, serwer 3100 (E2EE, jednorazowy)
do pomiarów i scenariuszy z szyfrowaniem i dwoma serwerami.

## 1. Co zrobione

- Scenariusze z punktu 1 zlecenia na Linuksie i w przeglądarce (tabela w p. 2).
- Pomiary pamięci i płynności na koncie z ok. 500 pokojami i pokoju z kilkoma tysiącami
  wiadomości ze zdjęciami (p. 3), z narzędziem do powtórzenia:
  `test/helpers/linux_memory_probe.py` i nowe polecenia `history` i `live`
  w `test/helpers/rc_fixture.py`.
- Przegląd logów aplikacji i konsoli przeglądarki pod kątem wyjątków, ostrzeżeń i wycieków
  danych (p. 4).
- Poprawki (każda z testem, który bez niej nie przechodzi, osobny commit):
  1. `PresenceRegistry` trzymał powiadamiacz każdego użytkownika, którego kiedykolwiek
     pokazano, do końca działania aplikacji, a po zamknięciu konta dalej słuchał zdarzeń.
     Teraz zapomina powiadamiacz, gdy nikt go nie słucha i użytkownik nie jest obserwowany,
     a `Account.close()` woła `PresenceRegistry.dispose()` (commit `e8821c21`, testy
     `test/room/presence_registry_test.dart`).
  2. Po wylogowaniu drugiego konta pierwsze traciło wybrany motyw i rozmiar czcionki,
     także na serwerze (p. 5.1; commit `9148a761`, test w
     `test/preferences/appearance_sync_test.dart`). Sprawdzone też w przebudowanym
     wydaniu: wysoki kontrast zostaje na ekranie i na serwerze.
- Sesja Xvfb (`test/helpers/linux_live_session.sh`) zapisuje w logu aplikacji kod wyjścia,
  gdy aplikacja skończy się sama (tak złapane przerwania `double free`, p. 6.1).

## 2. Scenariusze

L = wydanie Linux, W = wydanie web w Chrome. Konto 1 w aplikacji Linux, konto 2 w przeglądarce.

| Scenariusz | Gdzie | Wynik |
|---|---|---|
| Pierwsze uruchomienie, logowanie (adres, login, hasło) | L, W | OK; ostrzeżenie o http |
| Rozmowa w obie strony, obecność na żywo | L+W | OK |
| Wątek: odpowiedź, panel wątku | L+W | OK; fokus w panelu na przycisku wstecz, nie na polu pisania (drobne) |
| Reakcje | L+W | OK; szybka reakcja serca w web czarna, na Linuksie czerwona (drobne) |
| Edycja (strzałka w górę), usuwanie z potwierdzeniem | L+W | OK, zmiany dochodzą do drugiego okna |
| Cytat, przekazanie do rozmowy bezpośredniej | L+W | OK; przekazanie 4–7 s |
| Wklejenie obrazu ze schowka, wysyłka pliku z opisem | L | OK; pole „Opis” idzie do `image_alt` jak w oryginale 9.1 |
| Wiadomość głosowa | L | Nie sprawdzone: brak mikrofonu pod Xvfb |
| Wideo w pokoju (podgląd, odtwarzanie) | L | Działa, ale każda wizyta w pokoju z filmami zostawia pamięć natywną (p. 6.1) |
| Szukanie pokoi: lokalne (Ctrl+K) i katalog serwera | L | OK; tekst szukania zostaje po otwarciu pokoju Enterem (drobne) |
| Tworzenie kanału, zespołu, dyskusji (tylko klawiatura) | L | OK; w kolejności Tab dyskusji jest przycisk czyszczenia pokoju nadrzędnego |
| Członkowie: lista, nadanie moderatora | L | OK, wiadomość systemowa |
| Pokój szyfrowany (3100): hasło szyfrowania, kanał E2E, wiadomość | L | OK; serwer ma wiadomość `t: e2e` bez jawnego tekstu |
| Dwa serwery naraz (3000 i 3100), pasek serwerów | L | OK |
| Brak sieci 1 min z wysyłką w trakcie | W | OK: „Czeka na sieć”, po powrocie każda wiadomość dokładnie raz |
| Brak sieci 10 min z wysyłką w trakcie | W | OK: 10 min 34 s, obie wiadomości po powrocie dokładnie raz (p. 7) |
| Ponowne uruchomienie w czasie wysyłki (bez sieci) | L | OK: wiadomość czeka po restarcie, po powrocie sieci dokładnie raz |
| Historia na tym urządzeniu: włączenie, pobieranie | L | OK; 42 wiadomości w ok. 30 s (wolno, p. 6.4) |
| Pokój opuszczony: historia zostaje, „Otwórz” | L | OK; film w kopii nie gra bez kopii plików (oczekiwane) |
| Wyjście z pokoju jako ostatni właściciel | L | Serwer odmawia, czytelny komunikat |
| Blokada PIN: ustawienie, start z blokadą, zły i dobry kod, „Zablokuj teraz” | L | OK |
| Wylogowanie jednego z dwóch kont | L | Błąd motywu po wylogowaniu, poprawiony (p. 5.1) |
| Szerokość 320 px | W | OK: lista w szufladzie, pasek narzędzi zwinięty |
| Szerokość 320 px | L | Okno ma najmniejszą szerokość 400 px (celowo) |
| Szerokość 800 i 1600 px | L | OK; przy 800 panel członków zasłania część rozmowy (jak w oryginale) |
| Motyw jasny, ciemny, wysoki kontrast | L | OK |
| Tekst ×1,5 | L | OK, skaluje cały interfejs |
| Tylko klawiatura | L | OK dla szukania, tworzenia, wysyłki; fokus widoczny |

## 3. Pomiary (wydanie Linux, serwer 3100)

Konto z ok. 500 pokojami, pokój `f37-dlugi-*` z kilkoma tysiącami wiadomości (co któraś ze
zdjęciem 640×400). Xvfb 1600×1000, okno 1280×800. Pod Xvfb nie ma akceleracji: Impeller liczy
na llvmpipe (w wydaniu Linux zmienne `FLUTTER_ENGINE_SWITCHES` są pomijane), więc czasy
rastra są czasami renderowania programowego.

| Pomiar | Wynik |
|---|---|
| Pierwsze logowanie i synchronizacja 500 pokoi | ponad 10 s (lista po 10 s jeszcze się ładowała; dokładnie nie zmierzone) |
| Zimny start do listy pokoi (kolejne starty) | 0,74–1,44 s; pierwszy start po starcie sesji 10,0 s |
| RSS po starcie (10 s spokoju) | 457–471 MB (RssAnon ok. 240 MB), ok. 131–134 wątki, 41 deskryptorów |
| Otwarcie długiego pokoju | pierwsza zmiana obrazu 0,18–0,29 s, spokój po 0,25–0,9 s |
| Szybkie przewijanie (profile, 20×10 ząbków kółka), wątek UI | p50 3,7 ms, p90 ok. 6 ms, p99 10–15 ms, max 12–22 ms |
| To samo, raster (llvmpipe) | p50 ok. 20 ms, p90 25–28 ms, p99 35–40 ms, max 52–112 ms |
| 30 przełączeń między zwykłymi pokojami | bez wzrostu (884 → 872 MB po wcześniejszych krokach); sterta Darta stała, 38–43 MB |
| 40 wizyt w pokoju z filmami (4×20) | 459 → 1052 → 1421 → 1705 → 1867 MB (p. 6.1) |
| 10 filmów | nie zmierzone automatycznie (p. 8) |
| Sesja na żywo z ruchem (wiadomość co 3 s) | 34 min zamiast godziny (p. 8): 471 MB na starcie, 600 MB po 6 min, potem 588–615 MB przez 28 min, 151 wątków, 74 deskryptory |

Wnioski: lista pokoi, przełączanie zwykłych pokoi i ruch na żywo nie rosną liniowo
(po zapełnieniu pamięci podręcznych płasko). Rośnie tylko pamięć po pokojach z filmami.
Wątek UI mieści się w klatce 16 ms do p99; raster pod Xvfb nie, ale to renderowanie programowe.

### Jak powtórzyć

```
# stan poza katalogiem sesji
S=<katalog poza repo>/stan.json
python3 test/helpers/rc_fixture.py setup $S http://127.0.0.1:3000=<.env 3000> \
  http://127.0.0.1:3100=<.env 3100>                       # konta app1, app2, nadawca, pokój
python3 test/helpers/rc_fixture.py bulk $S 1 500          # 500 pokoi dla app2 na serwerze 3100
python3 test/helpers/rc_fixture.py history $S 1 4000 25   # długi pokój, co 25. zdjęcie
python3 test/helpers/rc_fixture.py upload $S 1 film-*.mp4 # pokój z filmami
FLUTCHAT_BUNDLE=build/linux/x64/release/bundle/flutchat \
  test/helpers/linux_live_session.sh 93 <katalog sesji> 3000 &
python3 test/helpers/linux_memory_probe.py --session <katalog sesji> --state $S --index 1 \
  --role app2 --out wyniki.jsonl login cold:3 rss open:0 scroll:20 switch:30 pair:20:0:2 \
  pair:20:0:2 pair:20:0:2 pair:20:0:2
# godzina z ruchem: w drugim terminalu
python3 test/helpers/rc_fixture.py live $S 1 3600 3
python3 test/helpers/linux_memory_probe.py ... sample:3660:60
python3 test/helpers/rc_fixture.py cleanup $S
```

Krok `scroll` liczy czasy klatek z osi czasu VM, więc wymaga wydania `--profile`; kroki RSS
działają na każdym wydaniu. Hasła idą z `rc_fixture.py creds` potokiem do `xdotool`, nie
trafiają do argumentów ani logów.

## 4. Logi

Zebrane: wyjście aplikacji Linux ze wszystkich sesji, konsola przeglądarki (Playwright).
Sprawdzone skryptem (porównanie z hasłami i tokenami z plików `.env` i stanu, wzorce
`X-Auth-Token`, `authToken`, `resume`, `Bearer`, adresy z danymi logowania, ciągi tokenów,
teksty wysłanych wiadomości): **brak tokenów, haseł, treści wiadomości i adresów
z danymi logowania**. Jedyne trafienie „password” to komunikat Chrome o formularzu.

Wpisy i ich wyjaśnienie:

| Wpis | Skąd | Ocena |
|---|---|---|
| `double free or corruption (out)`, kod 134 | wątek `core` mpv → sterownik GL NVIDIA ładowany przy próbie hwdec pod Xvfb | usterka zewnętrzna, p. 6.1 |
| `Odtwarzacz: brak odpowiedzi w 10000 ms` | rdzeń mpv utknął (profile bez serwera dźwięku) | p. 6.2 |
| `media_kit: VideoOutput: EGL display or context is invalid`, `S/W rendering` | Xvfb bez EGL, wtyczka przechodzi na renderowanie programowe | środowisko, nie usterka |
| `Atk-CRITICAL atk_socket_embed: assertion 'plug_id != NULL'` | GTK z `NO_AT_BRIDGE` | środowisko |
| `Timed out waiting for OpenGL frame of size 1280x800 (have 1280x720)` | zmiana rozmiaru okna przez `xdotool` | środowisko |
| `CRITICAL update_pressing_state ... FlKeyEmbedderResponder` | przemapowanie klawiszy przez `xdotool` przy polskich znakach | narzędzie, nie usterka |
| drift: `RcDatabase` otwarta kilka razy | tylko w trybie debug (assert); `SyncedAccount` tworzy jedną bazę na konto, więc przy kilku kontach ostrzeżenie jest spodziewane | w wydaniu nie występuje; dla jednego konta nie sprawdzone |
| web: 400 na `/api/v1/video-conference.capabilities` | serwer bez dostawcy wideokonferencji | p. 6.5 |
| web: CORS na `/api/apps/languages` i `/api/apps/actionButtons` | build web z innego źródła niż serwer, serwer nie wysyła nagłówka CORS dla `/api/apps` | p. 6.5 |
| web: `ERR_INTERNET_DISCONNECTED` (WebSocket, `chat.sendMessage`) | próby bez sieci | spodziewane |
| web: „Baza w przeglądarce: sharedIndexedDb…” | informacja drift o wybranym magazynie | informacja |

## 5. Usterki poprawione

### 5.1. Wylogowanie drugiego konta kasuje motyw pierwszego (średnia)

Przy kilku kontach urządzenie idzie za serwerem aktywnego konta (KS-06). Konto 3100 nie
miało zapisanego wyglądu, więc po zalogowaniu urządzenie wróciło do motywu systemowego
i 100%. Po wylogowaniu konta 3100 zostało jedno konto, a `AppearanceSync` uznał różnicę
urządzenie–serwer przy serwerze bez zmian za zmianę z urządzenia i zapisał „auto” i „100%”
na serwerze konta 3000. Wybór użytkownika (wysoki kontrast, 150%) przepadał wszędzie.
Poprawka: wybór użytkownika zawsze ma zmianę w toku, więc przy serwerze bez zmian od
ostatniego uzgodnienia wygrywa teraz serwer; wartość z urządzenia trafia tylko na konto,
które jej nigdy nie ustawiło.

### 5.2. `PresenceRegistry` bez zwalniania (średnia, przy dużym koncie)

Opis w p. 1. Wzrost był mały w porównaniu z filmami (p. 6.1), ale liniowy z liczbą
pokazanych użytkowników, a zamknięte konto dalej trzymało subskrypcje.

## 6. Usterki otwarte

### 6.1. Pamięć natywna rośnie z każdą wizytą w pokoju z filmami (wysoka, Linux)

Powtórzenie: pokój z kilkoma filmami (`rc_fixture.py upload`), potem
`linux_memory_probe.py ... pair:20:0:2` cztery razy (20 razy na zmianę pokój z filmami
i zwykły). RSS: 459 → 1052 → 1421 → 1705 → 1867 MB. Sterta Darta stała.

Co wykluczone:
- bez tekstur obrazu (build próbny): 459 → 660 → 774 → 818 → 853 MB, więc większość
  wzrostu jest przy teksturach wtyczki `media_kit_video`;
- `hwdec=no`, `enableHardwareAcceleration: false` i oba naraz: wzrost podobny
  (np. 456 → 1041 → 1295 → 1440 → 1563 MB);
- opóźnienie zwolnienia tekstury o 300 ms: bez zmian;
- liczniki wywołań: tworzenie i zwalnianie wyjść obrazu wtyczki równe (6/6/6/6),
  `glGenTextures` = `glDeleteTextures` (339);
- sam libmpv przez ctypes (render programowy, ten sam ekran, HTTP z nagłówkami): płasko
  na 200–370 MB;
- `malloc_trim(0)` oddaje tylko ok. 350 z ok. 2050 MB; ok. 210 aren glibc trzyma 1,77 GB.

Z `libc_malloc_debug` (`glibc.malloc.check=3`) aplikacja przerywa się na
`double free or corruption (out)` w wątku `core` mpv, w kodzie sterownika GL NVIDIA,
który mpv ładuje przy próbie dekodowania sprzętowego pod Xvfb. Cicha awaria aplikacji
w jednej z prób miała ten sam ślad. W `media_kit_video` (gałąź S/W) callback
`gdk_threads_add_idle` dostaje surowy wskaźnik obiektu i sprawdza `destroyed` po tym,
jak obiekt mógł już zostać zwolniony. Nie udowodniłem, że to przyczyna wzrostu.

Wniosek: wzrost wymaga razem odtwarzacza media_kit w izolacie i tekstury wtyczki, nie
występuje w samym libmpv i nie jest w naszym kodzie Darta. Możliwe drogi: podgląd filmu
jako klatka (zrzut) zamiast żywej tekstury, pula odtwarzaczy zamiast nowego na każdą
wizytę, albo poprawka we wtyczce. Kod odtwarzacza (`lib/src/room/content`) jest w zakresie
zlecenia, ale to przebudowa, a nie poprawka; zostawiam do decyzji.
Pod Xvfb każdy podgląd otwiera też deskryptory `/dev/nvidia*` (do 160 przy widocznych
podglądach), bo mpv próbuje NVDEC na każdym kafelku.

### 6.2. Limit zawieszonych odtwarzaczy przekraczany przy równoczesnym tworzeniu (niska)

`IsolatedPlayback.maxStuckWorkers = 3` liczy tylko izolaty, którym minął już
`readyTimeout`. Kilka kafelków tworzonych naraz zaczyna, zanim któryś przekroczy czas,
więc utknąć może więcej (zaobserwowane 4, każdy ok. 55 MB i kilka wątków). Powtórzenie:
wydanie `--profile` bez serwera dźwięku, pokój z 4+ filmami; w logu cztery razy
„Odtwarzacz: brak odpowiedzi w 10000 ms”.

### 6.3. Drobne różnice i usterki interfejsu (niskie)

- Panel wątku: fokus na przycisku wstecz zamiast na polu pisania.
- Szybka reakcja serca w web rysuje się na czarno (Linux: czerwone).
- Okno usuwania: domyślny fokus na „Usuń” (niszczące).
- Ctrl+K: tekst szukania zostaje po otwarciu pokoju Enterem.
- Web: separator „Nieprzeczytane wiadomości” zostaje po własnej wiadomości.
- Formularz dyskusji: przycisk czyszczenia pokoju nadrzędnego w kolejności Tab.
- „Dodaj konto”: pole adresu wypełnione adresem poprzedniego serwera; dopisanie tekstu
  daje zły adres (oryginał zaczyna od pustego pola).
- Okno wyjścia z kanału prywatnego mówi „opuścić grupę”.
- Okno wylogowania nie wspomina, że kopia historii na urządzeniu też zniknie (mówi to
  dopiero strona „Historia na tym urządzeniu”).
- Strona historii: po wyjściu z pokoju licznik „pobrane wiadomości” spada (41 → 2), choć
  kopia opuszczonego pokoju zostaje.

### 6.4. Poza zakresem plików (opisane, nie poprawiane)

- `packages/rc_data/lib/src/archive*.dart`: pobieranie historii 42 wiadomości w ok. 30 s
  (2 pokoje). Wygląda na celowe spowolnienie („powoli”), ale przy dużym koncie będzie
  bardzo długie. Do sprawdzenia tempo i czy da się je zwiększyć przy małych pokojach.
- `lib/src/media` (wysyłka): bez usterek w próbach.
- `lib/src/app_lock`: ekran blokady zawsze w jasnym motywie, niezależnie od motywu konta
  (drobne, może celowe: przed odblokowaniem nie ma konta).

### 6.5. Web (niskie)

- 400 na `video-conference.capabilities` przy serwerze bez dostawcy: zapytanie można
  pominąć, gdy ustawienia serwera nie mają dostawcy.
- CORS na `/api/apps/languages` i `/api/apps/actionButtons`: przy buildzie web z innego źródła niż serwer zapytanie
  zawsze zawodzi; do pominięcia w web albo do opisu w dokumentacji wdrożenia.

## 7. Brak sieci 10 minut (web)

Dwie pierwsze próby przerwało zatrzymanie przeglądarki przez środowisko (nie aplikację):
- pierwsza: kolejka dwóch wiadomości przepadła razem z kontekstem przeglądarki
  (kontekst Playwright bez trwałego profilu, więc IndexedDB znika z nim);
- druga: po ok. 8 min bez sieci emulacja braku sieci zniknęła przy zrywaniu połączenia ze
  sterownikiem i aplikacja wysłała kolejkę: obie wiadomości na serwerze dokładnie raz.

Trzecia próba do końca: brak sieci 10 min 34 s, w tym czasie dwie wiadomości („Czeka na
sieć”, pasek „Brak połączenia. Wiadomości wyślemy, gdy wróci.”). Po powrocie sieci obie
w kilka sekund na serwerze i w oknie Linux, każda dokładnie raz (sprawdzone przez REST).
Wszystkie wiadomości z prób bez sieci (1 min, 10 min, restart) są na serwerze po jednym
razie. Po długim braku sieci własny status wraca jako „Zaraz wracam” (automatyczny status
serwera, nie usterka).

## 8. Czego nie sprawdzono

- Wiadomość głosowa (brak mikrofonu pod Xvfb).
- Pomiar RSS „po 10 filmach”: szukanie przycisku odtwarzania w `linux_memory_probe.py`
  (krok `videos`) nie trafia w przycisk; ręcznie odtwarzanie działa. Wzrost pamięci przy
  filmach opisany w p. 6.1 na podstawie wizyt w pokoju.
- Pełna godzina z ruchem: środowisko zatrzymało wszystkie procesy w tle po 34 minutach.
  Do tej chwili przebieg był płaski (p. 3).
- Scenariusze na web z motywami, tekstem ×1,5 i samą klawiaturą (sprawdzone na Linuksie;
  web dzieli ten sam kod interfejsu).
- Ponowne uruchomienie w czasie wysyłki w przeglądarce (przeładowanie bez sieci nie wczyta
  aplikacji; sprawdzone na Linuksie przez pośrednika TCP).
- Ostrzeżenie drift o wielu `RcDatabase` przy jednym koncie (tylko debug).
- Pierwsza synchronizacja 500 pokoi zmierzona tylko z dołu (ponad 10 s).

## 9. Wyniki testów

| Polecenie | Wynik |
|---|---|
| `flutter test test/room/presence_registry_test.dart test/rooms/room_list_peers_test.dart` | OK (14); bez poprawki 3 z 4 nowych nie przechodzą |
| `flutter test test/preferences/` | OK (79); nowy test bez poprawki nie przechodzi |
| `flutter test test/app/app_test.dart` | OK (57) |
| `tool/check.sh --golden` | OK, wszystkie kroki (format, analyze, testy 7 pakietów) |
| `tool/check.sh --live` (`RC_URL`, `RC_TEST_PASSWORD`, `RC_E2E_*`, `RC_E2E_NODE` na Node 24) | OK, wszystkie kroki |

## 10. Decyzje

- Wyciek przy filmach (p. 6.1) tylko opisany: przyczyna jest we wtyczce lub sterowniku,
  a obejście to przebudowa podglądu filmów, nie poprawka.
- Brak sieci na Linuksie bez `sudo`: konto dodane przez pośrednika TCP na porcie 3300,
  zatrzymanie pośrednika to brak sieci.
- Ustawienia z przeglądarki i Linuksa na tych samych kontach testowych 3000; po próbach
  konta i pokoje usunięte (p. 11).
- Polskie znaki wpisywane przez `xdotool` czasem gubią litery (np. `f37-szyf` zamiast
  `f37-szyfr`): to wyścig przemapowania klawiszy w narzędziu, nie usterka aplikacji.

## 11. Sprzątanie

- `rc_fixture.py cleanup`: konta i pokoje ze stanu na obu serwerach (w tym 500 pokoi
  i długi pokój); sprawdzone przez REST: 0 kont i 0 pokoi ze stanu.
- Pokoje utworzone w aplikacji (poza stanem): zespół i dyskusja na 3000, kanał szyfrowany
  i kanał do próby wyjścia na 3100, usunięte przez REST administratora; 0 pokoi `f37`.
- Rozmowy bezpośrednie znikają z kontami.
- Usunięte pliki tymczasowe z danymi logowania i katalogi sesji Xvfb (z magazynem kluczy).
- Zatrzymane wszystkie moje procesy (sesje Xvfb, aplikacje, serwer HTTP, sterownik
  przeglądarki, pośrednik TCP).
- Ustawień globalnych serwerów, haseł i danych seed nie zmieniałem.
