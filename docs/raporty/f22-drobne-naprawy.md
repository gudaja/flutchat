# f22: drobne naprawy (NAP-26, 28, 33, 35, 37, 40, test synchronizacji)

Gałąź `pc2/f22-drobne-naprawy`. Próby na żywo: aplikacja Linux (debug) na własnym Xvfb, z
magistralą sesji z `test/helpers/linux_session_bus.conf`, przeciw serwerowi jednorazowemu
(port 3200) przez pośrednika zrywającego połączenia (`f22-drobne-naprawy/proxy.py`).
Porównania z klientem web 9.1.2 w headless Chrome. Konta i pokoje prób zakładał i usuwał
`f22-drobne-naprawy/f22.py` (jednorazowe konta `f22a…`/`f22b…`, pokoje `f22-*-…`). Zrzuty
oglądane przy próbach nie są w repozytorium.

## Pozycje

| Pozycja | Przyczyna | Poprawka | Dowód (aplikacja na żywo i testy) |
|---|---|---|---|
| **NAP-40** czas ponownego połączenia | Około 25 s z f20 to **backoff**, a nie wykrywanie zerwania. Zerwanie z RST aplikacja widzi w 0,15 s, a ciche (sieć milczy) po 35–45 s (bezczynność 35 s + ping 10 s; zmierzone 38 s). Potem próby co 1, 2, 4, 8, 15 i 30 s (±20%), co widać w dzienniku pośrednika: +2, +4, +8, +14, +30 s. Sieć wracająca w trakcie 30-sekundowej przerwy czekała do następnej próby. | `DdpRealtime.reconnectNow` w stanie oczekiwania łączy od razu, ale nie częściej niż co `nudgeInterval` = 3 s od poprzedniej próby i nie przed końcem kary za limit serwera (`_notBefore`). Utknięte otwieranie lub uzgadnianie starsze niż 3 s zaczyna od nowa. Przy żywym połączeniu wysyła próbny ping (2 s), a gdy próba już trwa, nic nie robi. Nowy `ReconnectNudge` (powłoka listy pokoi) woła to przy zmianie sieci (`connectivity_plus`, już w zależnościach), wznowieniu aplikacji i ruchu użytkownika (klawisz albo kliknięcie, najwyżej raz na 15 s). | Na żywo: sieć wraca, a 1 s później jedno kliknięcie: połączenie po **1,1–1,4 s**. Bez żadnego ruchu ta sama próba trwała 13,9 s (losowe miejsce w przerwie backoffu). Ciche zerwanie z kliknięciem po 3 s wykryte po 5,1 s zamiast 38 s. Testy: 4 × „NAP-40” w `packages/rc_realtime/test/ddp_realtime_test.dart` (bez poprawki wszystkie padały) i `test/rooms/reconnect_nudge_test.dart`. |
| **NAP-40** plakietka roli po starcie bez sieci | `RoomRolesCubit` pobiera role raz, przy otwarciu pokoju. Po starcie bez sieci pobranie kończyło się błędem i nic go nie ponawiało, więc „Właściciel” nie wracał do zamknięcia pokoju. | `RoomPage` słucha `statusChanges` i przy przejściu do „połączono” odświeża role. Pierwsze zdarzenie strumienia (stan bieżący) jest tylko punktem odniesienia. | Na żywo: start przy zerwanej sieci, pokój k: wiadomość a bez plakietki i „Czeka na sieć” (`nap40-start-bez-sieci.png`). Po powrocie sieci jest plakietka „Właściciel” i wiadomość wysłana (`nap40-po-powrocie-sieci.png`). Test „NAP-40: start bez sieci: plakietka roli wraca z połączeniem” (`test/room/room_page_test.dart`) bez poprawki padał. |
| **NAP-28** oznaczenie „też w kanale” | Odpowiedź z wątku z `tshow` wyglądała jak zwykła wiadomość. Web 9.1.2 pokazuje nad nią link do rodzica z ikoną wątku. | `RcThreadOriginRow` (rc_ui): ikona wątku i tekst rodzica jako link otwierający wątek, nad treścią odpowiedzi w osi kanału (nie w panelu wątku, jak w web). Rodzica szuka w załadowanych wiadomościach, a gdy go tam nie ma, w `findMessage`. Nowe klucze l10n: `messageTileThreadOrigin` i `messageTileThreadOriginOf` (opis dla czytnika). | Na żywo: `nap28-nap37-odpowiedz-z-watku.png` („Rodzic wątku 😄” nad odpowiedzią). Test „NAP-28: odpowiedź z wątku pokazana też w kanale…” (otwiera wątek `w1`). |
| **NAP-28** ikona grupy prywatnej | Lista, nagłówek, Ctrl+K, podpowiedź `#` i wzmianki pokoi mają ten sam rodzaj ikony co web (sprawdzone w DOM web). Zwykłe `#` dla każdego pokoju zostało w dwóch miejscach poza zakresem tego zlecenia. | Brak (poza zakresem plików). | `lib/src/room_create/user_picker_field.dart:114`: adresaci przekazania wiadomości. Web pokazuje tu awatar pokoju, a `Recipient.room` ma `RoomEntry`, więc typ jest dostępny. `lib/src/room_create/create_dialogs.dart:580`: pole rodzica dyskusji. Do osobnego zlecenia. |
| **NAP-28** licznik przy otwartym pokoju | Na żywo licznik nie rósł przy pokoju na dole, przewiniętym w górę, w grupie ani przy odpowiedzi w wątku. Jedyna znaleziona droga to okno widoczne, ale bez fokusu (`AppLifecycleState.inactive` na pulpicie): `RoomTimeline` wtedy nie oznaczał przeczytania. | Pokój czyta się w stanach `resumed` i `inactive`, bo jest widoczny. | Test „NAP-28: okno widoczne bez fokusu (inactive) nadal czyta…” bez poprawki padał (1 wywołanie zamiast 2). Na żywo się nie da: bez menedżera okien GTK na Xvfb nie zgłasza utraty fokusu. |
| **NAP-35** „Przejdź do najnowszych” | Ostatni krok kółkiem na końcu okna skoku tylko poprawiał szacowany zasięg listy w trakcie układu. Przychodziło wtedy `ScrollMetricsNotification` bez `ScrollNotification`, więc pozycji nikt nie sprawdzał. Gdyby sprawdzał, `setState` w układzie dałby „Build scheduled during frame”. | `RoomTimeline` słucha też `ScrollMetricsNotification`. W fazie układu sprawdzenie pozycji przechodzi na koniec klatki. | Odtworzone na żywo przed poprawką (`nap35-przed-poprawka.png`, pokój d: koniec historii, a przycisk nadal widoczny). To wyścig z szacowanym zasięgiem: w pokojach e i f nie wyszedł. Dowodem jest test z tego przypadku (różne wysokości, skok, kółko do dołu), który bez poprawki padał: „NAP-35: kółkiem do samego dołu…” w `test/room/room_jump_test.dart`. |
| **NAP-37** szybkie reakcje | Pozycje menu miały znak i kod (`👍 :thumbsup:`). W web szybkich reakcji w menu nie ma, to dodatek aplikacji (NAP-09). | `RcMenuSection(compact: true)`: rząd samych znaków wyrównany do kolumny ikon menu. Kod jest w dymku (`RcTooltip`) i w etykiecie dla czytnika, a znak wyłączony z semantyki. Strzałki w bok przesuwają po rzędzie. | Na żywo: `nap37-menu.png`. Testy: rc_ui `rc_menu_test.dart` („sekcja w rzędzie…”) oraz „szybkie reakcje pokazują znak…” w `room_page_test.dart`, który bez poprawki padał. Goldeny `test/room/goldens/menu_wiadomosci/*` odświeżone i obejrzane. |
| **NAP-37** `:smile:` w podglądach | `messagePlainText` (cytat, panel wątków, widok wątku, podgląd na liście pokoi, wiersz początku wątku) zostawiał kody. | Kody z tabeli emoji zamienia na znaki. Nieznane kody (np. własne emoji serwera) zostają bez zmian. | Na żywo: cytat `nap37-cytat.png` i wiersz początku wątku. Powiadomienia już pokazywały znaki (osobne `notification_text.dart`, sprawdzone na żywo). Test „NAP-37: kody emoji jako znaki…” bez poprawki padał. |
| **NAP-37** Enter w metodzie wprowadzania GTK | Tylko opis, patrz niżej. | Brak (zgodnie ze zleceniem). | Analiza kodu `RcComposer`. |
| **NAP-26** `sweepVoiceTemp` | Funkcja istniała, ale nikt jej nie wołał. | Wołana przy starcie (`main.dart`) i po wylogowaniu konta (nowy `onLoggedOut` w `SessionCubit`, podpięty w `app.dart`). Katalog nagrania trzyma blokadę `.lock` (`RandomAccessFile.lock`, fcntl). Sprzątanie pomija katalogi tej kopii aplikacji (mapa `_held`), katalogi zmienione w ostatnich 5 min i katalogi z blokadą innej kopii. | Na żywo: przy starcie zniknął stary katalog bez blokady, a został stary katalog z blokadą trzymaną przez inny proces. Testy w grupie „NAP-26” (`test/voice/record_voice_engine_test.dart`): nagranie trwające w tej kopii, blokada innego procesu, świeży katalog. Dwa pierwsze bez poprawki padały. Test `onLoggedOut` w `session_cubit_test.dart`. |
| **NAP-33** zmiany pokoju bez sieci | Kolejka `SubscriptionOverlay` była tylko w pamięci. | `SyncedRoomRepository`: nieprzeczytany, ulubiony i ukryj zapisują oczekującą zmianę w `server_cache` (rodzaj `room-pending`, id `rid\|zmiana`, wartość z czasem i stanem bazowym), bez zmiany schematu. Po starcie zmiany wracają do kolejki. Wygrywa ostatnia zmiana, bo zapis nadpisuje rekord, a usuwany jest tylko rekord niezmieniony. Przed wysłaniem pomija zmianę, gdy serwer ma już tę wartość, a dla nieprzeczytanego także gdy na serwerze jest nowszy stan (`updatedAt` po czasie zmiany). | Na żywo: bez sieci gwiazdka pokoju k przełączona 3 razy, na „tak” (`nap33-ulubiony-bez-sieci.png`). Po zamknięciu aplikacji serwer miał `f = None`. Po starcie z siecią po 2 s miał `f = True`. Testy w `packages/rc_data/test/room_operations_test.dart`: restart na plikowej bazie (trzy przełączenia, jedno wywołanie) i przeczytanie na innym urządzeniu wygrywa. Oba bez poprawki padały. |
| **7** niestabilny `sync_test` | Ponowienie ścigało się z prawdziwym zegarem 5 ms. | Ponowienie czeka na bramce sterowanej z testu. | 15/15 przebiegów `dart test test/sync_test.dart` i trzy pełne `check.sh`. |

### NAP-37: Enter i metoda wprowadzania GTK (opis, bez poprawki)

Na Linuksie GTK przekazuje aplikacji zdarzenie klawisza od razu, a tekst dopiero po jej
odpowiedzi. Dlatego `RcComposer` przepuszcza Enter do metody wprowadzania i zapisuje go
w kolejce `_enters` (z modyfikatorem: nowa linia). Akcja pola (`onSubmitted`) zdejmuje
najstarszy wpis i wysyła albo wstawia nową linię.

Gdy metoda wprowadzania zje Enter bez akcji pola (np. zatwierdza nim składanie znaków, choć
pole nie zgłosiło jeszcze `composing`), wpis zostaje w kolejce do 1 s (`_enterAction`).
Shift+Enter w tym czasie dostaje akcję, która zdejmuje stary wpis bez modyfikatora, więc
wysyła zamiast złamać linię. W odwrotnej kolejności zwykły Enter może złamać linię.

Możliwe kierunki:
- wiązać wpis z akcją, czyszcząc kolejkę przy każdej zmianie tekstu, która przyszła bez
  akcji (zatwierdzenie składania);
- albo przy akcji brać rodzaj z wpisu najmłodszego, a nie najstarszego.

Każdy wymaga próby z prawdziwą metodą wprowadzania (IBus/Fcitx), której na Xvfb nie ma.

## Do odhaczenia w BACKLOG

- **NAP-26:** tak.
- **NAP-33:** tak, z ograniczeniem opisanym w decyzjach.
- **NAP-35:** tak.
- **NAP-40:** tak, z zastrzeżeniem, że role nie są zapisywane między uruchomieniami (patrz niżej).
- **NAP-28:** oznaczenie i licznik tak; ikona w dwóch miejscach `room_create` nie (poza zakresem).
- **NAP-37:** reakcje i `:smile:` tak; część GTK tylko opisana.

`BACKLOG.md` jest poza zakresem plików zlecenia, więc go nie zmieniałem.

## Czego nie sprawdzono

- **NAP-40, zdarzenie zmiany sieci na żywo:** `connectivity_plus` na Linuksie słucha
  NetworkManagera na magistrali systemowej. W próbie sieć zrywał pośrednik, a nie system,
  więc zdarzenia nie było. Sprawdzone tylko testem widżetu, tak samo jak wznowienie
  aplikacji.
- **NAP-40, porównanie czasów z web:** nie mierzyłem.
- **NAP-28, licznik przy oknie bez fokusu:** nie da się na Xvfb bez menedżera okien (GTK nie
  zgłasza utraty fokusu); tylko test.
- **NAP-26, sprzątanie po wylogowaniu:** nie sprawdzone na żywo, tylko test wywołania.
- **NAP-33:** na żywo tylko ulubiony; nieprzeczytany i ukrycie testami.
- **NAP-35 po poprawce:** na żywo nie jest dowodem, bo błąd był wyścigiem i nie odtwarzał
  się za każdym razem.
- **Tablet, Android i web:** zmiany w osi, menu i połączeniu nie były uruchamiane.

## Decyzje

- **NAP-28, okno bez fokusu:** zmiana z tego zlecenia (czytanie także przy `inactive`)
  została wycofana przy scalaniu. Web 9.1.2 w oknie bez fokusu nie oznacza przeczytania
  i aplikacja robi tak samo: licznik i powiadomienie zostają do powrotu fokusu.
- **NAP-28, ikona grupy prywatnej:** dwa brakujące miejsca w `room_create` poprawione przy
  scalaniu.
- **NAP-28, oznaczenie w panelu wątku:** w panelu wątku oznaczenia nie ma, jak w web.
- **NAP-33, ulubiony i ukrycie:** są zawsze wysyłane, chyba że serwer ma już tę wartość.
  Serwer nie ma czasów dla pojedynczych pól, a `_updatedAt` subskrypcji zmienia się też od
  nowych wiadomości. Porównanie zegara urządzenia z serwerem wymagałoby zgodnych zegarów.
  „Nowszy stan serwera” rozpoznaję więc tylko dla nieprzeczytanego.
- **NAP-40, role:** nie są zapisywane między uruchomieniami, tylko odświeżane po powrocie
  połączenia. Zapis w `repositories.dart` wymagał zmian w `rc_data.dart` i
  `synced_account.dart` (poza zakresem), więc go cofnąłem.
- **NAP-40, ograniczenia częstości:** `nudgeInterval` 3 s w realtime i 15 s dla ruchu
  użytkownika w `ReconnectNudge`. Przy wielu kontach ruch szturcha każde konto, ale każde
  najwyżej co 3 s i nie wbrew karze za limit.
- **NAP-26, zmiany poza zakresem:** `lib/main.dart`, `lib/src/app/app.dart`,
  `lib/src/session/session_cubit.dart` (+ test), po jednym wywołaniu lub parametrze. Bez
  nich sprzątania nie da się wywołać przy starcie i po wylogowaniu.
- **NAP-26, okno świeżości 5 min:** chroni katalog, którego blokady nie da się sprawdzić
  (np. system plików bez fcntl).
- **Narzędzie prób:** w `proxy.py` poprawiłem zrywanie połączeń (`shutdown` przed `close`).
  Bez tego tryb `reset` urywał połączenie dopiero przy następnych danych z serwera, po
  około 30 s, co wyglądało jak wolne wykrywanie zerwania.

## Bramka

`tool/check.sh --live --golden` (serwer testowy, serwer E2EE, Node 24):
- **Pierwszy przebieg:** jedno info analizatora w moim teście NAP-26 i testy aplikacji (atrapa
  `MockRealtime` bez `status`). Poprawione w `7408924`.
- **Drugi przebieg:** `rc_data/live_limit_test` („limit serwera nie zadziałał”). Ten test
  zależy od okna limitu współdzielonego serwera. Osobno przeszedł 2/2, a moje zmiany go nie
  dotyczą.
- **Trzeci przebieg:** **wszystkie kroki OK**.

## Sprzątanie

- Konta `f22a…`/`f22b…` i pokoje prób usunięte z serwera jednorazowego; tokeny kont
  zwracają 401.
- Na serwerze 3000 nie zmieniałem ustawień ani danych.
- Xvfb, pośrednik, sterownik web i proces trzymający blokadę zatrzymane po PID.
- Katalogi prób nagrań i pliki z tokenami w katalogu tymczasowym usunięte.
