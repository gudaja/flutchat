# f20: próby na żywo (szyfrowanie, bloki aplikacji, przeglądarka, uprawnienia, praca w tle)

Próby z punktu 7 raportu `f17-przeglad-dokonczen.md`. Najpierw każda próba na żywo, potem
poprawki. Aplikacja Linux (debug, Skia) na własnych ekranach Xvfb, z własną szyną sesji
(`test/helpers/linux_session_bus.conf`), własnym `XDG_RUNTIME_DIR` i własnym gnome-keyring.
Do porównań oryginalny klient web w headless Chrome (Playwright). Serwery: 3100 (E2EE),
3200 (jednorazowy, także przez emulator aplikacji z f14), 3000 tylko przez `tool/check.sh --live`.
Konta i pokoje z przedrostkiem `f20-`. Na końcu usunięte, tokeny REST wylogowane.

## 1. Commity

| commit | punkt | co |
|---|---|---|
| `ff888d6` | NAP-24 | E2EE: gdy sieć nie odpowiada (połączenia wiszą, a nie są odrzucane), start bierze klucze z urządzenia po `serverWait` (3 s), a nie po limicie żądania (30 s). Spóźniona odpowiedź serwera jest sprawdzana od razu |
| `4b45190` | NAP-25 | E2EE: po resecie kluczy na innym urządzeniu, przy niezapisanym losowym haśle, aplikacja nie odsyła na serwer starej pary kluczy, tylko tworzy nową |
| `a174cfc` | NAP-31 | UiKit: przyciski bloków są szerokie na treść (`compact`, jak `ButtonElement` w web). Wcześniej miały najmniej 56 px, przez co „Pokaż więcej” spadało do nowego wiersza |
| `ace08d5` | NAP-34 | web: prawy przycisk w polu tekstowym zaraz po menu wiadomości albo pokoju pokazywał naraz menu przeglądarki i pasek „Wklej”. Menu przeglądarki włączane i wyłączane wprost kanałem silnika |
| `64420ea` | NAP-31 | goldeny `test/room/goldens/komendy` po zwężeniu przycisków bloków |

Każda zmiana zachowania ma test, który bez niej nie przechodzi. Sprawdziłem to, uruchamiając
test przed poprawką:

- `ff888d6`: `packages/rc_e2ee/test/keys_test.dart`, grupa NAP-24, dwa testy: „sieć nie
  odpowiada…” i „spóźniona odpowiedź serwera…”;
- `4b45190`: `keys_test.dart`, test „reset na innym urządzeniu przy niezapisanym losowym
  haśle…”;
- `a174cfc`: `packages/rc_ui/test/uikit/rc_uikit_blocks_test.dart`, test „actions: krótkie
  przyciski szerokie na treść…”;
- `ace08d5`: `packages/rc_ui/test/components/rc_browser_context_menu_test.dart`, test „web:
  pole tekstowe po menu wiadomości…”. Działa tylko w przeglądarce, bo pola tekstowe czytają
  `BrowserContextMenu.enabled` tylko przy `kIsWeb`:
  `cd packages/rc_ui && flutter test --platform chrome test/components/rc_browser_context_menu_test.dart`.
  W VM (`check.sh`) jest pominięty. Żeby plik w ogóle ruszył w przeglądarce,
  `test/flutter_test_config.dart` w `rc_ui` nie ładuje tam fontów przez `dart:io` (goldeny są
  tylko w VM).

## 2. Próby

| # | próba | wynik | dowód |
|---|---|---|---|
| 1a | NAP-24: aplikacja za pośrednikiem TCP, który **odrzuca** połączenia; start bez sieci | OK. Lista i wiadomości odszyfrowane z pamięci, bez paska błędu E2EE, tylko pasek „Brak połączenia” | zrzuty; log aplikacji „start: bez serwera, klucze z urządzenia” |
| 1b | NAP-24: pisanie offline do kolejki, powrót sieci | OK. Dwie wiadomości z „Czeka na sieć”, po powrocie na serwerze dokładnie 2 nowe (REST `groups.history`), web je odczytał | liczba wiadomości przed i po; tekst w web |
| 1c | NAP-24: pośrednik, który **trzyma** połączenia bez odpowiedzi | **błąd → `ff888d6`**. Przed poprawką E2EE było gotowe dopiero po 30 s, a wiadomość miała opis „Wyślę, gdy szyfrowanie będzie gotowe”. Po poprawce gotowe po ok. 3 s, wiadomość wysłana raz | log z czasami; 6 wiadomości na serwerze, bez duplikatu |
| 1d | hasło E2EE zmienione w web, gdy aplikacja była offline | OK. Po powrocie nic się nie zmienia, wiadomości dalej czytelne (klucz prywatny ten sam, zmienia się tylko jego szyfrowanie). Web wymaga hasła ≥ 30 znaków | zrzuty |
| 1e | klucze zresetowane w web, gdy aplikacja była offline | po powrocie „Sesja wygasła. Zaloguj się ponownie.” (serwer wylogował wszystkie sesje; web pokazuje sam ekran logowania). Po zalogowaniu „Zapisz nowe hasło”. Historia wraca, gdy drugi członek w web rozda nowy klucz pokoju | zrzuty |
| 1f | to samo przy **niezapisanym** losowym haśle | **błąd → `4b45190`**. Aplikacja odsyłała starą parę kluczy (ten sam odcisk klucza publicznego przed i po resecie). Po poprawce nowa para (inny odcisk), w logu „serwer bez kluczy, lokalne z niezapisanym hasłem” | odciski kluczy publicznych z `e2e.fetchMyKeys` |
| 1g | reset kluczy w web, gdy aplikacja jest online | po ok. 10 s wylogowana przez DDP, „Sesja wygasła” | zrzut |
| 2a | NAP-25: grupa szyfrowana z trzema osobami (a: aplikacja, b i c: web); wiadomości przed resetem | OK, wszystkie u wszystkich trojga | zrzuty |
| 2b | reset klucza pokoju z aplikacji („Wyłączyć szyfrowanie?” → „Zresetuj klucze szyfrowania pokoju”) | OK. `e2eKeyId` się zmienia, b i c (nowe sesje web) dostają klucz, nowe wiadomości czytelne u trojga, stare też (aplikacja ma odszyfrowaną treść w pamięci) | `e2eKeyId` z REST przed i po; zrzuty |
| 2c | reset klucza pokoju z web (b, po resecie własnych kluczy; a i c offline) | OK. c i a (po restarcie) czytają stare i nowe. b nie czyta starych („cannot be decrypted”), tak samo jak web. Wiadomość z aplikacji doszła do b i c | `e2eKeyId`; zrzuty |
| 2d | komunikat po resecie własnych kluczy w aplikacji | OK: „Klucze szyfrowania zostały zresetowane, a serwer wylogował wszystkie sesje konta. Zaloguj się ponownie.” | zrzut |
| 2e | to samo przy drugim koncie w aplikacji | działa, ale z uwagami dla obszaru wielu kont (p. 4) | zrzuty |
| 3a | NAP-31 w wiadomości obok web (emulator aplikacji): data w akcesorium, `time_picker`, pusty `datepicker`, `linear_scale` z opisami, `callout` z przyciskiem, `conditional`, obraz, 8 przycisków | wygląd zgodny poza różnicami z p. 3. Po `a174cfc` „Pokaż więcej” mieści się w wierszu, jak w web | zrzuty obok siebie |
| 3b | wysłane wartości w wiadomości, pole po polu (dziennik emulatora) | aplikacja: skala `"4"`, callout `"callout-btn"`, P7 `"p7"`, data `2026-12-31`, godzina `20:30`. Web: callout i P7 takie same. Skala **bez `value`**, a pola z wartością początkową wracają do niej i wysyłają starą wartość (błędy web 9.1.2, p. 3) | wpisy `blockAction` z dziennika |
| 3c | okno (`/f14 okno`): przypięty nagłówek, `viewSubmit` | nagłówek z tytułem i stopka z przyciskami zostają przy przewijaniu w obu. Stan zgodny pole po polu (`name`, `color`, `date`, `time`, `num`, `size`, `scale`) poza `agree` i `on` (p. 3) | stan `view.state` z obu klientów |
| 3d | panel boczny (`/f14 panel`): data, godzina, skala 0–10, callout | stan zgodny pole po polu (`bdate`, `btime`, `bscale: "7"`, puste `barin`), oba zamykają panel po zapisie. Skala 0–10 mieści się w panelu aplikacji, w web jest ucięta z prawej | stan z obu; zrzuty |
| 3e | data po polsku i angielsku | aplikacja: „24.12.2026” / „12/24/2026”, kalendarz i zegar po polsku albo angielsku, zgodnie z językiem aplikacji. W web pole daty idzie za językiem systemu przeglądarki, nie interfejsu: z interfejsem en-US dalej „dd.mm.rrrr” | zrzuty |
| 4 | NAP-34 w Chrome (wersja web aplikacji, `flutter build web --release`), sonda `contextmenu` (`defaultPrevented`) i zrzuty | wiadomość, tekst wiadomości, pokój na liście, obraz, załącznik z obrazem: menu aplikacji, menu przeglądarki zablokowane. Link w tekście i pole wiadomości: menu przeglądarki, bez menu aplikacji. Puste miejsce w nagłówku: menu przeglądarki, bo aplikacja nie ma tam własnego. **Błąd → `ace08d5`**: w polu wiadomości po menu wiadomości albo pokoju i Esc pokazywały się dwa menu. Po poprawce, w tej samej sekwencji, jest tylko menu przeglądarki | wynik sondy dla każdego miejsca; zrzuty przed i po |
| 5a | uprawnienia na żywo obok web (ten sam użytkownik): moderator nadany i zabrany | oba od razu: „Edytuj” i menu w panelu informacji o pokoju, potem z powrotem „Ukryj/Opuść” | zrzuty obok siebie po każdym kroku |
| 5b | wyciszenie i jego zdjęcie | oba blokują pole. Aplikacja: „Wyciszono Cię w tym pokoju.”, web: „Ten pokój jest tylko do odczytu”. Oba chowają ikonę rozmowy wideo i oddają pole po zdjęciu | zrzuty |
| 5c | pokój tylko do odczytu, potem właściciel (`post-readonly`) nadany i zabrany, potem tryb wyłączony | oba zgodne w każdym kroku: blokada pola, wyszarzona ikona wideo, właściciel znów może pisać i ma „Edytuj”, po zabraniu roli blokada wraca, po wyłączeniu trybu pole wraca | zrzuty |
| 6 | praca w tle: aplikacja otwarta 60 min (kanał otwarty), drugi klient pisze co minutę do kanału, co 5. minutę także w rozmowie bezpośredniej | OK. 60/60 wiadomości kanału w bazie aplikacji, bez duplikatów, każda po 0,21–0,28 s od wysłania. 12/12 bezpośrednich: licznik 12 i ostatnia wiadomość w liście. Przez cały czas 1 połączenie TCP do serwera, 39 deskryptorów, 141–143 wątki. RSS 861 → 942 MB (szczyt 956 MB), z każdą godziną wolniej (p. 4) | dziennik JSONL co minutę; zrzuty co 10 min; zapytanie do bazy na końcu |

## 3. Różnice z web zostawione bez zmian (decyzje)

- **Skala `linear_scale` w wiadomości**: web 9.1.2 wysyła `blockAction` bez `value` (sprawdzone
  dwoma przyciskami, także kliknięciem w środek przycisku). Aplikacja wysyła wybraną liczbę, jak
  w oknie i panelu, gdzie web też ją wysyła. Zostaje, bo inaczej aplikacja traci wybór.
- **Data i godzina z wartością początkową w wiadomości**: w web pole wraca do wartości
  początkowej i wysyła ją zamiast nowej. Aplikacja wysyła nową. Zostaje.
- **`checkbox` i `toggle_switch` z jawnym `initialOptions: []`**: web wysyła w stanie okna
  `[]`, aplikacja pomija pole (`{}`). Model w `rc_core` nie odróżnia braku `initialOptions` od
  pustej listy. Poza zakresem tego zlecenia, nie poprawiane. Aplikacje zwykle obsługują oba
  przypadki.
- **Układ skali**: web ma „mało 1 2 3 4 5 dużo” w jednym wierszu, aplikacja ma opisy nad i pod
  przyciskami (decyzja z f16). Zostaje: w panelu 0–10 mieści się tylko w układzie aplikacji.
- **Obraz w wiadomości**: web rysuje go na szerokość tytułu (34 px przy tytule „Obraz”),
  aplikacja na szerokość bloku, najwyżej 360. Zostaje (cecha web, decyzja z f16).
- **Pola w oknie**: w web listy wyboru, data i godzina zajmują całą szerokość, w aplikacji mają
  szerokość treści. Działanie bez różnic, nie zmieniane.
- **„Pokaż więcej”**: web nie tłumaczy („Show more...”), aplikacja tak.
- **Nagłówek pokoju i pole przy roli**: web pokazuje właścicielowi i moderatorowi „Add topic”
  w nagłówku, a w pokoju tylko do odczytu napis nad polem. Aplikacja nie ma ani jednego, ani
  drugiego. Bez błędu działania, do rozważenia osobno.

## 4. Uwagi dla innych obszarów (nie poprawiane, poza zakresem plików)

- **Wiele kont i zamrożenie (`session`, `app`):**
  - po starcie z dwoma kontami aplikacja raz przestała reagować: główny wątek w
    `futex_do_wait`, główny isolate nie odpowiadał na VM service. Restart pomógł;
  - przy drugim koncie strzałka „Wróć do kont” (`_EntryWithCancel`) nakłada się na ikonę paska
    komunikatu;
  - pasek konta w tle po resecie jego kluczy mówi „Sesja … wygasła”, bez informacji o resecie
    (`SessionNotices` zawsze `accountsExpiredNotice`);
  - po ponownym zalogowaniu pierwszego konta aplikacja pokazała drugie;
  - ostrzeżenie drift „RcDatabase created multiple times”.
- **Połączenie (`rc_realtime`):** po powrocie sieci ponowne połączenie trwało ok. 25 s. Po
  starcie offline zniknęła plakietka „Właściciel” przy wiadomościach (nie sprawdzałem, kiedy
  wraca).
- **`rc_data` (`repositories.dart`):** opis blokady wysyłki „notReady” odświeża się tylko przy
  połączeniu (`keysChanged` przy `_engine.isConnected`), więc offline zostaje stary opis.
- **Reset kluczy z innego urządzenia:** aplikacja pokazuje „Sesja wygasła”, bo dostaje tylko
  wylogowanie, bez przyczyny. Web pokazuje sam ekran logowania. Komunikat o resecie jest tylko
  po resecie z tej aplikacji.
- **Pamięć w tle:** RSS rósł o ok. 1,3 MB/min, z czasem wolniej (wersja debug, JIT). Bez
  wycieku deskryptorów, wątków ani połączeń. Do sprawdzenia na wersji release, jeśli wzrost
  zostanie.
- **`check.sh --live`:** pierwszy przebieg miał jeden błąd w `rc_realtime`
  (`live_test.dart: powiadomienie…`). Serwer 3000 odpowiadał limitem subskrypcji DDP
  („limit subskrypcji stream-notify-user, ponowię za 16 s”), prawdopodobnie przez równoległy
  ruch innych agentów. Pakietu nie zmieniałem. Drugi przebieg przeszedł w całości.

## 5. Co można odhaczyć w BACKLOG

Nie zmieniałem `docs/BACKLOG.md`, bo równolegle pracują nad nim inni.

| punkt | odhaczyć? | uzasadnienie |
|---|---|---|
| NAP-24 | **tak** | start bez sieci (odrzucone i milczące połączenia), kolejka i wysłanie raz, zmiana hasła i reset w web przy aplikacji offline. Błąd milczącej sieci naprawiony (`ff888d6`) |
| NAP-25 | **tak** | reset klucza pokoju z aplikacji i z web przy trzeciej osobie, stare i nowe wiadomości u trojga, jasny komunikat po resecie z aplikacji. Cofanie resetu przy niezapisanym haśle naprawione (`4b45190`). Komunikat dla konta w tle to obszar wielu kont (p. 4) |
| NAP-31 | **tak** | wszystkie bloki z punktu obok web, w wiadomości, oknie i panelu, wartości pole po polu, data w obu językach. Szerokość przycisków poprawiona (`a174cfc`). Różnice z web opisane w p. 3 |
| UIK-01 | **tak** | pozostałe bloki w wiadomości sprawdził obok web f14, brakujące (`callout`, `conditional`, `time_picker`, `linear_scale`) są teraz sprawdzone na żywo |
| UIK-02 | już `[x]` | interakcje w wiadomości, oknie i panelu działają i zgadzają się z web (p. 3b–3d) |
| NAP-34 | **tak** | prawdziwy Chrome na zbudowanej wersji web: menu przeglądarki tylko na linku, w polu tekstowym i tam, gdzie aplikacja nie ma własnego menu. Podwójne menu w polu naprawione (`ace08d5`) |

## 6. Wyniki testów

- `tool/check.sh --golden`: **OK** (pub get, format, analyze, testy 7 pakietów).
- `tool/check.sh --live` (serwer 3000, serwer E2EE pod 127.0.0.1:3100, `RC_E2E_NODE` = Node
  22): **OK** w drugim przebiegu. Pierwszy: jeden błąd w `rc_realtime` przez limit serwera
  (p. 4).
- `packages/rc_e2ee`: 108 testów OK, `dart analyze` bez uwag.
- `packages/rc_ui`: 1133 testy OK, 1 pominięty (test z przeglądarki), `dart analyze` bez uwag.
- `flutter test --platform chrome test/components/rc_browser_context_menu_test.dart`
  (`rc_ui`): 6/6 OK. Bez `ace08d5` nowy test nie przechodzi (pasek „Wklej” obecny).

## 7. Czego nie sprawdziłem

- NAP-34 na innych przeglądarkach niż Chrome. Natywnego menu nie widać na zrzutach z trybu
  headless, więc ocena opiera się na `defaultPrevented` zdarzenia `contextmenu` i na zrzutach
  menu aplikacji.
- Data po angielsku tylko w wiadomości (okno i panel tylko po polsku).
- Uprawnienia globalne (zmiana uprawnień roli `user`). Sprawdzone tylko role w pokoju,
  wyciszenie i tryb tylko do odczytu, oraz panel informacji o pokoju. Bez panelu członków.
- Praca w tle trwała godzinę na wersji debug. Bez uśpienia systemu i bez wersji release.
- Reset klucza pokoju na serwerze 3100 z czwartą osobą offline przez dłużej niż jedno
  rozdanie kluczy.

## 8. Narzędzia prób

W `docs/raporty/f20-proby-na-zywo/`:

- `proxy.py`: pośrednik TCP z trybami `up`, `reset` (odrzuca), `hang` (trzyma bez odpowiedzi);
- `app.sh` i `inner.sh`: uruchamianie aplikacji na Xvfb z własną szyną i gnome-keyring
  (na bazie skryptu z f14);
- `webd.mjs` i `w.sh`: trwały sterownik Chrome z sondą `ctx` (prawy przycisk i
  `defaultPrevented`). Playwright ze zmiennej `PLAYWRIGHT_CORE`;
- `rc.py`: REST z tokenami poza repo. Pliki `.env` serwerów ze zmiennych `F20_ENV_3100` i
  `F20_ENV_3200`;
- `bg.py`: próba pracy w tle;
- `emulator.patch`: dodatki do emulatora z f14: `time_picker` i callout w oknie, data,
  godzina, skala i callout w panelu, komenda `/f14 nap31`.
