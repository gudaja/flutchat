# f21: odtwarzacz w osobnym izolacie (NAP-38), konta w trakcie pracy (NAP-39), 320 px i tekst 200%

Gałąź `pc2/f21-odtwarzacz-i-konta`, od `1e6776d`.

## 1. NAP-38: przyczyna

Jest to ta sama przyczyna, którą f18 znalazł dla dźwięku powiadomień, tylko w odtwarzaczu
w rozmowie (`_KitPlayback`). Na Linuksie Flutter 3.50 uruchamia izolat główny na głównym wątku GTK.
`Player()` z media_kit tworzony w izolacie głównym wywołuje synchronicznie `mpv_hook_add`
(czeka na rdzeń mpv) i obserwuje `audio-device-list`. Ta obserwacja każe rdzeniowi sondować
PipeWire bez względu na `ao`. Gdy sondowanie utknie, utyka cały interfejs.

Stos z zamrożenia (strażnik `linux_freeze_watch.py` z gdb): wątek główny w `mpv_hook_add`, wątek
`core` mpv w libpipewire.

- Bez serwera dźwięku jest to `pw_thread_loop_stop` (zgubione wybudzenie).
- Przy zatrzymanym serwerze rdzeń czeka na jego odpowiedź.

Częstość bez serwera zmierzyłem sondą w Pythonie (ctypes, sam libmpv, te same wywołania co
media_kit): utknęło 5 rdzeni na 150 (~3%). W aplikacji przewinięcie pokoju z sześcioma filmami
tworzy kilka odtwarzaczy, więc zamrożenie pojawia się często (tabela niżej).

Natywna wtyczka media_kit_video też woła mpv synchronicznie na wątku GTK:

- `mpv_render_context_create` przy tworzeniu tekstury;
- `mpv_render_context_free` przy jej zwalnianiu (czeka na rdzeń);
- `mpv_get_property("video-out-params")`, gdy rozmiar w konfiguracji wynosi 0.

Samo przeniesienie `Player` do izolatu nie wystarcza, ważna jest też kolejność.

## 2. NAP-38: poprawka (`d7855f4`)

Na Linuksie każdy odtwarzacz w rozmowie działa we własnym izolacie (`IsolatedPlayback`,
`lib/src/room/content/isolated_playback.dart`). Na innych systemach zostaje `_KitPlayback`.

- **Izolat:** `KitPlaybackEngine` tworzy `Player`, czeka na pierwszą listę urządzeń i dopiero wtedy
  zgłasza gotowość. `ao` wybiera z listy (pipewire > pulse > alsa > null), więc bez serwera film
  gra bez dźwięku, a nie wisi.
- **Tekstura:**
  - tworzymy ją własnym kanałem `com.alexmercerind/media_kit_video` (`VideoOutputManager.Create/SetSize/Dispose`, `video_surface.dart`);
  - powstaje dopiero po gotowości rdzenia i przed `open`, ze stałym rozmiarem początkowym 320x180, więc wtyczka nie pyta mpv o rozmiar;
  - zwalniamy ją dopiero, gdy izolat potwierdzi `stop`.
  
  Kiedy rdzeń utknie, tekstura zostaje (wyciek zamiast zamrożenia).
- **Utknięcie:** bez gotowości w 10 s odtwarzacz przechodzi w stan „nie udało się”, a izolat dostaje
  `dispose`. Przy trzech utkniętych izolatach kolejne odtwarzacze od razu kończą się błędem i nie
  tworzą nowych.
- **Podgląd:** z `aid=no` i `cache=no`, a `aid=auto` dopiero po naciśnięciu „odtwórz”. Przewijanie
  osi nie otwiera więc wyjścia dźwięku.
- **`NativeReferenceHolder`** (tylko debug): każdy izolat, który woła `MediaKit.ensureInitialized`,
  wysyła `quit` do wszystkich zarejestrowanych uchwytów mpv, także tych z innych izolatów (plik
  rejestru w katalogu tymczasowym). Dwa izolaty media_kit (dźwięk powiadomień z f18 i odtwarzacz)
  zamykały sobie nawzajem odtwarzacze. Dlatego `forgetMediaKitReferences()` usuwa rejestr przed
  `ensureInitialized`, zarówno w izolacie odtwarzacza, jak i w izolacie dźwięku. W wersji release
  rejestr nie działa.
- Wspólna logika stanu przeszła do `kit_status.dart`, a interfejs `MediaPlayback` do `playback.dart`.

Testy (`test/room/content/isolated_playback_test.dart`, 12): blokujący silnik (2 s snu) nie
zatrzymuje zegara izolatu głównego, odtwarzacz przechodzi w stan błędu, a licznik utkniętych
wraca do 0. Pozostałe sprawdzają:

- limit utkniętych izolatów;
- kolejkę poleceń do gotowości;
- kolejność tekstura → `open` oraz `stop` → zwolnienie tekstury → `dispose`;
- że utknięty `stop` nie zwalnia tekstury;
- błąd w `prepare`;
- wybór `ao`;
- rozmiar tekstury;
- usuwanie rejestru;
- nazwę izolatu.

## 3. NAP-38: przebiegi

Strażnik `test/helpers/linux_freeze_watch.py --action test/helpers/linux_media_scroll.sh`. Jedna
seria to wejście do pokoju z sześcioma filmami i dwoma nagraniami głosowymi, przewinięcie osi
w górę i w dół oraz odtworzenie i pauza filmu. Ping co 1 s przez VM service (debug) albo D-Bus
`org.gtk.Actions.List` (release). Zamrożenie oznacza brak odpowiedzi przez 10 s.

| Wariant | Przed poprawką | Po poprawce |
|---|---|---|
| A: brak serwera dźwięku (debug) | **3 z 6 zamrożone** (A-przed-2, -5, -6; gdb budzi) | 0 z 4 (A-po-1…4, po 14 serii) |
| D: serwer zatrzymany SIGSTOP (debug) | **3 z 3 zamrożone** (gdb nie pomaga) | 0 z 2 (D-po-1, -2; odtwarzacze kończą się błędem „brak odpowiedzi w 10000 ms”, okno odpowiada) |
| C: serwer działa (debug) | 0 z 2 | 0 z 1 |
| E: serwer zatrzymany w trakcie odtwarzania (debug) | 0 z 2 | 0 z 2 |
| A: brak serwera, **release**, ping D-Bus | nie mierzone | 0 z 2 (po 14 serii) |

Razem przed poprawką: 6 zamrożeń w 13 przebiegach. Po poprawce: 0 w 11 przebiegach (126 serii).

Na żywo po poprawce:

- Bez serwera dźwięku film pokazuje pierwszą klatkę we właściwych proporcjach i gra bez dźwięku.
- Z działającym PipeWire w czasie odtwarzania pojawia się węzeł `mpv` (dźwięk idzie). Tak samo działa wiadomość głosowa (`glos1.mp3`, 0:02/0:06, węzeł `mpv`).
- Wersja release (`flutter build linux --release`) pokazuje podglądy i odtwarza.
- Przy zatrzymanym serwerze odtwarzacz po 10 s pokazuje błąd, a reszta okna działa.

## 4. NAP-39: konta w trakcie pracy

Konta: A = 3200 przez wolny pośrednik (`flaky_proxy.py slow`), B = 3100, C = 3200 (duże konto:
160 pokoi po 30 wiadomości, `rc_fixture.py bulk`). Sesja z własnym PipeWire i wirtualnym źródłem
mikrofonu.

| Próba | Wynik |
|---|---|
| Wysyłanie 20 MB na A, przełączenie na B i z powrotem | wysyłanie trwa dalej (18% → 31% → koniec); wiadomość jest tylko na 3200 (sprawdzone REST), 3100 bez zmian |
| Wylogowanie A z menu kafla w trakcie wysyłania, gdy aktywne jest B | okno ostrzega „Jeden plik jest jeszcze wysyłany… i przepadnie.” (nic nie znika po cichu); po „Anuluj” plik doszedł |
| Nagrywanie na A, przełączenie na B | `pw-record` i `ffmpeg` się kończą, węzła nagrywania brak, nic nie wysłane. **Błąd:** nagranie znikało bez słowa. Poprawione w `1c5d6a6` (komunikat „Nagrywanie przerwane, nagranie nie zostało wysłane.”), po poprawce sprawdzone na żywo |
| Pierwsza synchronizacja dużego konta C, przełączenie na A po ~1 s | lista pokazuje tylko pokoje A |
| Wylogowanie C w trakcie pierwszej synchronizacji | powrót na A bez błędów |
| Kafle trzech kont (3207, 3100, 3200) | **Błąd:** znaki „2, 1, 2”. Poprawione w `64bee1d`, po poprawce kafle są różne |
| Wygasły wszystkie konta (`rc_fixture.py revoke` dla A i B) | **Błąd:** ekran logowania mówił „Wybierz to konto na liście”, choć nie było ani listy, ani powrotu. Poprawione w `8209013`: komunikat konta w tle ma przycisk „Zaloguj się”. Na żywo: przycisk przechodzi do logowania 3100, a po zalogowaniu aplikacja zostaje na 3100 i pokazuje komunikat o 3207 |
| Reset kluczy konta w tle | konto w tle dostaje teraz komunikat o resecie kluczy z ikoną klucza zamiast „sesja wygasła” (`8209013`, test widżetu; konta testowe nie mają resetu, więc tego nie sprawdzałem na żywo) |
| Rozmowa wideo | na 3100 i 3200 nie ma dostawcy (`video-conference.providers` puste), więc **nie sprawdzone na żywo**. Z kodu: dołączenie otwiera adres dostawcy na zewnątrz, a okienka dzwonienia pojawiają się tylko dla aktywnego konta |

Każda poprawka ma test, który bez niej nie przechodzi (sprawdzone przez cofnięcie kodu
poprawki):

- `test/room/composer_bar_test.dart`;
- `test/app/server_switcher_test.dart`;
- `test/app/multi_account_test.dart` („wygasły wszystkie konta…”);
- `test/app/session_notices_test.dart`.

## 5. 320 px i tekst 200%

- **Tekst 200%:** Flutter na Linuksie czyta skalę tekstu z portalu `org.freedesktop.portal.Settings`. W izolowanej sesji portalu nie ma, a gsettings nie pomaga. Dlatego atrapa pulpitu dostała portal z `text-scaling-factor` (`1bc934b`, `TEXT_SCALE=2` w `linux_live_session.sh`).
- **320 px:** minimalne okno na pulpicie to 400×400 (`minimumWindowSize`, jak w kliencie Electron). GTK wymusza to przy każdej zmianie rozmiaru z wyjątkiem pierwszej po starcie. Ekrany do pokoju włącznie (bez odtwarzacza) sprawdziłem przy 320×720, a odtwarzacz przy 400×900, czyli rzeczywistym minimum na pulpicie.

Wyniki przy 320 px i 200%:

- Pasek górny i wyszukiwarka się skracają (wielokropek).
- Lista pokoi jest w szufladzie.
- Nagłówek pokoju, wiadomości i pole pisania łamią się poprawnie.
- Menu konta się przewija.
- Okno „Wylogować się?” przewija treść, a przyciski zostają na dole.

Przy 400 px i 200% odtwarzacz filmu (podgląd, odtwórz, suwak, czas, 1x, pełny ekran) i wiadomość
głosowa mieszczą się w całości.

Zauważone, poza moim zakresem:

- Przy 320×720 i 200% pasek „Podaj/Zapisz hasło szyfrowania” zajmuje około 1/3 wysokości okna i nie da się go zwinąć, więc na oś zostaje około 150 px (E2EE i `rooms_shell`).

## 6. Testy

- `tool/check.sh --live --golden` (RC_URL=3000, RC_ADMIN_*, RC_TEST_PASSWORD, RC_E2E_URL=3100, RC_E2E_ADMIN_*):
  - analyze i testy pakietów flutchat, rc_core, rc_data, rc_realtime, rc_rest i rc_ui: OK.
  - format wskazał jeden plik, poprawione w `3afcb16`.
  - rc_e2ee padł na `live_e2e_web_test.dart`, bo w PATH nie było `node`. Po powtórzeniu z node 24: **111 OK**.
- `flutter test test/app`: OK (z nowymi testami).

## 7. Decyzje

- Izolat odtwarzacza tylko na Linuksie, tak jak izolat dźwięku w f18. Tylko tam wątek UI jest złączony z wątkiem platformy i tylko tam odtworzyłem zamrożenie.
- Jeden izolat na odtwarzacz zamiast wspólnego. Utknięty rdzeń blokuje wtedy tylko swój odtwarzacz, a reszta działa. Limit trzech utkniętych izolatów ogranicza wyciek wątków.
- Teksturę tworzy nasz kod przez kanał wtyczki, a nie `VideoController`. Tylko tak można ustalić kolejność wywołań i nie dopuścić do pytania mpv o rozmiar na wątku GTK. Jeśli wtyczka zmieni nazwy metod kanału, test na żywo pokaże czarny podgląd. Testy jednostkowe sprawdzają tylko kolejność.
- `KitPlaybackEngine.dispose` czeka 6 s przed `Isolate.exit`, bo media_kit niszczy rdzeń (`mpv_terminate_destroy`) 5 s po `dispose`.
- Komunikat o przerwanym nagraniu pokazuje SnackBar zapamiętany w `didChangeDependencies` (`composer_bar.dart`, poza zakresem, najmniejsza zmiana). Kontekst w `dispose` jest już nieaktywny.
- Komunikat o wygasłej sesji konta w tle nie odsyła już „do listy”, tylko ma przycisk „Zaloguj się” (`SessionCubit.activate`).
- Nie obniżałem minimum okna 400×400. To świadoma wcześniejsza decyzja (`e769dda`, jak w kliencie Electron).

## 8. Czego nie zrobiono lub nie sprawdzono

- Wersja release z zatrzymanym serwerem (wariant D) nie była mierzona; release mierzyłem tylko w wariancie A.
- Rozmowa wideo w trakcie przełączania konta (brak dostawcy na serwerach prób).
- Reset kluczy konta w tle na żywo (tylko test widżetu).
- Windows i macOS: tam zostaje `_KitPlayback` w izolacie głównym bez zmian.
- Wygasłe konta nie przetrwają restartu (token jest usuwany z magazynu, f18). Po restarcie zostaje ekran „Połącz z serwerem” z adresem ostatniego konta. Tak to zaprojektowano, więc nie zmieniałem.
- Okno wylogowania z menu awatara przy kilku kontach nie podaje nazwy konta (drobne, zostawione).
- Nagranie głosowe przed odtworzeniem pokazuje „0:00 / 0:00”, bo dla dźwięku nie tworzę podglądu, żeby przewijanie nie otwierało plików. Czas pojawia się po „odtwórz”.
