# f13-przeglad-zespoly: niezależny przegląd zespołów, zaproszeń i napraw NAP

Gałąź `pc2/f13-przeglad-zespoly`. Raportom `f11-zespoly.md` i `f12-naprawy.md` nie ufałem. Sprawdzałem
kod, źródła Rocket.Chat 9.1.2 i jednorazowy serwer 9.1.2 (`http://127.0.0.1:3200`; `localhost` rozwiązuje
się na IPv6, a serwer słucha tylko na 127.0.0.1, więc aplikacja z `localhost:3200` pokazywała „Brak
połączenia”). Na serwerze zakładałem tylko własne konta i pokoje. Ustawień globalnych serwera nie
zmieniałem. Kontenerów i serwerów 3000/3100 nie ruszałem.

Każdy błąd ma test, który bez poprawki nie przechodził (sprawdzone na kodzie sprzed poprawki), i osobny
commit.

## Poprawione

| Commit | Obszar | Krótko |
|---|---|---|
| `9db736b` | zespoły | moderator może usunąć członka z zespołu (wcześniej 403 i nic się nie działo) |
| `95ed583` | zespoły | przy zamianie zespołu w kanał można usunąć kanały, w których jestem ostatnim właścicielem |
| `d83e406` | RL-15 / powiadomienia | bez powiadomień z treścią pokoju, zanim zaproszenie zostanie przyjęte |
| `409d7c4` | NAP-05 / `RcModal` | pasek przewijania i linia pod nagłówkiem reagują tylko na przewijanie samego okna |
| `d084a68` | podgląd kanału | nazwa zespołu w nagłówku podglądu kanału, jak w zwykłym pokoju |

### `9db736b` Moderator usuwa członka zespołu

**Objaw (na żywo, f13mod).** „Usuń z zespołu” w panelu członków zespołu nic nie robiło. Pojawiał się
tylko błąd uprawnień.

**Przyczyna.** `removeTeamMember` (`lib/src/teams/team_actions.dart`) najpierw pobiera
`teams.listRoomsOfUser` dla usuwanej osoby, żeby kreator pozwolił też wyrzucić ją z kanałów. W 9.1.2 to
wywołanie dla cudzego konta wymaga `view-all-team-channels` (domyślnie admin i owner). Sam
`teams.removeMember` wymaga tylko `edit-team-member`, które moderator ma. 403 z pierwszego kroku
przerywał całą akcję.

**Poprawka.** `RcForbiddenException` przy pobieraniu kanałów daje pustą listę, więc od razu pojawia się
potwierdzenie usunięcia z samego zespołu. Web w tej sytuacji też pokazuje samo potwierdzenie.

**Test.** `test/teams/team_management_test.dart`: „moderator bez wglądu w kanały osoby: od razu
potwierdzenie”.

**Na żywo.** f13mod usunął f13czlon. Serwer potwierdza, że f13czlon nie jest już w zespole.

### `95ed583` Zamiana w kanał a kanały, w których jestem ostatnim właścicielem

**Przyczyna.** Kreator `team_rooms_wizard.dart` blokował wybór kanałów, w których użytkownik jest
ostatnim właścicielem, także przy zamianie zespołu w kanał. Ta blokada ma sens przy opuszczaniu zespołu
(serwer odmawia wyjścia ostatniemu właścicielowi). Przy zamianie kanały są usuwane (`eraseRoom`), a
serwer sprawdza wtedy tylko uprawnienia, nie ostatniego właściciela. Właściciel nie mógł więc usunąć
własnych kanałów przy zamianie, choć serwer na to pozwala.

**Poprawka.** `lastOwnerWarning` jest opcjonalne. `convertTeamToChannel` podaje `null` i blokada nie
działa. Opuszczanie zespołu działa jak dotąd.

**Decyzja.** Web 9.1.2 ma tę samą blokadę przy zamianie. Świadomie odchodzimy od niego, bo serwer
operację przyjmuje, a blokada nie chroni przed niczym.

**Test.** „zamiana w kanał: kanał, w którym jestem ostatnim właścicielem”.

**Na żywo.** Przy 320 px f13wlasc zamienił f13-priv w kanał i usunął przy tym własną grupę
f13-z-klawiatury. Serwer potwierdza, że grupa zniknęła.

### `d83e406` Zaproszenia: bez powiadomień przed przyjęciem

**Przyczyna.** Serwer nie filtruje powiadomień (push ani strumień `notification`) dla subskrypcji
`INVITED`. `decideNotification` pokazywało więc nadawcę i treść wiadomości z pokoju, do którego
użytkownik jeszcze nie należy. Ekran zaproszenia celowo tej treści nie pokazuje.

**Poprawka** (`lib/src/notifications/notification_decision.dart`, poza zakresem plików, minimalna
zmiana): nowy powód `NotificationSkip.invite` dla subskrypcji z `isInvite`. Licznik i plakietka na liście
działają dalej.

**Test.** `test/notifications/notification_decision_test.dart`: wiersz „zaproszenie przed przyjęciem:
bez treści pokoju”.

**Na żywo.** Nie dało się tego zaobserwować: na Xvfb nie ma demona powiadomień. Widziałem tylko, że
plakietka rośnie przy nowej wzmiance.

### `409d7c4` `RcModal`: pasek i linia od przewijania samego okna

**Przyczyna.** Po NAP-05 nagłówek siedzi w obszarze przewijania, a linia pod nim i pasek zależą od
`ScrollMetricsNotification` i `ScrollNotification`. Słuchacze łapali też powiadomienia z list
zagnieżdżonych w treści (np. lista w oknie wyboru). Przewinięcie takiej listy przestawiało pasek i
gasiło albo zapalało linię okna.

**Poprawka.** Oba słuchacze reagują tylko na `depth == 0`.

**Testy** (`packages/rc_ui/test/components/rc_modal_test.dart`): „przewinięcie listy w treści nie zmienia
paska ani linii” i „lista w treści na końcu: linia zostaje, gdy okno ma więcej”.

### `d084a68` Podgląd kanału zespołu: nazwa zespołu w nagłówku

**Objaw (na żywo, f13obcy).** Kanał zespołu otwarty z katalogu przez osobę spoza pokoju miał nagłówek
bez nazwy zespołu. Po dołączeniu ta sama nazwa się pojawiała.

**Poprawka.** `room_preview_view.dart` przekazuje do `RcRoomHeader` `TeamParentLink` dla kanałów z
`teamId` (bez głównego pokoju zespołu), tak jak widok pokoju.

**Test.** `test/room_create/room_preview_view_test.dart`: „kanał zespołu publicznego: nazwa zespołu w
nagłówku”.

**Na żywo po poprawce.** f13obcy otworzył z katalogu f13-pub2-kanal. Nagłówek pokazuje „f13-pub2”.

## Znalezione, nienaprawione (z powodem)

- **Zamiana zespołu w kanał: inni członkowie zostają z nieaktualnym stanem.** Serwer w
  `teams.convertToChannel` robi `Rooms.unsetTeamId` (updateMany) bez powiadomienia o zmianie pokoju.
  Jedynym sygnałem jest wiadomość systemowa `user-converted-to-channel`. U moderatora lista, nagłówek i
  akcja „kanały” zostają po staremu do ponownego pobrania pokoju. Poprawka wymaga reakcji na tę wiadomość
  w `rc_data` (poza zakresem plików i w obszarze innych agentów). Web 9.1.2 ma to samo ograniczenie.
  Propozycja do backlogu.
- **Panel członków bez odświeżania na żywo** (`room_info/room_members_cubit.dart`). Usunięty członek
  zostaje na liście do ponownego otwarcia. Problem ogólny, poza zakresem, pokrewny NAP-19.
- **Przy 320 px filtr w panelu kanałów skrócony do „Wszys…”.** Mała usterka.
  `team_channels_panel.dart` leży w `room/panels`, poza zakresem.
- **„Zamień w kanał” w menu zespołu lekko ucięte przy krawędzi menu.** Kosmetyka, nie ruszałem.
- **Podgląd pokoju nie ma akcji w nagłówku** (web pokazuje toolbox: informacje, członkowie). Do
  backlogu.
- **„Dodaj istniejące” u moderatora pokazuje pustą listę kandydatów.** To zachowanie serwera:
  `rooms.autocomplete.adminRooms` / `availableForTeams` zwraca pokoje, w których użytkownik jest
  właścicielem. Web ma to samo.
- **Dodanie albo usunięcie prywatnej grupy z zespołu nie daje wiadomości systemowej.** To zachowanie
  serwera. Aplikacja odświeża się przez zmianę `teamId` w subskrypcji (sprawdzone na żywo).
- **NAP-05: przycisk zamknięcia `RcModal` leży nad przewiniętą treścią.** Np. ikona kosza w oknie plików
  może wejść pod przycisk. Ryzyko kosmetyczne, nienaprawione.
- **NAP-01: duża grupa zmian dekodowana na wątku UI.** Szczegóły niżej. Zmierzony koszt jest mały.
  Nienaprawione.
- **Akceptacja zaproszenia na serwerze bez federacji daje ogólny „Serwer odrzucił żądanie.”.** 9.1.2
  tworzy `INVITED` tylko przez federację, a `rooms.invite` na pokoju bez federacji zwraca 400 „Room not
  found or not federated”. Bez serwera z federacją nie da się sprawdzić prawdziwej ścieżki. Lepszy tekst
  błędu można dodać, gdy będzie taki serwer.
- **Szybkie pisanie przez xdotool (15–20 ms na znak) gubiło litery w polach logowania.** Prawdopodobnie
  to NAP-07 (osobna pozycja), poza zakresem. W testach używałem 80 ms.

## Odrzucone podejrzenia

- **„Usunięcie zespołu z wybranymi kanałami zostawia sieroty”.** Nie: serwer usunął zespół i wybrany
  kanał. Obie instancje (właściciel i moderator) zaktualizowały listę.
- **„Ostatni właściciel może opuścić zespół”.** Nie: kreator wyłącza pokoje ostatniego właściciela jak
  web. Odmowa serwera (`last-owner-can-not-be-removed`) jest pokazana po polsku: „Jesteś ostatnim
  właścicielem zespołu…”.
- **„autoJoin nie działa dla nowego członka”.** Działa: właściciel włączył autoJoin w menu wiersza
  (serwer: `teamDefault: true`), a f13obcy po dołączeniu do zespołu publicznego dostał kanał.
- **„Utrata sieci w trakcie usuwania kanału z zespołu psuje stan na stałe”.** Nie: przy odciętej
  odpowiedzi (serwer wykonał operację) aplikacja pokazała „Brak połączenia z serwerem…” i chwilowo starą
  listę. Po powrocie sieci panel sam się poprawił: przyszła wiadomość systemowa i zmiana `teamId`
  pokoju.
- **NAP-03 „odrzuca poprawne logowania”.** Nie: szczegóły niżej.

## Role i widoczność (na żywo, 127.0.0.1:3200)

Konta (utworzone przez API admina): f13wlasc (właściciel), f13mod (moderator zespołu), f13czlon
(członek), f13obcy (spoza zespołu), f13nowy. Zespoły: f13-pub (publiczny) i f13-priv (prywatny), w każdym
kanał publiczny i grupa prywatna. Do tego pokoje luzem f13-luzem i f13-luzem-grupa.

| Rola | Co widzi | Co może | Odmowa serwera |
|---|---|---|---|
| spoza (f13obcy) | w katalogu „Zespoły” tylko zespół publiczny; podgląd bez akcji w nagłówku, po `d084a68` z nazwą zespołu | dołączyć do zespołu publicznego i jego kanałów publicznych | — |
| członek (f13obcy po dołączeniu, f13czlon) | w panelu kanałów tylko kanały publiczne i swoje; bez menu i przycisków zarządzania | opuścić zespół (z wyborem kanałów) | — |
| moderator (f13mod) | menu wiersza: autoJoin, „Usuń z zespołu”; bez „Usuń kanał” (brak `delete-p` w kanale); „Dodaj istniejące” bez kandydatów | usuwać kanały z zespołu, usuwać członków (po `9db736b`) | `teams.listRoomsOfUser` dla cudzego konta: 403 (obsłużone) |
| właściciel (f13wlasc) | pełne menu zespołu i kanałów | zamiana w obie strony, przeniesienie kanału, usuwanie kanałów i zespołu | jako ostatni właściciel: odmowa opuszczenia (po polsku) |

Uprawnienia sprawdziłem w źródłach 9.1.2 (domyślne role). Wszystkie są liczone w głównym pokoju zespołu.
Moderator ma add-team-member, create-team-channel/group, delete-team-channel/group, edit-team-channel,
edit-team-member, move-room-to-team, remove-team-channel i remove-user. Tylko właściciel i admin mają
convert-team, delete-team, edit-team i view-all-team-channels. Reguły w `lib/src/permissions/team_rules.dart`
się z tym zgadzają.

## Operacje end-to-end (dwie instancje naraz)

| Operacja | Kto | Druga instancja | Wynik |
|---|---|---|---|
| usunięcie członka | f13mod | — | błąd 403 → `9db736b`, potem OK, serwer zgodny |
| opuszczenie z kanałem | f13obcy | — | lista i serwer zgodne |
| opuszczenie, ostatni właściciel | f13wlasc | — | blokada w kreatorze + polska odmowa serwera |
| usunięcie kanału z zespołu | f13mod | otwarty panel właściciela | panel właściciela odświeżony na żywo, nagłówek grupy stracił nazwę zespołu |
| dodanie istniejącego kanału | f13wlasc | otwarty nagłówek u moderatora | nagłówek moderatora dostał nazwę zespołu na żywo |
| usunięcie kanału | f13wlasc | moderator miał kanał otwarty | lista moderatora zaktualizowana; otwarty pokój: „Nie znaleziono pokoju” |
| zamiana zespół → kanał | f13wlasc | moderator | u właściciela OK; u moderatora stan nieaktualny (opis wyżej, nienaprawione) |
| zamiana kanał → zespół | f13wlasc | moderator | obie zgodne |
| przeniesienie kanału do zespołu | f13wlasc (f13-luzem → f13-priv) | moderator | oba nagłówki zaktualizowane |
| usunięcie zespołu z wybranym kanałem | f13wlasc | moderator | obie zaktualizowane; serwer: oba pokoje usunięte |
| autoJoin z nowym członkiem | f13wlasc włącza, f13obcy dołącza | — | kanał dołączony automatycznie |
| zerwana sieć w trakcie | f13mod przez proxy (odpowiedź odcięta) | — | błąd sieci, po powrocie sieci stan sam się poprawił |

## RL-15: zaproszenie `INVITED` wpisane w bazę

W bazie jednorazowego serwera (mongosh w kontenerze) ustawiłem subskrypcji f13obcy w f13-zaproszenie
`status: INVITED`, `inviter` = f13wlasc, `unread: 1`, `userMentions: 1` i nowe `_updatedAt`. Wyniki:

- lista: ikona koperty i plakietka;
- ekran „Zaproszenie do rozmowy” z zapraszającym, bez historii wiadomości;
- nowa wzmianka podniosła plakietkę do 2;
- „Przyjmij” → „Serwer odrzucił żądanie.” (400 bez federacji, patrz wyżej);
- przejście w zwykły pokój: `$unset status/inviter` w bazie i zmiana subskrypcji wywołana z API
  (`groups.addModerator` przez właściciela) → zdarzenie subskrypcji → zwykły pokój z historią, bez
  ponownego logowania;
- powiadomienia: błąd znaleziony w kodzie i poprawiony (`d83e406`), na żywo niezaobserwowane.

Subskrypcję przywróciłem do stanu zwykłego (bez `status` i `inviter`).

## TEAM-06 „Moje zespoły”

U nas są: grupa „Zespoły” na liście pokoi, zakładka „Zespoły” w katalogu i panel kanałów zespołu. Web
9.1.2 ma dodatkowo:

- w rozszerzonej nawigacji boczny panel dla każdego zespołu (`SidePanelTeams`,
  `useChannelsChildrenList`): główny pokój i moje pokoje zespołu, z filtrem nieprzeczytanych;
- nazwę zespołu przy pokojach na liście (`useParentTeamData`, `users.listTeams`).

Oba braki dotyczą listy pokoi, którą równolegle zmienia inny agent, więc ich nie robiłem. Proponuję
osobną pozycję w backlogu. Brak nazwy zespołu w podglądzie kanału był w moim zakresie i jest naprawiony
(`d084a68`).

## NAP-01…NAP-06: przegląd

- **NAP-01** (zmiany przy stronicowaniu `chat.syncMessages`): poprawne.
  - Koszt zmierzony na desktopie w trybie JIT: 5000 wiadomości (3,6 MB) to dekodowanie i parsowanie ok.
    40 ms w jednym bloku; 20 000 wiadomości to ok. 165 ms. To jednorazowe przycięcie, a nie blokada.
    Zdarza się rzadko (zmiana nazwy użytkownika, masowe usunięcie).
  - Ryzyka: tryb `lastUpdate` nie ma limitu wielkości; ścieżka usunięć pobiera też zmiany i je odrzuca;
    na web XHR ma całkowity limit 45 s (łagodzi go gzip).
  - Możliwe usprawnienie: dekodowanie w isolate albo ograniczenie `fromTs`. Nienaprawione.
- **NAP-02** (E2EE, zamknięcie w trakcie startu): bez uwag.
- **NAP-03** (sprawdzenie usługi konta po logowaniu zewnętrznym): poprawnych logowań nie odrzuca.
  - `isOAuthUser` jest prawdziwe dla każdego klucza `services` poza
    emailCode/email2fa/totp/resume/password/passwordHistory/cloud/email. Przechodzą więc konta scalone,
    własny OAuth, CAS i Apple.
  - LDAP nie loguje przez okno zewnętrzne.
  - 2FA jest sprawdzane po kodzie.
  - Błąd `me` przepuszcza logowanie (fail-open).
  - SAML to kod EE; lokalnie go nie sprawdzałem.
- **NAP-04** (pola własne przy rejestracji): nie przeglądałem dogłębnie.
- **NAP-05** (`RcModal`, tytuł w obszarze przewijania): układ sprawdziłem we wszystkich użyciach w
  aplikacji. Klawiaturę obsługuje `viewInsets`. Znaleziony i poprawiony błąd z zagnieżdżonymi listami
  (`409d7c4`). Ryzyko z przyciskiem zamknięcia opisane wyżej.
- **NAP-06** (realtime przy opóźnieniu 5 s): bez uwag. Drobiazg: pomiar RTT obejmuje czas przetwarzania
  na serwerze.

## Tabela: co potwierdzone na żywo

| Pozycja | Na żywo | Konto | Czego nie sprawdzono |
|---|---|---|---|
| TEAM-01 rozpoznanie zespołu, ikona | tak | f13wlasc, f13mod, f13obcy | — |
| TEAM-02 kanały, dołącz, autoJoin | tak | f13wlasc (autoJoin), f13obcy (dołączenie, autoJoin), f13mod (panel) | — |
| TEAM-03 członkowie | tak | f13mod (usuwanie po `9db736b`) | odświeżanie panelu członków na żywo (brak, poza zakresem) |
| TEAM-04 tworzenie | tak | f13wlasc (grupa w zespole z klawiatury przy 320 px) | — |
| TEAM-05 zamiana, usunięcie zespołu | tak | f13wlasc + f13mod | stan u innych po zamianie zespół → kanał nieaktualny (nienaprawione) |
| TEAM-06 moje zespoły | częściowo | f13obcy (katalog, podgląd) | panel boczny zespołu i nazwa zespołu na liście pokoi (niezrobione, lista u innego agenta) |
| RL-15 zaproszenia | tak (stan wpisany w bazę) | f13obcy | prawdziwe przyjęcie (wymaga federacji); powiadomienie (brak demona na Xvfb) |
| NAP-01 | nie | — | test na żywo w `check.sh --live`; pomiar wydajności lokalnie, bez serwera |
| NAP-02 | nie | — | tylko przegląd kodu i testy |
| NAP-03 | nie | — | tylko przegląd kodu i źródeł serwera (SAML/EE poza) |
| NAP-04 | nie | — | nieprzeglądane dogłębnie |
| NAP-05 | częściowo | f13wlasc (okna kreatora i tworzenia przy 320 px) | tekst 200% tylko w testach widżetów |
| NAP-06 | nie | — | tylko przegląd kodu |

## Dostępność: 320 px, tekst 200%, klawiatura, czytnik

- **320 px (na żywo, f13wlasc).** Menu zespołu, panel kanałów i kreatory mieszczą się. Wyjątek: skrócony
  filtr („Wszys…”) i lekko ucięte „Zamień w kanał”.
- **Klawiatura.** Tab ×4 i Enter na „Utwórz nowy” otwierają pełnoekranowe okno tworzenia z fokusem na
  nazwie. Enter tworzy grupę w zespole. Menu informacji działa z klawiatury.
- **Tekst 200%.** Na Xvfb nie udało się go wymusić: `GDK_DPI_SCALE=2` i keyfile GSettings z
  `text-scaling-factor=2.0` nie skalują tekstu Fluttera. Pokrywają go tylko testy widżetów (istniejące
  dla panelu kanałów i kreatorów, plus nowe testy `RcModal`).
- **Czytnik ekranu.** Sprawdzane tylko przez etykiety semantyczne w testach. Test do `95ed583` sprawdza,
  że etykieta ostatniego właściciela znika przy zamianie. Prawdziwego czytnika na Linuksie nie
  uruchamiałem.

## Wyniki testów

- `tool/check.sh --golden` po ostatnim commicie kodu: **OK, wszystkie kroki**: pub get, format,
  analyze, testy flutchat, rc_core, rc_data, rc_e2ee, rc_realtime, rc_rest, rc_ui.
- `tool/check.sh --live` z `RC_URL` = jednorazowy serwer (`RC_TEST_PASSWORD` z jego konfiguracji):
  **OK, wszystkie kroki**. Testy `live-e2e` same się pominęły (bez `RC_E2E_URL`).
- Testy cząstkowe w trakcie pracy: `test/teams/` 57, `test/room_create/` 77, `test/notifications/` 154,
  `rc_modal_test` 19. Wszystkie przechodzą.

## Jak testowałem na żywo

Pomocnicze skrypty trzymałem poza repo, w katalogu tymczasowym:
- klient REST w Pythonie: hasła czytane ze zmiennych pliku `.env` serwera, tokeny w pliku z prawami
  600;
- start instancji: każda na własnym Xvfb, z `dbus-run-session --config-file=test/helpers/linux_session_bus.conf`,
  własnym `HOME` i `XDG_RUNTIME_DIR` oraz Skia (`enable-impeller=false`);
- logowanie przez xdotool: hasło wpisywane prosto z `.env`, nigdy nie wypisywane;
- proxy TCP do symulowania odciętej odpowiedzi i odmowy połączenia;
- zrzuty ekranu w `build/` (ignorowany przez git).

Instancje, Xvfb i proxy zamykałem po każdej próbie, po PID. Na koniec sprawdziłem, że żaden z moich
procesów nie został.

**Incydent.** Przy pierwszym logowaniu kliknięcie trafiło obok pola, przez co hasło testowe wpisało się
w pole adresu serwera i było widoczne na dwóch zrzutach. Oba zrzuty usunąłem od razu. Nie trafiły do repo
ani do logów. Logowanie rozdzieliłem potem na dwa kroki, każdy sprawdzany zrzutem, zanim wpisuję hasło.
Hasło dotyczy tylko kont testowych jednorazowego serwera. Jeśli ten serwer ma żyć dłużej, warto je
zmienić.

## Dane testowe na serwerze 3200

Zostawiłem je, bo to serwer jednorazowy:
- konta f13wlasc, f13mod, f13czlon, f13obcy, f13nowy;
- pokoje f13-priv-kanal i f13-priv-grupa (odłączone od zespołu), f13-luzem-grupa, f13-zaproszenie;
- zespół f13-pub2 z kanałem f13-pub2-kanal.

Zespoły f13-pub i f13-priv usunąłem w ramach testów (usunięcie i zamiana). Ustawienia serwera bez zmian.

## Czego nie zrobiono

- Odświeżanie stanu innych członków po zamianie zespołu w kanał (`rc_data`, poza zakresem).
- Panel boczny zespołu i nazwa zespołu na liście pokoi (TEAM-06, obszar listy pokoi).
- Odświeżanie panelu członków na żywo.
- Akcje w nagłówku podglądu.
- Dekodowanie dużych grup zmian poza wątkiem UI (NAP-01).
- Przycisk zamknięcia `RcModal` nad treścią.
- Skrócony filtr przy 320 px.
- Dogłębny przegląd NAP-04.
- Prawdziwy czytnik ekranu i tekst 200% na żywo.
- Prawdziwe zaproszenie z federacji.
- Porównanie z oryginalnym klientem web opiera się głównie na jego źródłach 9.1.2, nie na
  przeklikaniu uruchomionego klienta dla każdej roli.
