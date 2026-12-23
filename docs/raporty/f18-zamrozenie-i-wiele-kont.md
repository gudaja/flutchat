# f18: zamrożenie na Linuksie i próby wielu kont

Gałąź `pc2/f18-zamrozenie-i-wiele-kont`, od `8421c27`.

## 1. Zamrożenie na Linuksie: przyczyna

**Przyczyna: synchroniczne wywołania libmpv na wątku interfejsu, gdy rdzeń mpv utknie w
libpipewire.** Na Linuksie Flutter 3.50 łączy wątek platformy i wątek UI, więc izolat główny
Darta działa na głównym wątku GTK. media_kit wywołuje część funkcji libmpv synchronicznie
(`mpv_set_property_string` z `configurePlayer`/`setVolume`, `mpv_hook_add` i
`mpv_observe_property` przy tworzeniu `Player`). Takie wywołanie czeka na rdzeń mpv. Rdzeń mpv
przy każdym `open()` zamyka i otwiera wyjście dźwięku, a obserwacja `audio-device-list` uruchamia
sondowanie urządzeń PipeWire. Gdy to utknie, czeka cały interfejs.

Stosy zebrane przez strażnika (gdb dopiero po 10 s ciszy i 30 s czekania):

- **Brak serwera PipeWire** (typowy Xvfb, sesja bez dźwięku). Wątek `core` mpv stoi w
  `pw_thread_loop_stop`, czyli w `join` wątku `mpv/ao/pipewire`, który wisi w `epoll_wait`
  (zgubione wybudzenie). Wątek główny jest na futeksie w `mpv_set_property_string` albo
  `mpv_hook_add`. Wszystkie wątki mają 0% CPU, tak jak opisał f15. **Podłączenie gdb przerywa
  `epoll_wait` i aplikacja wraca do życia**, dlatego f15 nie odtworzył zamrożenia pod gdb.
- **PipeWire zatrzymany** (SIGSTOP). `core` czeka w libspa na odpowiedź serwera, wątek główny jest w
  `mpv_hook_add`. gdb tu nie pomaga.

Wykluczone na podstawie stosów i wariantu B: libsecret, zasobnik, powiadomienia D-Bus, okno.
W każdym zamrożeniu wątek główny był w libmpv. Bez dźwięku zamrożeń nie było.

Wiele kont nie jest przyczyną, ale zwiększa ryzyko: wzmianka do dwóch kont daje dwa niemal
równoczesne dźwięki. **Przeplot był prawdziwym błędem.** Dwa konta wołały `configurePlayer`,
`setVolume` i `open` na wspólnym odtwarzaczu bez kolejki, więc dźwięk mógł zagrać z głośnością
drugiego konta.

### Poprawka (`a4f91fd`)

- `lib/src/notifications/sound_worker.dart`:
  - `SerialSoundQueue` gra jeden dźwięk naraz; z czekających zostaje tylko najnowszy;
  - `SoundWorker` na Linuksie uruchamia kolejkę z odtwarzaczem media_kit w osobnym izolacie
    (`dźwięki powiadomień`). Wywołanie natywne, które utknie, blokuje tylko ten izolat;
  - jeśli izolat nie odpowie w ciągu 10 s, worker przechodzi na dźwięk systemu
    (`SystemAlertSound`) do końca działania aplikacji i zapisuje to w logu.
- `sound_player_stub.dart`: `KitSoundPlayer` korzysta z workera, a odtwarzacz tworzy przy pierwszym dźwięku.
- Testy (`test/notifications/sound_worker_test.dart`, 4):
  - silnik zablokowany przez `sleep` nie zatrzymuje zegara izolatu głównego;
  - kolejka nie przeplata dźwięków;
  - zablokowany silnik przechodzi na fallback;
  - działający silnik nie przechodzi.
  
  Bez poprawki (tryb inline albo bez kolejki) trzy pierwsze testy nie przechodzą.

### Przebiegi automatyczne

Narzędzia są w repo:

| Narzędzie | Co robi |
|---|---|
| `test/helpers/linux_live_session.sh` | Xvfb, szyna z `linux_session_bus.conf`, własne `XDG_RUNTIME_DIR`, gnome-keyring, opcjonalny PipeWire z pustym ujściem |
| `test/helpers/linux_freeze_watch.py` | strażnik: serie wzmianek, sprawdzanie izolatu przez VM service co 1 s, po 10 s ciszy stan z /proc, `ss` i zrzut, po kolejnych 30 s `gdb thread apply all bt` |
| `test/helpers/rc_fixture.py` | jednorazowe konta i pokój, serie wzmianek, unieważnianie tokenów, sprzątanie |
| `test/helpers/flaky_proxy.py` | pośrednik, który na życzenie zrywa połączenia |

Jeden przebieg to 6 serii po 10 wzmianek przez REST do obu kont naraz (odstęp 0,2 s, przerwa 8 s).
Build debug, Skia (`enable-impeller=false`: na llvmpipe Impeller opóźnia klatki).

| Wariant | Przed poprawką | Po poprawce |
|---|---|---|
| A: dźwięk, bez serwera dźwięku, 2 konta | **5/5 zamrożeń** (każde ≥ 40 s, każde odmrożone przez gdb); dodatkowo 0/3 z `PIPEWIRE_DEBUG` (logowanie zmienia czasy) | **0/8**; 4 razy w logu „odtwarzacz nie odpowiada, dźwięk systemu” |
| B: dźwięk wyłączony | 0/4 | 0/4 |
| C: działający PipeWire (własny, puste ujście) | 0/4 | 0/4; węzeł `mpv` widoczny w PipeWire, czyli dźwięk gra z izolatu |
| D: PipeWire zatrzymany | **4/4 zamrożeń** (gdb nie pomaga) | **0/4**; 4 razy przejście na dźwięk systemu |
| E: jedno konto, dźwięk, bez serwera | **4/4 zamrożeń** | 0/4 |

Łącznie przed poprawką: 20 przebiegów z serią i 13 zamrożeń. Po poprawce 24 przebiegi i 0 zamrożeń.

## 2. Próby na żywo

Linux: własny Xvfb (ekrany :187–:191), szyna z naszej konfiguracji, serwery 3000 i 3100, konta
`f18app1…`, `f18app2…`, `f18nad…` i prywatny pokój `f18-…` utworzone przez `rc_fixture.py`.
Web: `flutter build web --release`, systemowy Chrome headless przez playwright-core.

| Próba | Wynik |
|---|---|
| Web: dwa konta (3000 i 3100), adresy `?konto=` | OK: adres zawiera konto, kafel zmienia `?konto=` |
| Web: wstecz i dalej | OK: wraca pokój konta 3100 z `?konto=…3100`, dalej wraca lista 3000 |
| Web: odświeżenie w pokoju drugiego konta | OK: ten sam pokój i konto (serwer statyczny musi kierować nieznane ścieżki na `index.html`; `serve.py` ze skilla tego nie robi i dawał 404) |
| Web: link do pokoju drugiego konta, otwarty z pierwszego | OK: przełącza konto i otwiera pokój |
| Web: link z nieznanym kontem | ostatni adres aktywnego konta (tak opisuje `accountRoute`) |
| Web: motyw serwera 3100 „Ciemny” | OK: przełączanie kafli zmienia motyw, po odświeżeniu zostaje |
| Web: wylogowanie jednego konta z menu kafla | OK: potwierdzenie z nazwą konta, zostaje drugie konto bez paska, adres bez `?konto=`; wstecz i stary link do wylogowanego konta prowadzą do `/pokoje` |
| Linux: utrata sieci jednego serwera (pośrednik 3187→3100) | OK: znak „signal” na kaflu, drugie konto działa (baner, licznik), po przywróceniu znak znika i wiadomości dochodzą |
| Linux: dwa konta jednego serwera w jednym pokoju | OK: wiadomość widoczna, baner u drugiego. Błąd: identyczne kafle „F” → `4cf052b`, na żywo potwierdzone („1” i „2”) |
| Linux: odrzucony token konta w tle | OK: „!” na kaflu, pasek o wygaśnięciu, dymek. Błąd: kafel dostawał sam host i ten sam znak „1” co kafel 3100 → `025a265`, na żywo potwierdzone |
| Linux: odrzucony token konta aktywnego | logowanie z „Sesja wygasła”. Błąd: „Wróć do kont” leżał na ikonie komunikatu → `2c650e3`, potwierdzone na żywo |
| Linux: ponowne logowanie z kafla wygasłego konta | Błąd: po zalogowaniu aktywne było inne konto → `550b609`, potwierdzone na żywo po przebudowie (aktywne `F18 app1`) |
| Linux: reset kluczy E2EE na 3100 | OK: „Klucze szyfrowania zostały zresetowane…” zamiast „wygasła” |
| Linux: motyw serwera | OK: 3100 ciemny, 3000 „Jak globalnie”, po restarcie zostaje |
| Linux: klawiatura | Ctrl+1/2/3 przełącza, Ctrl+K i Enter otwiera pokój, Tab dochodzi do kafli, Enter przełącza, klawisz Menu otwiera menu kafla z fokusem na pierwszej pozycji. **Shift+F10 na Xvfb nie otwiera menu** (skrót jest w kodzie; nie ustaliłem, czy klawisz zjada GTK, czy xdotool) |
| Linux: dymek kafla przy dwóch serwerach na 127.0.0.1 | Błąd: „użytkownik · 127.0.0.1” dla obu → `67bfbf6` (port w dymku i w „Sesja na … wygasła”), test bez poprawki nie przechodzi; na żywo nie sprawdzone po poprawce |

## 3. Commity

| Commit | Co |
|---|---|
| `48e6c92` | narzędzia: sesja Xvfb, strażnik zamrożenia, jednorazowe konta |
| `a4f91fd` | dźwięk powiadomień w osobnym izolacie, kolejka bez przeplotu, przejście na dźwięk systemu |
| `4cf052b` | pasek: różne kafle dla nazw o wspólnym początku (nie tylko porty) |
| `2c650e3` | „Wróć do kont” w osobnym pasku nad ekranem logowania, nie na komunikacie |
| `550b609` | ponowne logowanie konta z wygasłą sesją zostaje na tym koncie (`withoutForeignAccount` usuwa `?konto=` innego konta z adresu logowania) |
| `025a265` | kafel wygasłego konta zachowuje nazwę serwera (ostatnia znana albo innego konta tego serwera) |
| `f681416` | narzędzia: `rc_fixture.py revoke`, `flaky_proxy.py` |
| `67bfbf6` | port w dymku kafla i w komunikacie o wygasłej sesji |

Każda poprawka ma test, który bez niej nie przechodzi (sprawdzone przez cofnięcie kodu poprawki).

## 4. Testy

- `flutter test test/app/`: 141 OK. `test/notifications/sound_worker_test.dart`: 4 OK.
- `tool/check.sh --live --golden` (RC_URL, RC_ADMIN_*, RC_TEST_PASSWORD, RC_E2E_*, node 24):
  format, analyze i testy wszystkich pakietów OK poza jednym testem:
  `test/e2ee/live_e2e_test.dart` „plik w pokoju szyfrowanym przez konto aplikacji” (HTTP 403 przy
  pobraniu pliku przez drugiego członka). **Ten sam błąd jest na `8421c27`**, czyli na kodzie sprzed
  f18 (sprawdzone w tymczasowym worktree). Opisali go już f15 i f16: na serwerze 3100 włączone są
  `FileUpload_ProtectFiles` i `FileUpload_Restrict_to_room_members`. To nie regresja, a E2EE i
  `rc_rest` są poza moim zakresem. Ustawień serwera nie zmieniałem.

## 5. Decyzje

- Izolat dźwięku tylko na Linuksie, bo tylko tam wątek UI jest złączony z wątkiem platformy i
  tylko tam odtworzyłem zamrożenie. Na innych systemach kolejka działa w izolacie głównym.
- Próg 10 s i przejście na dźwięk systemu do końca sesji, bez ponawiania: utknięty izolat nie
  odda wątku mpv, a nowy odtwarzacz mógłby utknąć tak samo.
- Z czekających dźwięków gra tylko najnowszy („ostatni wygrywa”): seria wzmianek nie powinna dawać serii dźwięków.
- Konto bez podsumowania bierze nazwę serwera z ostatniego podsumowania albo z innego konta tego
  samego `baseUrl`. Po zimnym starcie, gdy wygasłe konto jest jedynym na swoim serwerze, zostaje host.

## 6. Czego nie zrobiono lub nie sprawdzono

- **Przełączanie i wylogowanie w trakcie wysyłki dużego pliku, nagrywania głosu, rozmowy wideo i
  pierwszej synchronizacji: nie sprawdzone** (zabrakło czasu, a na Xvfb nie ma mikrofonu ani kamery).
- **Okno 320 px i tekst 200%: nie sprawdzone na żywo.** Bez menedżera okien Xvfb nie zmienia rozmiaru okna; wąski układ pokrywa test `wąskie okno: lista kont pod nazwą serwera`.
- Odtwarzacze w pokojach (`_KitPlayback` w `lib/src/room/content/media_player.dart`, poza zakresem)
  nadal tworzą `Player` w izolacie głównym. **Przy braku lub zatrzymaniu serwera dźwięku mogą
  zamrozić aplikację** tak samo jak dźwięk powiadomień. Nie sprawdzałem tego.
- Build debug: `NativeReferenceHolder` media_kit dzieli między izolatami bufor odtwarzaczy, a przy
  starcie drugiego izolatu wysyła `quit` do zarejestrowanych odtwarzaczy. Izolat dźwięku powstaje
  przy pierwszym dźwięku, zwykle zanim istnieje odtwarzacz w pokoju. Wydania (release) nie sprawdzałem.
- Shift+F10 na kaflu nie działa na Xvfb (patrz tabela). Klawisz Menu działa.
- Drobiazgi zostawione:
  - przy wszystkich kontach wygasłych nie ma przycisku powrotu do innego konta;
  - menu kafla ma tytuł z nazwy serwera („Rocket.Chat” dla obu serwerów testowych);
  - aktywne konto bez sieci ma znak tylko na kaflu, bez paska w treści;
  - na stronie Preferencje widać motyw globalny („Systemowy ✓”), choć serwer ma własny;
  - ostrzeżenie drift „RcDatabase created multiple times” w logu debug przy kilku kontach.
- Incydent: na początku pracy ekran :93 był zajęty przez innego agenta, a mój Xvfb nie wystartował.
  Aplikacja otworzyła się na cudzym ekranie i wpisany adres zalogował ją do emulatora tamtego
  agenta. Zamknąłem ją bez wylogowania. Od tej pory `linux_live_session.sh` odmawia startu na zajętym ekranie.

Sprzątanie: konta i pokój testowy usunięte (`rc_fixture.py cleanup`), sesje Xvfb, pośrednik,
serwer statyczny i Chrome zamknięte po PID, tymczasowy worktree usunięty.
