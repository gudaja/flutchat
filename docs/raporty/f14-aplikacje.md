# f14-aplikacje: aplikacje UiKit, wideorozmowy i administracja na żywo

Gałąź zadania `f14-aplikacje`. Sprawdzałem na jednorazowym serwerze Rocket.Chat 9.1.2
(`http://127.0.0.1:3200`). Obok działał oryginalny klient web (headless Chrome przez CDP), a flutchat
chodził na własnym Xvfb, z własnym HOME, `XDG_RUNTIME_DIR` i szyną sesji z
`test/helpers/linux_session_bus.conf`. Na serwerze zakładałem tylko własne pokoje. Jedną zmianę
uprawnień cofnąłem (opis niżej). Kontenerów ani serwerów 3000 i 3100 nie ruszałem. Każdy błąd ma test,
który bez poprawki nie przechodzi, i osobny commit.

## 1. Aplikacja testowa i blokada licencji

Aplikację Apps-Engine (TypeScript) napisałem w osobnym katalogu poza repo. Kopia źródeł jest w
[`f14-aplikacje/app/`](f14-aplikacje/app/), a opis wszystkich funkcji w `app/README.md`. Obejmuje:

- komendę `/f14` (bloki, okno, panel, baner, efemeryczna);
- przyciski akcji we wszystkich kontekstach (`roomAction`, `messageAction`, `messageBoxAction`,
  `userDropdownAction`, `roomSideBarAction`), także z filtrami ról i rodzaju pokoju;
- wiadomość ze wszystkimi blokami UiKit;
- formularz z każdym rodzajem pola i błędami pól;
- `modal.update`, `modal.push`, `modal.close`, `modal.clear`, `contextual_bar.*`, `banner.*`;
- dostawcę wideorozmów `f14`.

Narzędzia npm (apps-cli 1.14, apps-engine 1.69, ui-kit 3.0, typescript 5) zainstalowałem tylko w tamtym
katalogu, z `--ignore-scripts`. Esbuild bez skryptu instalacyjnego nie ma binarki, więc dodałem
`esbuild-linux-64@0.12.29` i ustawiłem `ESBUILD_BINARY_PATH`. Polecenie pakowania jest w README.

**Serwer nie pozwala włączyć prywatnej aplikacji bez licencji. Licencji nie obchodziłem.**

- Instalacja paczki się udaje (`POST /api/apps`), aplikacja ma stan `initialized`.
- Włączenie (`POST /api/apps/<id>/status`, `{"status":"manually_enabled"}`) zwraca
  `{"success":false,"error":"license-prevented"}`. Odmawia `canEnableApp`
  (`ee/server/lib/license/canEnableApp.ts`), bo bez licencji limit `privateApps` wynosi 0.
- Aktualizacja paczki zwraca `Cannot_Update_Exempt_App`.
- `ui.interaction` do wyłączonej aplikacji zwraca `200 {}` i nic nie robi.
  `video-conference.start` bez dostawcy zwraca `no-videoconf-provider-app`.

Aplikacja 0.0.1 zostaje zainstalowana na 3200, wyłączona.

**Zastępstwo: emulator po REST i strumieniu.** Kopia jest w
[`f14-aplikacje/emu/`](f14-aplikacje/emu/). `emulator.py` to pośrednik HTTP i WebSocket na `:3299`
przed `127.0.0.1:3200`. Odpowiada za aplikację tak, jak robi to Apps-Engine, a resztę przekazuje do
serwera bez zmian:

- obsługuje `/api/apps/ui.interaction/<id>`, `/api/apps/actionButtons`, `/api/apps/languages` oraz
  `/f14` w `commands.list` i `commands.run`;
- odpowiedzi mają kształt z Apps-Engine 1.69 (`success:true` w każdej, błędy pól jako `200` z
  `success:false` i `errors`);
- interakcje z serwera (`modal.open` z komendy, `banner.open`, wiadomości efemeryczne) wstrzykuje do
  strumienia `stream-notify-user` tego konta;
- wideorozmowy: emuluje `video-conference.{providers,capabilities,start,join,cancel,info}` i zapisuje
  dokumenty rozmów oraz wiadomości `videoconf` wprost do bazy (`mongosh`). Serwer 9.1.2 nie rozsyła
  zmian wpisanych wprost do bazy, więc emulator sam wysyła `stream-room-messages` i
  `<rid>/videoconf`, jak `VideoConf` na serwerze;
- `POST /f14-control` steruje scenariuszem: opóźnienie, brak odpowiedzi, błąd startu, wygaśnięcie,
  koniec rozmowy, wstrzyknięcie zdarzenia;
- każde żądanie od flutchat i od web trafia do `interactions.jsonl`, bez nagłówków. Dzięki temu
  porównywałem ładunki obu klientów.

Oba klienty (flutchat i web) łączyły się z emulatorem, więc dostawały te same odpowiedzi.

Odtworzenie:

1. Uruchom serwer 9.1.2 i zbuduj flutchat (`flutter build linux --debug`).
2. Uruchom emulator: `python3 emu/emulator.py` (pośrednik na `:3299`).
3. Uruchom flutchat: `RC_ENV=<plik .env serwera> emu/app.sh start alice :93`, potem
   `emu/app.sh login alice`. Skrypt robi własny Xvfb, HOME, `XDG_RUNTIME_DIR` i szynę sesji. Ma też
   atrapę przeglądarki: linki otwierane przez aplikację trafiają do `opened.log`. Bez niej flutchat
   otworzył adres rozmowy w prawdziwej przeglądarce na Xvfb. GIO bierze program z `mimeapps.list` w
   HOME, nie z `PATH`.
4. Web: Chrome z `--remote-debugging-port=9333`, potem `emu/cdp.py 9333 login bob -- nav
   http://127.0.0.1:3299/...`. Token czyta z `.tok-bob` w `F14_TOKDIR`, którego zapisuje `emu/rc.sh`.
   Tokenów nie wypisuje.
5. Sterowanie: `emu/ctl.sh '{"end":"<callId>"}'`, `'{"delay":4}'`, `'{"inject":{...}}'`.

## 2. Znalezione i poprawione

| Commit | Obszar | Krótko |
|---|---|---|
| `df0446b` | UIK-02, `rc_rest` | odpowiedź aplikacji `200` z `success:false` (błędy pól, `errorResponse`) nie jest błędem żądania. Wcześniej błędy pól w ogóle się nie pokazywały, a okno dostawało „Coś poszło nie tak” |
| `aba95fc` | UIK-02 | `view.state` przy wysyłce okna ma też puste bloki jako `{}`, jak w web. Aplikacja widzi wszystkie pola |
| `d099a39` | UIK-01, `rc_ui` | blok `context`: obrazek i teksty w jednym wierszu, jak w web. Wcześniej każdy tekst zajmował pełną szerokość |
| `691b659` | UIK-01, `rc_ui` | `radio_buttons`: okrągłe przyciski opcji w grupie wykluczającej. Wcześniej były to kwadratowe pola wyboru, które dawało się odznaczyć |
| `1fb0afd` | UIK-01 | `plain_text_input` z `multiline` od razu ma sześć wierszy, jak w web |
| `e4f431a` | UIK-04 | przyciski aplikacji `userDropdownAction` w menu konta, bez `rid`, jak w web. Wcześniej ich nie było |
| `ce2dce3` | CALL-01 | wiadomość `t: videoconf` jest zwykłą wiadomością z blokiem rozmowy i przyciskiem „Dołącz”. Wcześniej była linią systemową „rozpoczyna konferencję wideo”, więc bloku rozmowy nie było widać |
| `1078f07` | zespoły, `rc_data` | po zamianie zespołu w kanał w innej sesji pokój się odświeża (`user-converted-to-channel`). Serwer najpierw wysyła `rooms-changed` z nieaktualnym `teamMain=true`, a potem cicho zdejmuje `teamId` |
| `2cf1e24` | zespoły | filtr kanałów zespołu przy 320 px nie ucina „Wszystkie”. 10 goldenów w `test/teams/goldens/kanaly/` |

`ce2dce3` zmienia jedną linię poza zakresem (`lib/src/room/timeline.dart`) i dodaje test w
`test/room/timeline_test.dart`. Bez tej zmiany CALL-01 nie działa wcale: bloku rozmowy nie widać.

## 3. Znalezione, nie poprawione

Różnice z web w UiKit (UIK-01). Widoczne na zrzutach obok web, bez błędu w działaniu:

- `time_picker`, `linear_scale`, `callout` i `conditional` nie są obsługiwane. Web pokazuje wszystkie
  cztery, flutchat pomija blok.
- Datę `datepicker` flutchat pokazuje jako ISO (`2026-12-24`), web jako `24.12.2026`.
- Blok `image` w wiadomości jest większy niż w web (web ogranicza do ok. 120 px wysokości). Bloki
  wiadomości nie mają maksymalnej szerokości (web ok. 365 px).
- Blok `actions` z ponad 5 elementami: web pokazuje „Show more…”, flutchat pokazuje wszystkie.
- Nagłówek okna aplikacji przewija się razem z treścią. W web stoi w miejscu.
- Błąd pola nie znika przy pisaniu. W web tego nie sprawdzałem.

Pozostałe:

- **`roomSideBarAction` nie ma.** Te przyciski żyją w menu pokoju na liście pokoi, czyli w obszarze
  innego agenta.
- **Zmiana uprawnień nie dociera na żywo.** Flutchat nie słucha `permissions-changed` w
  `stream-notify-logged`, a web tak. Po zabraniu roli `user` z `call-management` web od razu chował
  kamerę w rozmowie bezpośredniej. Flutchat chował ją dopiero po ponownym uruchomieniu (wtedy już
  poprawnie, sprawdzone). To dotyczy wszystkich uprawnień i leży poza zakresem
  (`lib/src/permissions`, `rc_realtime`). Do backlogu.
- **Wyszukiwarka pokoi nie znajduje pokoju zarchiwizowanego** (subskrypcja `open:false`). Web znajduje
  go w wyszukiwarce na górze. We flutchat wchodzi się do niego przez Katalog. Obszar listy pokoi, poza
  zakresem.
- „Zamień w kanał” przy 320 px: nie odtworzyłem ucięcia (menu w `info_panel.dart`), bez zmian. Przy
  tekście 200% opcja „Automatyczne dołączanie” w `SelectField` może być ucięta. Poza zakresem.
- Zamiana zespołu w kanał odświeża pokój tylko u członka, który ma ten pokój otwarty. Web ma tę samą
  lukę.

Odrzucone (nie nasze):

- Web 9.1.2 wywraca się („Application Error”, `value.includes` na `undefined`), gdy okno ma
  `checkbox` albo `toggle_switch` bez `initialOptions`. Flutchat to wytrzymuje. Emulator wysyła
  `initialOptions: []`, żeby web dało się porównać.
- Web w 9.1.2 ignoruje `uiInteraction`, którego `triggerId` sam nie utworzył. Dlatego okno z `/f14
  okno` wstrzyknięte do web się nie otwiera. Flutchat je otwiera.

## 4. Tabela sprawdzeń

| Pozycja | Na żywo (jak) | Nie sprawdzone |
|---|---|---|
| UIK-01 bloki w wiadomości | wiadomość z każdym blokiem obok web (zrzuty, porównanie wycinków). Po poprawkach `context`, `radio` i `multiline` zgodne. Różnice w p. 3 | `callout`, `conditional`, `time_picker`, `linear_scale` (nieobsługiwane) |
| UIK-02 okno aplikacji | otwarcie z przycisku i z `/f14 okno`; błędy pól (po `df0446b`); ładunek `viewSubmit` taki jak z web (po `aba95fc`; bez `rid` w oknie, z `rid` w panelu bocznym, tak samo w web); `viewClosed` z `isCleared`; aplikacja wolna 4 s (przyciski wyłączone, potem okno); 8 s (po 5 s „Aplikacja nie odpowiada…”, spóźniona odpowiedź zignorowana); `500` (komunikat, okno zostaje); `modal.update`; dwa okna na stosie (`modal.push`, `modal.close` zamyka tylko wierzchnie, `modal.clear`); Esc zamyka okno | odpowiedź `errorResponse` na żywo (jest test w `rc_rest`); zmiana pokoju i zamknięcie konta w trakcie czekania; 320 px i tekst 200% na żywo (Xvfb nie skaluje tekstu; są testy widżetów i goldeny UiKit); klawiatura poza Esc |
| UIK-03 panel boczny i baner | `contextual_bar.open`, `.update`, wysyłka (z `rid`), `.close`; `banner.open` i `.close`; wiadomość efemeryczna z blokami i przycisk w niej otwiera okno | |
| UIK-04 przyciski akcji | menu pokoju pokazuje „F14 pokój” i „F14 tylko kanały publiczne”, a ukrywa przyciski z filtrem ról i rodzaju pokoju (dla alice z rolą `user`); `messageBoxAction` wysyła `payload.message`; `messageAction` wysyła `mid` | `userDropdownAction` po przebudowie (testy widżetu i ładunku są); porównanie ładunków `roomAction` i `messageAction` z web; `roomSideBarAction` (brak) |
| CALL-01 | rozmowa grupowa: start we flutchat, wiadomość z blokiem pojawia się na żywo u obu, bob dołącza z web, a blok we flutchat dokłada uczestnika na żywo; koniec zmienia blok na „Rozmowa zakończona”. Rozmowa bezpośrednia: flutchat dzwoni, web dostaje połączenie przychodzące; brak odpowiedzi (flutchat anuluje po ~30 s, blok „Zadzwoń ponownie”); odrzucenie w web (flutchat kończy w ~4 s); anulowanie przez dzwoniącego (dzwonek w web znika); połączenie z web do flutchat (okno „Odbierz/Odrzuć”, odebranie, obie strony w rozmowie). Adres rozmowy otwiera się przez systemową obsługę http (atrapa `xdg-open` dostała adres `http://…/f14-call/…`). Pokój bez uprawnienia: po zabraniu `call-management` roli `user` kamery nie ma w rozmowie bezpośredniej, a w kanale, gdzie alice jest właścicielką, jest (po ponownym uruchomieniu, patrz p. 3) | adres inny niż http/https na żywo (emulator go nie podaje; test `javascript:` w `video_conf_cubit_test.dart`) |
| ADM-07 | jako administrator serwera 3200: pokój zarchiwizowany przez REST, otwarty z Katalogu (pole pisania „Ten pokój jest zarchiwizowany”, kamera nieaktywna); „Przywróć z archiwum” w menu panelu informacji, potwierdzenie; serwer ma `archived=false`, pole pisania wraca, pokój wraca na listę, komunikat systemowy | wyszukiwarka nie znajduje pokoju zarchiwizowanego (p. 3) |
| ADM-06 | jako administrator: `/ban @bob` i `/unban @bob` w tym pokoju; komunikaty „wyklucza” i „cofa wykluczenie” w historii, a subskrypcja boba znika po wykluczeniu (zachowanie serwera) | |
| Zespoły (p. 5) | `teams_live_test.dart` (tag `live`) na 3200: zamiana w kanał z innej sesji i zamiana z powrotem | sprawdzenie na Xvfb |

## 5. Testy

- `tool/check.sh --golden`: wszystkie kroki OK (format, analyze, testy 7 pakietów).
- `tool/check.sh --live` z `RC_URL=http://127.0.0.1:3200` i hasłami z pliku `.env` serwera (nie
  wypisywane): wszystkie kroki OK.
- Nowe testy: `apps_api_test.dart` (2), `uikit_views_test.dart` (stan z pustymi blokami, przycisk z menu
  konta), `rc_uikit_blocks` (context, radio, multiline), `room_list_top_bar_test.dart` (2),
  `app_actions_test.dart`, `timeline_test.dart` (rozmowa wideo), `sync_test.dart` i
  `teams_live_test.dart`, `team_layout_test.dart` z goldenami. Każdy z nich bez swojej poprawki nie
  przechodził.

## 6. Ślady na serwerze 3200

- Kanały `f14-uikit` (alice, bob, carol) i `f14-archiwum` (administrator, alice, bob), z wiadomościami
  testowymi i rozmowami.
- Zainstalowana, wyłączona aplikacja `flutchat-test`.
- Web i flutchat wygenerowały klucze E2EE dla boba i dla administratora (baner „zapisz hasło
  szyfrowania”).
- Uprawnienie `call-management` było przez kilka minut bez roli `user`. Przywróciłem
  `admin, owner, moderator, user`, sprawdzone przez `permissions.listAll`.

## 7. Czego nie zrobiłem

- Nie sprawdziłem na żywo przypadków brzegowych UIK-02: zmiany pokoju i zamknięcia konta w trakcie
  czekania na aplikację, 320 px, tekstu 200% i obsługi klawiaturą poza Esc.
- Nie porównałem z web ładunków `roomAction` i `messageAction` i nie sprawdziłem na żywo
  `userDropdownAction` po przebudowie.
- Nie dodałem `time_picker`, `linear_scale`, `callout`, `conditional` ani formatu daty jak w web. To
  nowe funkcje, nie błędy, więc zostawiam je do backlogu.
- Nie sprawdzałem prawdziwej aplikacji Apps-Engine, bo serwer bez licencji jej nie włącza (p. 1).
