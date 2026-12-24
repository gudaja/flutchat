# Raport f39: filmy w pokoju bez rosnącej pamięci i bez awarii

Gałąź `pc2/f39-filmy-pamiec`. Pomiary na wydaniu Linux (`flutter build linux --release`) pod
własnym Xvfb, serwer 3100, własne konta i pokój z 6 filmami (H.264 1280×720, 20 s, ok. 7 MB).

## 1. Rozwiązanie

### 1.1. Podgląd filmu z nieruchomej klatki (p. 1 zlecenia)

- Kafelek filmu pokazuje klatkę (JPEG, najwyżej 640 px szerokości) z długością filmu,
  przyciskiem i tym samym sterowaniem co dotąd. Odtwarzacz z teksturą powstaje dopiero po
  „Odtwórz” (albo przewinięciu paskiem, zmianie prędkości, pełnym ekranie) i jest najwyżej
  jeden naraz: kolejny zwalnia poprzedni, a jego kafelek wraca do klatki.
- Klatki robi jeden wspólny chwytacz (`kit_frame_grabber.dart`): odtwarzacz media_kit z
  `vo=null` (bez wyjścia obrazu i bez tekstury wtyczki), `hwdec=no` (mpv nie ładuje sterownika
  GL, w którym f37 złapał `double free`), bez dźwięku, napisów i bufora, obraz zmniejszany
  filtrem mpv. Klatka przez `screenshot-raw` po pierwszych parametrach obrazu, potem `stop`
  (bez niego kolejny plik dostałby obraz poprzedniego). Na Linuksie w osobnym izolacie (jak
  odtwarzacze), z limitem czasu: izolat, który nie odpowiada, wyłącza klatki (zaślepki), aż
  wróci. Gdzie indziej w izolacie głównym. Izolat kończy się po 30 s bez próśb.
- Kolejka po jednej klatce (`video_frames.dart`), tylko dla kafelków, które stoją na ekranie
  300 ms i nie są przewijane szybko (`recommendDeferredLoadingForContext`); prośba kafelka,
  który zniknął przed swoją kolejką, nie otwiera pliku.
- Klatki zapamiętane: w pamięci konta (8 MB, najdawniej używane wypadają; obiekt żyje tyle,
  co `AccountMedia`) i w pamięci podręcznej konta na dysku (`MediaCache`, limit 200 MB, znika
  przy wylogowaniu jak reszta plików konta). Ponowne wejście do pokoju pokazuje klatkę od
  razu, bez chwytacza. Pliki bez klatki są pamiętane (do 500), bez ponownych prób.
- Bez klatki (brak libmpv, kodek, sieć) kafelek pokazuje zaślepkę jak przed wczytaniem
  (ikona filmu), nie błąd.
- Film szyfrowany end-to-end: jak dotąd bez klatki z sieci (wymagałaby pobrania i odszyfrowania
  całego filmu). Po odtworzeniu klatka powstaje z pliku odszyfrowanego dla odtwarzacza, zanim
  ten plik zostanie usunięty, i jest tylko w pamięci (nie trafia do pamięci podręcznej na dysku).
- Web: bez zmian. Przeglądarka nie ma libmpv ani tekstur wtyczki, więc nie ma tego wzrostu;
  chwytacza nie ma (`playback_factory_stub.dart`), a podglądem zostaje element `<video>`
  zatrzymany na pierwszej klatce. Wydanie web się kompiluje (`flutter build web --release`).
- Wygląd: goldeny pełnego ekranu bez zmian. Goldeny `pliki` zmienione o ok. 0,3% pikseli:
  czas pod podglądem 0:00 zamiast 0:12 (0:12 dawała atrapa odtwarzacza; prawdziwy podgląd
  zawsze stał na początku), suwak na początku i jednopikselowe wygładzenie krawędzi klatki na
  czarnym tle (jak pod żywym obrazem).

### 1.2. Jeden wspólny odtwarzacz wideo (p. 2)

Po p. 1.1 każde uruchomienie filmu tworzyło nowy odtwarzacz z teksturą, a pamięć rosła o ok.
2–4 MB na uruchomienie (tabela, wiersz „tylko klatki”). Dlatego wideo idzie teraz przez jeden
wspólny odtwarzacz (`shared_playback.dart`, poza przeglądarką): kafelek dostaje widok na
niego, kolejny widok odbiera go poprzedniemu, zwolnienie widoku tylko zatrzymuje plik
(`ReusablePlayback.stop`, nowy interfejs obok `MediaPlayback`, którego nie zmieniałem, bo
implementują go też testy spoza zakresu). Odtwarzacz z błędem nie jest używany ponownie; po
minucie bez widoku jest zwalniany. Widok pokazuje obraz dopiero po wczytaniu własnego pliku
(tekstura nie pokazuje ostatniej klatki poprzedniego filmu), a prędkość wraca do 1×. Dźwięk
bez zmian (własny odtwarzacz na plik).

### 1.3. Limit zawieszonych odtwarzaczy (p. 3)

`IsolatedPlayback` liczy razem izolaty, które utknęły, i te, które powstają i jeszcze nie
odpowiedziały; przy 3 nowy odtwarzacz od razu pokazuje błąd, bez izolatu.

### 1.4. Rejestr obecności (p. 4)

Tak, dało się: powiadamiacz zapomniany po `removeListener` (nikt nie słucha, użytkownik nie
śledzony), a potem znowu słuchany przez tego, kto go trzymał, przestawał dostawać zmiany
(rejestr aktualizował tylko powiadamiacz z mapy, a następne `listenable` tworzyło nowy).
Poprawka: przy pierwszym słuchaczu zapomniany powiadamiacz wraca do rejestru albo, gdy jest
już nowszy, słucha nowszego (zmiany dochodzą do obu). Osobny commit, dwa testy.

### 1.5. `linux_memory_probe.py`

- `find_play` szukał środka ciemnego podglądu (tam nie ma przycisku, a nowy podgląd nie jest
  ciemny). Teraz szuka samego przycisku: ciemne kółko ok. 16 px z jasnym otoczeniem przy lewej
  krawędzi osi, najniższe na ekranie. Sprawdzone na zrzutach: trafia (film gra, czas idzie).
- Nowy krok `playexit:N:A:B:S`: N razy pokój A, „Odtwórz” przy najniższym filmie, po S sekundach
  przejście do pokoju B (S = 0,3: wyjście w trakcie otwierania).

## 2. Pomiary

### 2.1. Czy klatka bez tekstury wtyczki zostawia pamięć

Najpierw sam libmpv przez ctypes, jeden uchwyt, `vo=null`, `hwdec=no`, skalowanie do 480 px,
`screenshot-raw` z kolejnych plików: 200 klatek po 20–60 ms, RSS 136 → 156 MB po 20 klatkach,
potem 156–159 MB do 200. Potem w aplikacji (tabela, wiersze „pair”): klatki nie zostawiają
pamięci, więc zostałem przy tym rozwiązaniu.

### 2.2. Tabela (RSS w MB, wydanie Linux)

`pair` = `pair:20:0:2` (20 przełączeń: pokój z filmami ↔ zwykły pokój), `playexit` =
`playexit:20:0:2:S` (20 uruchomień filmu i wyjść z pokoju, S w nawiasie). Serie po kolei
w jednym uruchomieniu aplikacji, wartość po serii.

| Wersja | start | pair 1 | pair 2 | pair 3 | pair 4 | przyrost 2→4 |
|---|---|---|---|---|---|---|
| przed, bez serwera dźwięku | 525 | 1246 | 1626 | 2066 | 2327 | **+701** |
| przed, PipeWire | 455 | 1165 | 1591 | 1880 | 2172 | **+581** |
| tylko klatki (p. 1.1) | 444 | 590 | 591 | 586 | 591 | 0 |
| klatki i wspólny odtwarzacz | 439 | 581 | 585 | 589 | 589 | +4 |
| ostateczne wydanie | 439 | 564 | 572 | 573 | 592 | **+20** |

Odtwarzanie z wyjściem z pokoju (po seriach `pair`, przyrost na serię 20 uruchomień):

| Wersja | kolejne serie |
|---|---|
| przed, PipeWire | 2173 → 1640 (2 s) → 1479 (0,3 s): po wzroście z `pair` RSS spadał, więc nieporównywalne |
| tylko klatki (nowy odtwarzacz na każde uruchomienie) | +83 (2 s), +44 (0,3 s), +42 (2 s), +62 (2 s) |
| klatki i wspólny odtwarzacz | +48 (2 s), +56 (2 s), +50 (2 s), +74 (0,3 s) |
| to samo z `malloc_trim(0)` po zatrzymaniu (próba, usunięta) | +49, +87 (2 s), +38, +22 (0,3 s), +15 (2 s) |
| ostateczne wydanie | +58, +72 (2 s), +14, +8 (0,3 s), −15, +70 (2 s): 592 → 804 MB po 120 uruchomieniach |

Wątki i deskryptory: przed (bez serwera dźwięku) 133 → 168 wątków i 47 → 65 deskryptorów
w czterech seriach `pair`; po 130 wątków i 39 deskryptorów w seriach `pair`, a od pierwszego
odtworzenia stałe 154 wątki i 60 deskryptorów (wspólny odtwarzacz z izolatem żyje dalej).

Awarie: we wszystkich próbach po zmianie (ok. 500 uruchomień filmu, w tym szybkie wyjścia po
0,3 s) bez przerwania aplikacji; w logach brak `double free` i „zakończona sama”. W logu
zostają ostrzeżenia FFmpeg `HTTP error 404` i `partial file` przy szybkich wyjściach: pośrednik
odtwarzacza zwalnia adres, gdy mpv jeszcze czyta (spodziewane). Wersja „przed” bez serwera
dźwięku: trzy rdzenie mpv utknęły („brak odpowiedzi w 10000 ms”), potem limit blokował nowe
odtwarzacze (filmy przestały się odtwarzać).

### 2.3. Wnioski

- Cel zlecenia (po rozgrzaniu przyrost między drugą a czwartą serią `pair` poniżej 50 MB):
  osiągnięty, +20 MB (w trzech przebiegach po zmianie: 0, +4, +20 MB), wcześniej +581/+701 MB.
- Odtwarzanie: celu „bez wzrostu liniowego” nie osiągnąłem w pełni. Po zmianie nadal średnio
  ok. 1,8 MB na uruchomienie filmu (ostateczne wydanie, 120 uruchomień, przyrosty serii od −15
  do +72 MB), choć odtwarzacz już nie
  powstaje od nowa (wątki stałe), a `malloc_trim(0)` nic nie oddaje (więc to nie wolne miejsce
  w arenach glibc, tylko żywe alokacje). Rośnie pamięć anonimowa poza stertą Darta (ta stoi na
  ok. 27 MB). W dłuższym przebiegu przyrosty kolejnych serii malały (49, 87, 38, 22, 15 MB),
  więc może to być rozgrzewanie aren wielu wątków (28 rdzeni, do 224 aren), ale tego nie
  udowodniłem. Przyczyny nie znalazłem: do sprawdzenia stan mpv przy każdym `loadfile`, ścieżka
  S/W tekstury `media_kit_video` przy nowym pliku i bufory we/wy pośrednika (sam pośrednik ma
  jednego klienta HTTP i usuwa wpisy; deskryptory stoją).

## 3. Wyniki testów

| Polecenie | Wynik |
|---|---|
| `flutter test test/room/content/video_frames_test.dart` | OK (20): magazyn klatek, kolejka, plik podręczny, szyfrowane tylko w pamięci, wspólny odtwarzacz, chwytacz w izolacie, limit |
| `flutter test test/room/content/video_frames_e2ee_test.dart` | OK (1): film szyfrowany |
| `flutter test test/room/content/media_player_test.dart` | OK (27, w tym 8 nowych: klatka, jeden odtwarzacz naraz, kafelek znika przed kolejką, zaślepka, ponowne wejście, pełny ekran, przewinięcie i prędkość, dźwięk bez zmian) |
| `flutter test test/room/presence_registry_test.dart` | OK (16); bez poprawki 2 nowe nie przechodzą |
| test limitu (p. 1.3) bez liczenia powstających | nie przechodzi (sprawdzone) |
| `flutter test --tags golden test/room/content/media_golden_test.dart` | OK (20) po aktualizacji 10 goldenów `pliki` |
| `tool/check.sh --golden` | OK, wszystkie kroki (format, analyze, testy 7 pakietów) |
| `flutter build web --release` | OK |

Nowe testy widżetu i magazynu nie przechodzą bez zmiany z definicji (bez trybu klatek kafelek
tworzy odtwarzacz i nie ma obrazu klatki).

## 4. Decyzje

- Klatka JPEG z `screenshot-raw` media_kit (koduje pakietem `image`, który media_kit już ma),
  bez nowych zależności. Szerokość 640 px (ostre na ekranie 2× przy szerokości załącznika).
- Klatki filmów szyfrowanych tylko po odtworzeniu i tylko w pamięci: auto-klatka oznaczałaby
  pobranie i odszyfrowanie całego pliku każdego widocznego filmu.
- Pamięć klatek per konto przez `Expando` na `AccountMedia`, bez zmian w `lib/src/media`
  (dysk czyści `MediaCache.wipe`, pamięć znika z obiektem konta).
- Wspólny odtwarzacz na wszystkich platformach poza przeglądarką, nie tylko na Linuksie:
  kod jest wspólny (`stop` i ponowne `open` media_kit), a jeden odtwarzacz mniej obciąża
  też telefony. Na Androidzie, iOS, macOS i Windows nie sprawdzone na żywo (p. 5).
- Chwytacz na Linuksie w osobnym izolacie, gdzie indziej w głównym (tak jak odtwarzacze).
- Pomiary z własnym PipeWire w sesji (`SOUND_SERVER=pipewire`): bez serwera dźwięku rdzenie mpv
  utykały już w wersji „przed”, co blokowało pomiar odtwarzania. Jeden przebieg „przed” bez
  serwera dźwięku dla porównania z f37.
- `malloc_trim` po zatrzymaniu filmu: zmierzone, nie pomaga, usunięte.

## 5. Czego nie sprawdzono

- Przyczyna pozostałego wzrostu przy odtwarzaniu (p. 2.3) i czy się wypłaszcza przy setkach
  uruchomień.
- Android, iOS, macOS, Windows na żywo (chwytacz w izolacie głównym, wspólny odtwarzacz z
  `VideoController`): tylko testy i analiza.
- Web na żywo w przeglądarce (kod bez zmian zachowania, sprawdzona kompilacja).
- Klatka filmów obróconych (metadane obrotu) i bardzo długich plików przez wolną sieć.
- Konto z 500 pokojami jak w f37 (tu 13 pokoi): pomiar `pair` dotyczy tych samych dwóch
  pokoi, więc liczba pokoi nie powinna mieć znaczenia, ale liczby bezwzględne są inne niż w f37.

## 6. Jak powtórzyć

```
S=<katalog poza repo>/stan.json
python3 test/helpers/rc_fixture.py setup $S http://127.0.0.1:3100=<.env 3100>
python3 test/helpers/rc_fixture.py bulk $S 0 12 5
python3 test/helpers/rc_fixture.py upload $S 0 film-*.mp4     # pokój z filmami na górze listy
SOUND_SERVER=pipewire FLUTCHAT_BUNDLE=build/linux/x64/release/bundle/flutchat \
  test/helpers/linux_live_session.sh 95 <katalog sesji> 1500 &
python3 test/helpers/linux_memory_probe.py --session <katalog sesji> --state $S --index 0 \
  --role app2 --out wyniki.jsonl login rss pair:20:0:2 pair:20:0:2 pair:20:0:2 pair:20:0:2 \
  playexit:20:0:2:2 playexit:20:0:2:2 playexit:20:0:2:0.3
python3 test/helpers/rc_fixture.py cleanup $S
```

## 7. Sprzątanie

- `rc_fixture.py cleanup`: 3 konta i 13 pokoi na serwerze 3100 usunięte; sprawdzone przez REST
  administratora: 0 z 16 zostało.
- Usunięte lokalne pliki ze stanem kont (hasła jednorazowych kont) i katalog sesji Xvfb
  (z pękiem kluczy). Zrzuty, wydania i wyniki pomiarów tylko w `build/` (poza repozytorium).
- Zatrzymane wszystkie moje procesy (sesje Xvfb, aplikacje, PipeWire sesji); ustawień
  globalnych serwera, haseł ani danych seed nie zmieniałem, kontenerów nie ruszałem.
