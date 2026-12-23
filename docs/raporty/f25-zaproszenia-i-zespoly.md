# f25: zaproszenia, zespoły, wersje serwera i odnośniki (RL-15, TEAM-06, NAP-18, KS-12, SYS-04)

Gałąź `pc2/f25-zaproszenia-i-zespoly`. Próby na żywo: aplikacja Linux (debug) na własnym Xvfb,
z magistralą sesji z `test/helpers/linux_session_bus.conf`, na serwerze jednorazowym (port 3200).
Narzędzie do uruchamiania: `docs/raporty/f20-proby-na-zywo/app.sh`. Do prób powstały jednorazowe
konta `f25a`/`f25b`, pokoje `f25-zaproszenie`, `f25-zaproszenie2` i `f25-edycja` oraz zespół
`f25-zespol` z kanałem `f25-zespol-kanal`. Po próbach zostały usunięte (w bazie nie ma już
pokoi, subskrypcji, zespołów ani kont `f25*`). Zrzuty nie trafiły do repozytorium.
Wzorcem był klient web 9.1.2: kod z obrazu serwera (source mapy w `app.js` i paczka klienta).

## Pozycje

| Pozycja | Zrobione | Na żywo | Testy |
|---|---|---|---|
| **NAP-18** panel edycji wraca sam | `RoomPage` pamięta, czy żądany panel był dostępny (`_availablePanel`). Gdy panel przestaje być dostępny (utrata roli), zamyka go po klatce (`_closePanel`, adres bez panelu). Po odzyskaniu roli panel się nie otwiera, bo adres już go nie ma. | Tak. Panel „Edytuj pokój” otwarty jako właściciel f25-edycja. Po `groups.removeOwner` panel się zamknął. Po `groups.addOwner` się nie otworzył (w osi widać nadanie, odebranie i ponowne nadanie roli). | „edycja: utrata roli zamyka panel, powrót roli go nie otwiera” (`test/room_info/room_panels_flow_test.dart`). Bez poprawki pada. |
| **RL-15** grupa zaproszeń | `RoomSectionKind.invites`: pokoje z `status: INVITED` zawsze na górze listy, nad ulubionymi. Grupy nie ma w `sectionsOrder` (preferencja serwera jej nie przestawia). Nieznany status pokoju (np. `COS_NOWEGO`) trafia do grupy według rodzaju pokoju. Nagłówek „Zaproszenia” / „Invites”. | Tak. Grupa „Zaproszenia” na górze z ikoną koperty i plakietką 1. | `room_list_order_test.dart` (zaproszenia na górze, nieznany status), `room_list_pane_test.dart` (nagłówek pierwszy). |
| **RL-15** ekran zaproszenia | Istniał od f11 (`lib/src/room_create/room_invite_view.dart`): kto zaprasza, „Przyjmij”, „Odrzuć” z potwierdzeniem, `rooms.invite` z `action: accept/reject`, bez pobierania historii i bez pola wiadomości. Bez zmian, sprawdzony. | Tak. Ekran zaproszenia „F25B @f25b” z Odrzuć/Przyjmij. Wiadomość wysłana do pokoju przed zaproszeniem się nie pokazała (historia nie jest pobierana). | Dotychczasowe testy f11. |
| **RL-15** przekazanie wiadomości | Okno przekazania nie pokazuje pokoi z nieprzyjętym zaproszeniem. Inaczej dałoby się do nich pisać przed przyjęciem. | Nie. | Test w `test/message_lists/message_dialogs_test.dart`. Bez poprawki pada. |
| **RL-15** powiadomienie | `NotificationCenter` porównuje kolejne listy pokoi. Nowe przejście pokoju w `INVITED` daje powiadomienie „{kto} zaprasza do rozmowy”, przy ukrytej treści bez nazwy osoby. Bez odpowiedzi z powiadomienia. Po przyjęciu zaproszenia (także na innym urządzeniu, ze strumienia) pokazane powiadomienie znika. | Częściowo. Nowe zaproszenie w trakcie pracy (status ustawiony w bazie serwera jednorazowego i zdarzenie subskrypcji): baner w aplikacji „F25B zaprasza do rozmowy” i drugie zaproszenie w grupie. Powiadomienia systemowego na Xvfb nie sprawdzałem. | Grupa „zaproszenie do pokoju (RL-15)” w `test/notifications/notification_center_test.dart`. |
| **TEAM-06** moje zespoły | `TeamsApi.myTeams` (`teams.list`) i `TeamSummary` (kanały z `rooms`, osoby z `numberOfUsers`). W katalogu 4. zakładka „Moje zespoły” obok Kanałów, Osób i Zespołów: wejście do zespołu, liczba kanałów i osób, data, pusty stan „Nie należysz do żadnego zespołu.”, błąd jak w innych zakładkach. Szukanie i sortowanie lokalnie (wszystkie strony, do 1000 zespołów). | Częściowo. Zakładka w aplikacji nie była klikana. `teams.list` sprawdzone testem na żywo (3000 i 3200). | `packages/rc_rest/test/teams_api_test.dart`, `teams_live_test.dart` („moje zespoły (teams.list)…”), `test/catalog/catalog_cubit_test.dart`, `catalog_page_test.dart`. Goldeny `test/room_create/goldens/tworzenie/*` odświeżone (nowa zakładka) i obejrzane. |
| **KS-12** ostrzeżenie o wersji | Lista wersji tylko z podpisanego JWT w `/api/info` (bez chmury), jak wcześniej. Nowe: komunikaty filtrowane po `roles` z listy i rolach zalogowanego (zwykły użytkownik nie widzi tekstu dla administratora), podstawianie `params` (np. `{minimumSupportedVersion}`), zamknięcie ukrywa ostrzeżenie na dobę dla pary serwer i stan (`SettingsStore`, klucz `ostrzezenie_wersji.<serwer>`), sprawdzanie raz na dobę w trakcie pracy. Ostrzeżenie nie blokuje pracy. | Nie. Serwer 9.1.2 jest wspierany do 2027-06-30, więc ostrzeżenia nie ma czego pokazać. Nie zmieniałem jego ustawień. | `test/server_support/supported_versions_test.dart`, `server_support_banner_test.dart` (role, przerwa na dobę, ponowne sprawdzenie po 25 h), `test/storage/settings_store_test.dart`. |
| **SYS-04** odnośniki | Sprawdzone `rocketchat://` i `https://go.rocket.chat/` dla `auth`, `room`, `invite`, `conference`. Uzupełnione przy kilku kontach na zimnym starcie: link do serwera konta, które dopiero się otwiera w tle, czeka na nie (nie pyta o dodanie konta). Link do konta z odrzuconym tokenem przełącza na nie z komunikatem o ponownym logowaniu. Serwery wszystkich zapisanych kont są znane (bez pytania o „nieznany serwer”). | Nie (tylko testy). | Grupa „zimny start z kilkoma kontami” w `test/links/system_links_test.dart`. Oba testy bez poprawki padają. |

### SYS-04: co już było i zostało sprawdzone

- Link do innego serwera: pytanie o dodanie konta obok obecnego. Link do serwera jednego z kont:
  pokój na tym koncie (KS-06).
- Pokój, do którego użytkownik nie należy: publiczny znajduje `spotlight` i otwiera ekran pokoju.
  Niewidoczny dostaje komunikat jak `RoomNotFound` oryginału.
- Zimny start: link czeka na odczyt sesji.
- `auth`: okno z adresem serwera i zgodą użytkownika przed logowaniem tokenem. Token nie trafia do
  dziennika (logowany jest tylko typ błędu). Gdy serwer nie odpowiada, token jest zapominany.
- `invite`: ekran zaproszenia bez drugiego pytania. `conference`: przeglądarka, błąd z komunikatem.

## Decyzje

- **Osobna grupa zaproszeń.** Web 9.1.2 nie ma osobnej grupy: zaproszenie ma `unread: 1`, więc
  trafia do „Nieprzeczytane” z ikoną koperty i podpisem „Zaproszono {data}”. Zlecenie każe
  pokazać zaproszenia na górze listy, więc grupa jest stała i pierwsza, bez względu na układ
  grup z preferencji. Podpis z datą wymaga zmian w `rc_ui` (zakres innego agenta), więc go nie
  ma.
- **Powiadomienie o zaproszeniu w kliencie.** Serwer nie wysyła powiadomienia o zaproszeniu
  (status `INVITED` daje tylko federacja Matrix, `FederationMatrix.handleInvite`). Aplikacja
  powiadamia o przejściu w `INVITED` widocznym w strumieniu. Nie powiadamia o pierwszej liście
  po starcie ani o pierwszej synchronizacji świeżego konta, żeby nie zasypać użytkownika starymi
  zaproszeniami.
- **„Moje zespoły” w katalogu.** Web 9.1.2 nie ma osobnego widoku: zespoły użytkownika są w
  grupie „Zespoły” na liście pokoi, a w katalogu jest zakładka wszystkich zespołów. Zakładka
  z `teams.list` w katalogu jest tam, gdzie jej szukać. `teams.list` nie ma szukania ani
  sortowania po stronie serwera, więc aplikacja pobiera do 1000 zespołów i filtruje lokalnie.
- **KS-12: podpis.** Weryfikacja RS256 korzysta z istniejącej zależności `webcrypto`, więc nowa
  biblioteka nie była potrzebna. Lista z niepoprawnym podpisem albo bez podpisu jest pomijana:
  aplikacja nie pokazuje niezweryfikowanej treści jako pewnej. Pamięć zamknięcia jest w
  `shared_preferences` (`SettingsStore`), więc schemat bazy się nie zmienił. Bez `SettingsCubit`
  (np. w testach) pamięć jest tylko w procesie.
- **Pliki poza nominalnym zakresem**, potrzebne do pozycji: `lib/src/notifications/*`
  (powiadomienie RL-15), `lib/src/message_lists/forward_dialog.dart` (RL-15),
  `lib/src/catalog/*` (katalog TEAM-06), `lib/src/preferences/room_list_order.dart` (grupa
  zaproszeń), `lib/src/server_support/*`, `lib/src/storage/settings_store.dart` i
  `lib/src/settings/settings_cubit.dart` (KS-12). Nie ruszałem `rc_ui`, archiwum, wyszukiwania,
  bazy, mediów ani menu konta.

## Wyniki sprawdzeń

- `tool/check.sh --golden`: wszystkie kroki OK.
- `tool/check.sh --live` na serwerze 3000 (tylko zwykłe użycie): wszystkie kroki OK.
- `packages/rc_rest` testy zespołów na żywo na serwerze 3200: 11/11.

## Czego nie sprawdziłem lub nie zrobiłem

- Przyjęcie i odrzucenie prawdziwego zaproszenia z federacji: wymaga federacji Matrix (licencja
  i konfiguracja). Na serwerze bez federacji `rooms.invite` zwraca błąd serwera, który ekran
  pokazuje jako błąd. Zrobione według źródeł 9.1.2 i typów.
- Zaproszenie bez sieci: ekran pokazuje dotychczasowy błąd wysyłki, bez osobnej kolejki.
- Powiadomienie systemowe o zaproszeniu (Xvfb bez demona powiadomień), ostrzeżenie KS-12 na żywo,
  SYS-04 na zimnym starcie z kilkoma kontami na żywo, zakładka „Moje zespoły” klikana w aplikacji.
- SYS-04 `shareextension` (mobilne) i rejestracja schematu na Windows/Androidzie: poza zleceniem.

## Do odhaczenia w backlogu

- **NAP-18**: tak.
- **TEAM-06**: tak.
- **KS-12**: tak (tylko ostrzeżenie, zgodnie z opisem).
- **RL-15**: tak, z uwagą, że prawdziwe przyjęcie z federacji nie było sprawdzone na żywo.
- **SYS-04**: `auth`, `room`, `invite`, `conference` tak. `shareextension` (mobilne) zostaje.
