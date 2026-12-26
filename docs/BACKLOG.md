# Backlog flutchat

Odhaczamy `[x]` dopiero, gdy funkcja jest scalona, przechodzi `tool/check.sh`, a funkcje sieciowe
są też sprawdzone na serwerze testowym. Wielkość: S mała, M średnia, L duża. `po:` oznacza zależności.

- Plan i podział zadań: [PLAN.md](PLAN.md)
- API i szczegóły każdej pozycji (po ID): [research/03-funkcje-i-parytet.md](research/03-funkcje-i-parytet.md)

## Etap 0: fundament

### Infrastruktura i wygląd

- [x] **INF-01** Prywatne repo na GitHubie
- [x] **INF-02** Testowy serwer Rocket.Chat w dockerze z danymi testowymi
- [x] **INF-03** Zlecanie zadań agentom na drugim komputerze
- [x] **INF-04** Bramka jakości `tool/check.sh` i budowanie `tool/build.sh`
- [x] **INF-05** Flutter 3.50.3, podział na pakiety i wspólne kontrakty
- [x] **INF-06** System motywów: tokeny, jasny, ciemny, wysoki kontrast, czarny
- [x] **INF-07** Podstawowe komponenty UI o wyglądzie podobnym do oryginału
- [x] **INF-08** Szkielet aplikacji: nawigacja, układ na telefon i komputer, język polski i angielski
- [x] **INF-09** CI na GitHubie: bramka i budowanie
- [x] **INF-10** Sprawdzenie budowania na iOS, macOS i Windows  — 2026-12-23: Windows, macOS i iOS budują się w CI (debug, iOS bez podpisu); działanie na urządzeniach niesprawdzone

### Fundament (przekrój)

- [x] **F-01** Klient REST (nagłówki `X-Auth-Token`, `X-User-Id`; obsługa `success:false`, `errorType`, 401→relogin, 429) _(M)_
- [x] **F-02** Klient DDP: `connect`, `ping`/`pong`, `login {resume}`, `sub` z `{useCollection:false,args:[]}`, reconnect z resubskrypcją _(L; po: F-01)_
- [x] **F-03** Dekoder EJSON (`{"$date": ms}` w DDP, ISO-8601 w REST) _(S; po: F-02)_
- [x] **F-04** Ustawienia publiczne + nasłuch zmian _(S; po: F-01)_
- [x] **F-07** Wykrywanie wersji i licencji _(S; po: F-01)_

### Konto i serwery

- [x] **KS-01** Dodanie serwera (walidacja URL, `/api/info`, nazwa/logo workspace) _(S; po: F-07)_
      Działa w aplikacji; zostało narysowanie logo serwera i ostrzeżenie o starej wersji (dane już są).
- [x] **KS-02** Logowanie loginem/e-mailem i hasłem _(S; po: F-01)_
- [x] **KS-04** Utrzymanie sesji (bezpieczny magazyn tokenu, `resume` w DDP) _(S; po: F-02)_
      Gotowe; do sprawdzenia w aplikacji restart z trwałym magazynem haseł.

## Etap 1: podstawowy komunikator

### Fundament (przekrój)

- [x] **F-05** Uprawnienia i role do bramkowania UI (edit/delete/pin/mention-all…) _(M; po: F-04)_
- [x] **F-06** Lokalny cache (pokoje, subskrypcje, wiadomości) i delta-sync _(L; po: F-01)_

### Konto i serwery

- [x] **KS-03** 2FA przy logowaniu (TOTP; e-mail wyłączony na serwerze) _(M; po: KS-02)_
      Gotowe na atrapach; do sprawdzenia na serwerze z kontem, które ma TOTP.
- [x] **KS-05** Wylogowanie (tylko własny token) _(S; po: KS-02)_

### Lista pokoi

- [x] **RL-01** Lista subskrypcji z nazwą, typem (`c`, `p`, `d`, `l`), ostatnią wiadomością _(M; po: F-06)_
- [x] **RL-02** Aktualizacje w czasie rzeczywistym _(M; po: F-02)_
- [x] **RL-03** Liczniki: `unread`, `userMentions`, `groupMentions`, `alert`, `tunread*` _(S; po: RL-01)_
- [x] **RL-07** Oznacz jako przeczytany / nieprzeczytany _(S; po: RL-01)_
- [x] **RL-08** Filtr/szukajka po nazwie na liście _(S; po: RL-01)_
- [x] **RL-09** Nowy DM i grupowy DM _(S; po: SRCH-02)_
- [x] **RL-12** Awatary pokoi i użytkowników _(S; po: F-01)_

### Wiadomości

- [x] **MSG-01** Historia z paginacją _(M; po: F-06)_
- [x] **MSG-02** Nowe/zmienione wiadomości na żywo _(M; po: F-02)_
- [x] **MSG-03** Wysyłka tekstu (optymistyczna, z własnym `_id`) _(S; po: MSG-02)_
- [x] **MSG-04** Renderer AST `md` (rozdz. 4.2), z linkami, wzmiankami, emoji, kodem _(L; w etapie 1 podstawowe elementy, komplet w etapie 2)_
- [x] **MSG-06** Grupowanie, separatory dni, separator „nowe wiadomości” (`ls` w subskrypcji) _(S; po: MSG-01)_
- [x] **MSG-07** Edycja _(S; po: MSG-03)_
- [x] **MSG-08** Usuwanie _(S; po: MSG-02)_
- [x] **MSG-19** Wiadomości systemowe (tekst z i18n) _(M; po: I18N-01)_
- [x] **MSG-21** Znacznik „edytowano” _(S)_
- [x] **MSG-25** Status wysyłki (temp/error, ponów, usuń lokalnie) _(S; po: MSG-03)_

### Kompozytor

- [x] **CMP-01** Pole wieloliniowe; Enter wysyła / Shift+Enter nowa linia (desktop/web) _(S; po: MSG-03)_

### Wyszukiwanie

- [x] **SRCH-02** Szybkie wyszukiwanie użytkowników i pokoi _(S)_

### Profil i ustawienia użytkownika

- [x] **PRF-06** Motyw jasny/ciemny/systemowy/wysoki kontrast _(S)_

### Dostępność

- [x] **A11Y-01** Etykiety `Semantics` i kolejność czytania: test po ekranach, próby z AT-SPI na Linuksie (reszta w NAP-43) _(M)_
- [x] **A11Y-02** Skalowanie czcionki (textScaler), duże czcionki systemowe _(S)_

### i18n i RTL

- [x] **I18N-01** Tłumaczenia UI (`flutter gen-l10n`), na start `pl` i `en`; teksty wiadomości systemowych przenieść z kluczy RC (np. `User_joined_the_channel`) z `server/packages/i18n` _(M)_
- [x] **I18N-02** Formaty daty/czasu wg locale, mapowanie `Message_TimeFormat=LT`, `Message_DateFormat=LL` (moment.js) na `intl` _(S)_

## Etap 2: codzienne użycie

### Fundament (przekrój)

- [x] **F-08** Obsługa trybu offline (kolejka wysyłki, status temp/error) _(M; po: F-06)_
- [x] **F-09** Szyfrowanie lokalnej bazy na urządzeniu, do włączenia w preferencjach (raport `docs/raporty/f42-szyfrowanie-bazy.md`) _(M; po: F-06)_

### Konto i serwery

- [x] **KS-06** Wiele serwerów naraz (przełącznik, osobne sockety i tokeny, wspólny badge) _(M; po: F-02)_ Zrobione; zamrożenie na Linuksie wyjaśnione i poprawione, próby web i utraty sieci zrobione (f18). Zostały próby przełączania w trakcie wysyłki, nagrywania, rozmowy i pierwszej synchronizacji (raport f18).
- [x] **KS-08** Reset hasła _(S; po: KS-01)_

### Lista pokoi

- [x] **RL-04** Sortowanie (aktywność/alfabet) i grupowanie (typ, nieprzeczytane, ulubione) _(S; po: PRF-04)_
- [x] **RL-05** Ulubione _(S; po: RL-01)_
- [x] **RL-10** Utworzenie kanału/grupy (prywatny, read-only, broadcast, encrypted) _(S; po: F-05)_
- [x] **RL-11** Podgląd pokoju bez członkostwa + dołączenie _(S; po: MSG-01)_
- [x] **RL-13** Status obecności przy DM _(M; po: F-02)_

### Wiadomości

- [x] **MSG-09** Reakcje (dodaj/usuń, lista kto) _(S; po: CMP-03)_
- [x] **MSG-10** Przypinanie i lista przypiętych _(S; po: MSG-04)_
- [x] **MSG-11** Gwiazdki i lista _(S)_
- [x] **MSG-12** Cytowanie i przekazywanie (forward) _(M; po: MSG-13)_
- [x] **MSG-13** Permalink (kopiuj) i skok do wiadomości _(M; po: MSG-01)_
- [x] **MSG-18** „X pisze…” _(S; po: F-02)_
- [x] **MSG-20** Podglądy linków (OpenGraph) _(M; po: MSG-04)_
- [x] **MSG-22** Pokoje broadcast (odpowiedź tylko przez „reply”), read-only, archiwalne, wyciszony użytkownik: stany kompozytora _(M; po: F-05)_

### Kompozytor

- [x] **CMP-02** Autouzupełnianie `@user` _(M)_
- [x] **CMP-03** Picker emoji, `:shortcode:`, emoji własne serwera _(M)_
- [x] **CMP-04** Autouzupełnianie `#kanał` _(S)_
- [x] **CMP-05** Szkice (draft) per pokój/wątek _(S; po: RL-02)_
- [x] **CMP-08** Wklejanie/przeciąganie plików i obrazów _(M; po: MED-01)_
- [x] **CMP-09** Baner „odpowiadasz w wątku / cytujesz / edytujesz” _(S; po: THR-03)_

### Media i pliki

- [x] **MED-01** Upload pliku z opisem (i w wątku) _(M; po: F-01)_
- [x] **MED-02** Wyświetlanie obrazów: blurhash-like `image_preview` (base64 JPEG), wymiary, miniatury _(M; po: F-01)_
- [x] **MED-03** Podgląd pełnoekranowy, zoom, galeria obrazów pokoju _(M; po: MED-02)_
- [x] **MED-04** Odtwarzacz audio (ogg/opus, mp3) _(M; po: MED-02)_
- [x] **MED-06** Pobieranie/zapis pliku, otwieranie w systemie _(S)_
      Pulpit gotowy. Otwieranie na telefonie wymaga biblioteki (np. `open_filex`); do tego czasu na iOS przycisk trzeba ukryć.
- [x] **MED-10** Aparat i galeria (mobile), wybór plików (desktop) _(S; po: MED-01)_
      Wybór plików na pulpicie działa; aparat i galeria na telefonie wymagają biblioteki (np. `image_picker`).

### Wątki

- [x] **THR-01** Podsumowanie wątku pod wiadomością (liczba odpowiedzi, ostatnia, uczestnicy) _(S; po: MSG-04)_
- [x] **THR-02** Widok wątku (historia + realtime) _(M; po: MSG-02)_
- [x] **THR-03** Odpowiedź w wątku, opcja „wyślij też na kanał” _(S; po: THR-02)_
- [x] **THR-04** Lista wątków pokoju (wszystkie / obserwowane / nieprzeczytane) _(S)_

### Dyskusje

- [x] **DSC-01** Render wiadomości `discussion-created` (nazwa, licznik, ostatnia aktywność, wejście) _(S; po: MSG-19)_

### Wyszukiwanie

- [x] **SRCH-01** Szukaj w pokoju _(S; po: MSG-04)_
- [x] **SRCH-03** Katalog (kanały, użytkownicy, zespoły) _(S)_

### Powiadomienia

- [x] **NOT-01** Powiadomienie w aplikacji (baner przy aktywnej sesji) _(S; po: F-02)_
- [ ] **NOT-02** Natywne powiadomienia systemowe (Windows, Linux, macOS, web Notification API) z kliknięciem → pokój _(M; po: NOT-01)_
      Linux (X11) i Chrome sprawdzone (raport f36); 2026-12-26 Windows 10 (także przy oknie schowanym do zegara); macOS napisane, nieuruchamiane.

### Profil i ustawienia użytkownika

- [x] **PRF-01** Status (online/away/busy/offline) i opis statusu _(S)_
- [x] **PRF-04** Preferencje (motyw, język, sortowanie, wiadomości systemowe) _(M)_

### Administracja pokoju i workspace

- [x] **ADM-01** Info o pokoju (temat, opis, ogłoszenie, członkowie, pliki) _(S)_
- [x] **ADM-09** Opuść pokój _(S)_

### Dostępność

- [x] **A11Y-03** Pełna nawigacja klawiaturą (desktop/web), skróty (Ctrl+K szukaj, Alt+↑/↓ pokoje) _(M)_
- [x] **A11Y-04** Alt-text obrazów z `image_alt` _(S)_
- [x] **A11Y-05** Kontrast (WCAG 2.2 AA), motyw wysokiego kontrastu, `reduceMotion` _(S)_

### i18n i RTL

- [x] **I18N-03** RTL interfejsu (ar, he, fa) i kierunek per akapit wiadomości (bidi) _(M)_
- [x] **I18N-04** Czasy względne w `TIMESTAMP` format `R` _(S)_

### Integracja z systemem

- [x] **SYS-07** Wklejanie obrazów ze schowka _(S; po: MED-01)_

### Motywy

- [x] **THM-01** Wybór motywu zsynchronizowany z preferencją na serwerze _(S; po: PRF-04)_
- [x] **THM-02** Gęstość listy pokoi i rozmiar czcionki niezależne od motywu _(S)_

## Etap 3: funkcje zaawansowane

### Konto i serwery

- [x] **KS-07** Rejestracja konta _(S; po: KS-01)_
- [x] **KS-09** Linki zaproszeń (invite) _(S; po: KS-01, SYS-04)_
- [x] **KS-12** Egzekwowanie „supported versions” (oficjalne klienty blokują stare serwery) _(S; po: F-07; tylko ostrzeżenie)_

### Lista pokoi

- [x] **RL-06** Ukryj pokój / otwórz ponownie _(S; po: RL-01)_

### Wiadomości

- [x] **MSG-05** Parser markdown w Darcie (gdy brak `md`) _(L; po: MSG-04)_
- [x] **MSG-14** Oznacz jako nieprzeczytane od tej wiadomości _(S; po: RL-07)_
- [x] **MSG-15** Zgłoś wiadomość _(S)_
- [x] **MSG-17** Ignorowanie użytkownika w pokoju _(S)_
- [x] **MSG-26** Odpowiedź w DM (z wiadomości kanału) _(S; po: MSG-12)_

### Kompozytor

- [x] **CMP-06** Pasek formatowania (B/I/S/kod/link) _(S)_
- [x] **CMP-07** Strzałka w górę edytuje ostatnią własną wiadomość _(S; po: MSG-07)_
- [x] **CMP-10** Komendy slash (lista, podpowiedzi, wykonanie, preview) _(M; po: CMP-02)_

### Media i pliki

- [x] **MED-05** Odtwarzacz wideo _(M)_
- [x] **MED-07** Nagrywanie wiadomości głosowej _(M; po: MED-01)_
- [x] **MED-09** Lista plików pokoju _(S)_

### Wątki

- [x] **THR-05** Obserwuj / przestań obserwować _(S)_
- [x] **THR-06** Nieprzeczytane wątki (`tunread`, `tunreadUser`, `tunreadGroup`) i oznaczanie _(M; po: RL-03)_

### Dyskusje

- [x] **DSC-02** Utworzenie dyskusji (z wiadomości lub nowej) _(S)_
- [x] **DSC-03** Lista dyskusji pokoju _(S)_
- [x] **DSC-04** Pokój-dyskusja (`prid`) w liście i nagłówku z linkiem do rodzica _(S; po: RL-01)_

### Zespoły (Teams)

- [x] **TEAM-01** Rozpoznanie pokoju zespołu (`teamMain`, `teamId`), ikona _(S; po: RL-01)_
- [x] **TEAM-02** Kanały zespołu (lista, dołącz, autoJoin) _(M; po: TEAM-01)_
- [x] **TEAM-03** Członkowie zespołu _(S)_
- [x] **TEAM-04** Tworzenie zespołu _(S)_
- [x] **TEAM-06** Moje zespoły _(S)_
      Zostały: panel boczny zespołu i nazwa zespołu przy pokojach na liście.

### Wyszukiwanie

- [x] **SRCH-04** Moje wzmianki w pokoju _(S)_

### Powiadomienia

- [ ] **NOT-04** Push na Android/iOS _(L; po: F-01)_
- [x] **NOT-05** Preferencje powiadomień per pokój _(M)_
- [x] **NOT-06** Globalne preferencje powiadomień i dźwięków _(M; po: PRF-04)_

### Profil i ustawienia użytkownika

- [x] **PRF-02** Auto-away po bezczynności _(M; po: F-02)_
- [x] **PRF-03** Edycja profilu (imię, username, e-mail, hasło) _(M)_
- [x] **PRF-05** Awatar: upload, URL, reset _(S)_

### Administracja pokoju i workspace

- [x] **ADM-02** Edycja ustawień pokoju _(M; po: F-05)_
- [x] **ADM-03** Członkowie i role w pokoju _(M)_
- [x] **ADM-04** Zaproś / usuń z pokoju _(S)_

### UiKit i aplikacje

- [x] **UIK-01** Render bloków w wiadomości: `section`, `divider`, `context`, `actions` (button, static_select, overflow, datepicker), `image`, `preview`, `video_conf` _(M; po: MSG-04)_
- [x] **UIK-05** Legacy `attachments[].actions` (przyciski URL/wyślij wiadomość) _(S; po: MSG-04)_

### Dostępność

- [x] **A11Y-06** Ogłaszanie nowych wiadomości czytnikom (live region) _(M)_

### Integracja z systemem

- [x] **SYS-01** Ikona w zasobniku z menu (status, pokaż/ukryj, wyjdź) i stanem nieprzeczytanych _(M; po: RL-03)_
- [ ] **SYS-02** Badge: dock (macOS), overlay paska zadań (Windows), ikona aplikacji (Android/iOS z pusha), tytuł karty (web) _(M; po: RL-03)_
      Linux i tytuł karty sprawdzone (raport f36), 2026-12-26 Windows 10; reszta napisana, nieuruchamiana; w tle na telefonach wymaga push (NOT-04).
- [x] **SYS-04** Deep linki `rocketchat://<akcja>?…` i `https://go.rocket.chat/<akcja>?…`: `auth`, `room`, `invite`, `conference` _(M; po: KS-06; `shareextension` w SYS-05)_
- [x] **SYS-06** Linki do pokoi i wiadomości w przeglądarce (routing web `/channel/<name>`, `/group/<name>`, `/direct/<rid>`, `?msg=`) _(M; po: MSG-13)_

### Motywy

- [x] **THM-03** Własne motywy: edytor, import i eksport JSON _(M)_
- [x] **THM-04** Osobny motyw dla każdego serwera _(S; po: KS-06)_

## Etap 4: funkcje eksperckie

### Konto i serwery

- [x] **KS-10** OAuth / SAML / CAS (webview + `credentialToken`) _(L; po: KS-02)_
      OAuth sprawdzony na żywo. SAML tylko na atrapie: serwer wymaga licencji Enterprise.
      CAS niemożliwy w aplikacji natywnej (serwer 9.1 nie oddaje jej tokenu): ekran logowania mówi o tym wprost (raport f32).
- [x] **KS-11** Ustawienie username po OAuth _(S; po: KS-10)_
- [x] **KS-13** Certyfikaty: self-signed / klienta (mTLS) _(M; po: F-01)_
- [x] **KS-16** Usunięcie własnego konta _(S)_

### Lista pokoi

- [x] **RL-15** Zaproszenia do pokoju (status `invited`, akceptuj/odrzuć) _(M)_
      Gotowe i sprawdzone ze stanem wpisanym do bazy; samo przyjęcie wymaga serwera z federacją Matrix.

### Media i pliki

- [x] **MED-08** Nagrywanie wideo _(M; po: MED-01)_
- [x] **MED-11** Auto-pobieranie mediów wg sieci _(S)_

### Zespoły (Teams)

- [x] **TEAM-05** Konwersja kanał↔zespół, usunięcie zespołu _(S)_

### Wyszukiwanie

- [x] **SRCH-05** Operatory wyszukiwania (`from:`, `has:`, `is:`, `before:`…) _(S; po: SRCH-01; [niepotwierdzone składnia])_

### Powiadomienia

- [ ] **NOT-03** Szybka odpowiedź z powiadomienia _(M; po: NOT-02)_
      Napisane dla Windows, macOS, Androida i iOS; 2026-12-26 Windows 10 sprawdzony; brak na Linuksie (wymaga `dbus`) i w przeglądarce (wymaga service workera).
- [ ] **NOT-07** Diagnostyka push _(S; po: NOT-04)_

### Profil i ustawienia użytkownika

- [x] **PRF-07** Zarządzanie 2FA (TOTP włącz/wyłącz, kody zapasowe) _(M)_
- [x] **PRF-08** Blokada ekranu PIN/biometria _(M)_
      Kod PIN gotowy; biometria wymaga biblioteki spoza listy (np. `local_auth`).

### Administracja pokoju i workspace

- [x] **ADM-05** Wycisz / odcisz _(S)_
- [x] **ADM-06** Ban / unban (nowe w 9.x) _(S)_
- [x] **ADM-07** Archiwizacja _(S)_
- [x] **ADM-10** Blokowanie użytkownika w DM _(S)_
- [x] **ADM-11** Zgłoszenie użytkownika _(S)_

### E2EE

- [x] **E2E-01** Generacja i zapis klucza użytkownika, hasło (fraza) _(L)_
- [x] **E2E-02** Klucze pokoju, rozdawanie kluczy, reset _(L; po: E2E-01)_
- [x] **E2E-03** Szyfrowanie/deszyfrowanie wiadomości (`t:"e2e"`, `content:{algorithm:"rc.v2.aes-sha2",ciphertext,iv,kid}`; v1 bez iv/kid) _(L; po: E2E-02, MSG-05)_
- [x] **E2E-04** Szyfrowane pliki _(L; po: E2E-03)_
- [x] **E2E-05** Włącz/wyłącz E2EE w pokoju _(S; po: E2E-02)_

### Rozmowy audio/wideo

- [x] **CALL-01** Wideokonferencja przez aplikację-providera (Jitsi/Pexip/BBB): start, dołącz, anuluj, render `t:"videoconf"` z blokiem `video_conf` _(M; po: UIK-01, SYS-04)_

### UiKit i aplikacje

- [x] **UIK-02** Interakcje (klik przycisku, wybór) _(M; po: UIK-01)_
- [x] **UIK-03** Modale, panel boczny, banery z aplikacji (`modal.open/update/close/push/clear`, `contextual_bar.*`, `banner.*`, `errors`) _(L; po: UIK-02)_
      Sprawdzone obok klienta web z emulatorem aplikacji: serwer bez licencji nie włącza aplikacji prywatnych (`docs/raporty/f14-aplikacje.md`).
- [x] **UIK-04** Przyciski akcji aplikacji (menu wiadomości, nagłówek pokoju) _(M; po: UIK-02)_

### Integracja z systemem

- [ ] **SYS-03** Miganie okna / podskakiwanie ikony w docku przy nowej wiadomości _(S; po: NOT-02)_
      Linux sprawdzony (raport f36), 2026-12-26 Windows 10; macOS napisane, nieuruchamiane.
- [x] **SYS-05** Udostępnianie z innych aplikacji (Android intent, iOS share extension, odnośnik `shareextension`) _(L; po: MED-01)_
      Android gotowy (raport f35).
- [ ] **SYS-13** Udostępnianie na iOS: rozszerzenie z App Group i odnośnik `shareextension` _(M; wymaga Maca i konta Apple)_
- [ ] **SYS-08** Sprawdzanie pisowni _(M)_
- [x] **SYS-10** Autostart, minimalizacja do zasobnika przy zamknięciu _(S; po: SYS-01)_
      Zamykanie do zasobnika działa; autostart wymaga biblioteki (np. `launch_at_startup`).

## Do naprawy (znalezione w przeglądach)

- [x] **NAP-01** Pobieranie zmian: strona, na której wszystkie wiadomości mają ten sam `_updatedAt`, nie przesuwa kursora (`rc_rest`, `updatedMessages`) _(M)_
- [x] **NAP-02** E2EE: zamknięcie konta w trakcie nieudanego startu szyfrowania rzuca `Bad state` (`rc_e2ee`, `client.dart`) _(S)_
- [x] **NAP-03** Okno logowania zewnętrznego: strona dostawcy może podsunąć token innego konta; sprawdzić, czy konto ma wybraną usługę _(S; po: KS-10)_
- [x] **NAP-04** Etykieta i tekst błędu pól własnych z serwera przy rejestracji i w profilu _(S)_
      Gotowe; ekran profilu do sprawdzenia na serwerze z polami własnymi.
- [x] **NAP-05** `RcModal` przy 320 px i tekście 200%: łamanie słów i hosta, ostrzeżenie pod zgięciem _(S)_
- [x] **NAP-06** Połączenie na żywo przy opóźnieniu ok. 5 s nie zdąża się zestawić (`rc_realtime`, limit 10 s) _(S)_
- [x] **NAP-07** Enter zaraz po szybkim pisaniu wysyła tekst bez ostatnich liter i zostawia go w polu _(S; najważniejsze)_
- [x] **NAP-08** Szkice nie przeżywają zamknięcia aplikacji i nie idą na serwer (`rooms.saveDraft`) _(M; do CMP-05)_
- [x] **NAP-09** Kolorowe emoji na Linuksie; szybkie reakcje pokazują kod zamiast znaku _(S; do CMP-03)_
- [x] **NAP-10** Menu pokoju na liście: przeczytane/nieprzeczytane, ulubione, ukryj, opuść _(M; do RL-07)_
- [x] **NAP-11** Ctrl+K szuka tylko lokalnie, bez osób i pokoi z serwera _(S; do SRCH-02)_
- [x] **NAP-12** Obrazy SVG, otwieranie pliku w systemie, wideo na pełnym ekranie i pierwsza klatka _(M; do MED-05, MED-06)_
- [x] **NAP-13** Oś rozmowy: przewijanie staje po skoku do wiadomości, czasy względne się nie odświeżają, brak separatorów dni w podglądzie pokoju _(M)_
- [x] **NAP-14** Wysyłanie pliku nie wznawia się samo po powrocie sieci _(S)_
- [x] **NAP-15** Zmiana własnej nazwy nie odświeża danych konta; usuwanie konta: ostrzeżenie zależne od `Message_ErasureType` i cichy powrót w trakcie wylogowania _(S; do KS-16)_
      Pasek konta i sesja odświeżają się na żywo; zostały miejsca czytające `session.me` (własna nazwa w powiadomieniach, reakcjach, treści i polu wiadomości).
- [x] **NAP-16** Web: fonty i CanvasKit z sieci Google zamiast z aplikacji, IndexedDB zostaje po wylogowaniu, nieznany kanał w adresie bez komunikatu _(M)_
- [x] **NAP-17** Pulpit: `onQuit` i `minimumSize` niepodpięte w `main.dart`, tytuł ikony w zasobniku, status „niewidoczny” wbrew ustawieniu serwera, język powiadomień po zmianie języka _(S)_
- [x] **NAP-18** Panel edycji pokoju otwiera się ponownie po powrocie roli _(S)_
- [x] **NAP-19** Status obecności członków nie odświeża się w panelu _(S)_
- [x] **NAP-20** Klawiatura: strzałkami po wiadomościach (jeden przystanek Tab) _(M; do A11Y-03)_
- [x] **NAP-21** Zamiana zespołu w kanał: inni członkowie widzą stary stan do ponownego pobrania pokoju _(S)_
- [x] **NAP-22** Panel członków nie odświeża się po dodaniu albo usunięciu osoby _(S; razem z NAP-19)_
- [x] **NAP-23** Podgląd pokoju bez akcji w nagłówku (informacje, członkowie) _(S)_
- [x] **NAP-24** Start bez sieci pokazuje błąd szyfrowania, choć klucze są lokalnie _(M)_
- [x] **NAP-25** Rotacja klucza pokoju z aplikacji („Reset E2E key”) i jasny komunikat po resecie kluczy konta zamiast „Sesja wygasła” _(S)_
- [x] **NAP-26** Nagrania głosowe: sprzątanie plików tymczasowych (`sweepVoiceTemp`) nie jest wywoływane _(S)_
- [x] **NAP-27** Zdjęcia z obrotem EXIF mają zamienione wymiary w zaszyfrowanym załączniku _(S)_
- [x] **NAP-28** Oznaczenie „pokazane też w kanale” przy odpowiedzi z wątku; ikona grupy prywatnej w części miejsc to `#`; licznik rośnie przy otwartym pokoju _(S)_
- [x] **NAP-29** Web: brak zapasowego kroju dla pisma chińskiego, japońskiego, koreańskiego i arabskiego. Decyzja z 2026-12-24: bez tych krojów, bo powiększyłyby pobieranie; wrócić, gdy ktoś o nie poprosi _(S)_
- [x] **NAP-30** Zmiana uprawnień roli nie dociera na żywo (`permissions-changed`), dopiero po ponownym uruchomieniu _(S)_
- [x] **NAP-31** Bloki aplikacji: `time_picker`, `linear_scale`, `callout`, `conditional`, data w formacie języka, rozmiar obrazka, „Pokaż więcej” przy wielu przyciskach _(M; do UIK-01)_
- [x] **NAP-32** Przyciski aplikacji w menu pokoju na liście (`roomSideBarAction`) _(S)_
- [x] **NAP-33** Kolejka zmian pokoju (nieprzeczytany, ulubiony, ukryj) bez sieci ginie po zamknięciu aplikacji _(S)_
- [x] **NAP-34** Web: prawy przycisk pokazuje też menu przeglądarki _(S)_
- [x] **NAP-35** „Przejdź do najnowszych” zostaje po dojechaniu kółkiem do końca okna skoku _(S)_
- [x] **NAP-36** Serwer czyszczący po terminie same pliki (`deleteMessageBulk` z `filesOnly`) usuwa u nas całe wiadomości zamiast podmienić załącznik na „plik usunięty” _(S)_
- [x] **NAP-37** Pole wiadomości: Enter zjedzony przez metodę wprowadzania GTK zmienia znaczenie następnego Shift+Enter (opis w raporcie f22) _(S)_
- [x] **NAP-38** Linux: filmy i nagrania w rozmowie tworzą odtwarzacz w głównym izolacie, więc przy braku albo zawieszeniu serwera dźwięku mogą zamrozić aplikację jak dawniej powiadomienia _(M; najważniejsze)_
- [x] **NAP-39** Wiele kont: przełączanie i wylogowanie w trakcie wysyłki pliku, nagrywania, rozmowy wideo i pierwszej synchronizacji sprawdzone na żywo; droga powrotu, gdy wszystkie konta wygasły _(S; do KS-06)_
- [x] **NAP-40** Po powrocie sieci ponowne połączenie trwa ok. 25 s; po starcie bez sieci znika plakietka roli przy wiadomościach _(S)_
- [x] **NAP-41** Pasek hasła szyfrowania przy 320 px i tekście 200% zajmuje jedną trzecią okna i nie da się go zwinąć; okno wylogowania przy kilku kontach nie podaje, które konto _(S)_
- [x] **NAP-44** Android: układ od krawędzi do krawędzi na Androidzie 15+, wideo sprawdzone na telefonie. Otwieranie plików (raport f43), powiadomienia z przerwy w połączeniu i drobiazgi z f28 (raport f31) gotowe; układ i film z dekoderem sprzętowym sprawdzone na telefonie z Androidem 16 _(M)_
- [x] **NAP-46** Próba całej aplikacji w wersji wydaniowej na dużym koncie, pamięć i płynność; naprawione: rosnący rejestr obecności, motyw gubiony po wylogowaniu drugiego konta (raport `docs/raporty/f37-cala-aplikacja.md`) _(L)_
- [x] **NAP-47** Filmy w pokoju: podgląd jako klatka, najwyżej jeden odtwarzacz naraz (raport `docs/raporty/f39-filmy-pamiec.md`); na Windows podgląd dalej przez żywy odtwarzacz _(M; do MED-05)_
- [x] **NAP-48** Drobne usterki z próby całej aplikacji: fokus w wątku i oknach usuwania, separator nieprzeczytanych w web, pole adresu przy dodawaniu konta, motyw ekranu blokady _(S)_
- [x] **NAP-49** Rozmowa wideo: pytać serwer o listę dostawców (`video-conference.providers`) i przy pustej nie wywoływać `capabilities`, które zwraca błąd 400 _(S; do CALL-01)_
- [x] **NAP-50** Seria zdarzeń na żywo (np. po powrocie połączenia) nakładana w czasie proporcjonalnym do długości, nie do jej kwadratu _(S; do F-02)_
- [x] **NAP-51** Usuwanie położenia (GPS) i innych metadanych ze zdjęć przed wysłaniem, z przełącznikiem (raport `docs/raporty/f44-polozenie-w-zdjeciach.md`) _(S; do MED-10)_
- [ ] **NAP-52** Do sprawdzenia na iPhonie: otwieranie plików, aparat, Face ID. Android 16 sprawdzony na telefonie: zdjęcie i film z aparatu, obraz w trakcie odtwarzania, odcisk palca, podgląd plików, link, udostępnianie i powiadomienie po wyjściu z aplikacji, blokada, film bez położenia _(S; do MED-08, NAP-47, PRF-08; wymaga iPhone'a)_
- [x] **NAP-53** Filmy na Linuksie: pamięć po odtworzeniach trzymał alokator systemu (areny glibc), nie wyciek; dwie areny zatrzymują wzrost (raport `docs/raporty/f39-filmy-pamiec.md`, sekcja 9) _(S; do NAP-47)_
- [x] **NAP-54** Android: aplikacja zamykała się przy odtwarzaniu filmu, gdy wcześniej zagrał dźwięk powiadomienia i użytkownik wyszedł przyciskiem Wstecz. Jeden silnik Fluttera na proces; przy okazji powiadomienia przychodzą także po takim wyjściu, dopóki system nie zamknie procesu _(S; do NAP-47)_
- [x] **NAP-55** Szybsze wykrywanie braku serwera (np. rozłączony VPN): najwyżej 20 s zamiast 45 s bez ruchu użytkownika (w tle na telefonie bez zmian), od razu po zmianie tras na Linuksie, 2 s po wysłaniu wiadomości bez odpowiedzi; pasek stanu także nad listą pokoi _(S; do NAP-40)_
- [x] **NAP-45** Blokada i certyfikaty, reszta z przeglądu: „Spróbuj ponownie” przy chwilowym błędzie magazynu haseł (dziś tylko wylogowanie kont); licznik złych prób wspólny dla kilku kart i kopii; nieudane skasowanie sesji zgłaszane przy „Nie pamiętam kodu”; odmowa certyfikatu dla całego serwera do końca uruchomienia; ponowne pytanie po wygaśnięciu certyfikatu ze zgodą; komunikat, gdy pośrednik odtwarzacza nie wstanie; odtwarzacz przy `http_proxy` w środowisku; cofnięcie zgody zrywa otwarte połączenia _(M; do PRF-08, KS-13)_
- [x] **NAP-43** Dostępność: polskie nazwy emoji w reakcjach dla czytnika (drzewo dostępności Chrome i ogłaszane miejsca gotowe, raport f29) _(S; do A11Y-01)_
- [ ] **NAP-42** Rozmowa wideo w trakcie przełączania kont, sprawdzona na serwerze z dostawcą _(S; do CALL-01)_

### Podgląd plików i pobieranie

Przywrócone do zakresu 2026-12-24. Podgląd działa w aplikacji, bez wysyłania pliku na zewnątrz, także w pokojach szyfrowanych.

- [x] **MED-12** Wspólny ekran podglądu pliku: wejście z wiadomości, listy plików i menedżera pobrań; pobieranie z postępem, limity rozmiaru, praca w tle, „Otwórz w innej aplikacji” i „Zapisz”, gdy formatu nie da się pokazać _(M; po: MED-06)_
- [x] **MED-13** Tekst i kod: txt, log, json, xml, yaml, ini, źródła z kolorowaniem, rozpoznawanie kodowania (UTF-8, UTF-16, Windows-1250, ISO-8859-2), duże pliki wierszami; md jako sformatowany tekst z przełącznikiem na źródło _(M; po: MED-12)_
- [x] **MED-14** PDF: strony, powiększanie, szukanie, zaznaczanie tekstu, hasło, miniatura w wiadomości _(M; po: MED-12)_
- [x] **MED-15** Tabele: csv, tsv, xlsx, ods (wartości i arkusze, bez liczenia formuł i wykresów) _(M; po: MED-12; wymaga zgody na `archive` i `xml`)_
- [x] **MED-16** Dokumenty: docx, odt, rtf, epub jako tekst z nagłówkami, listami, tabelami i obrazami (bez wiernego układu stron) _(L; po: MED-15)_
- [x] **MED-17** Modele 3D: stl, obj, ply, 3mf z obracaniem, powiększaniem i wymiarami, własny rysownik bez biblioteki _(M; po: MED-12)_
- [x] **MED-18** Prezentacje pptx, odp (tekst i obrazy slajdów) oraz spis zawartości archiwów zip, tar, gz _(M; po: MED-16)_
- [x] **MED-19** Rysunki DXF: linie, łuki, polilinie, splajny, teksty, wymiary, kreskowanie, bloki i warstwy, przesuwanie i powiększanie, własny kod bez biblioteki _(M; po: MED-12)_
- [x] **MED-20** DWG: miniatura zapisana w pliku i „Otwórz w innej aplikacji”; pełny odczyt osobno w MED-22 i MED-23 _(S; po: MED-12)_
- [x] **MED-21** Modele STEP (`.step`, `.stp`): własny czytnik brył bez OpenCASCADE, krawędzie, kolory, złożenia, uwaga przy niepełnym modelu _(L; po: MED-17)_ — 2026-12-25: 98% z 300 losowych modeli KiCada zgodnych z FreeCAD; pliki z innych programów CAD wypadają gorzej (25 z 40)
- [x] **MED-22** Osobna biblioteka `cad_drawing_reader` (czysty Dart, MIT, publiczne repo): pełny odczyt rysunków .dwg w formatach 2000–2018, część kodu przeniesiona z ACadSharp (MIT) z notą autora _(L; po: MED-19)_ — 2026-12-25: https://github.com/gudaja/cad_drawing_reader, od wersji 0.1.1 także na pub.dev; 98,5–98,8% elementów zgodnych z DXF na jednym rysunku w 6 wersjach
- [x] **MED-23** Podgląd DWG w aplikacji przez `cad_drawing_reader` i istniejący rysownik DXF; miniatura zostaje jako zapas dla plików nie do odczytania _(M; po: MED-22)_ — 2026-12-25: 6 próbek zgodnych z DXF poza trzema opisanymi różnicami (raport f58); prawdziwe pliki z AutoCAD niesprawdzone
- [x] **SYS-09** Menedżer pobrań: jedna lista trwających, zakończonych i nieudanych pobrań, postęp, anulowanie, ponowienie, otwarcie, pokazanie w folderze _(M; po: MED-06)_

### Lokalne archiwum i szukanie

Serwer z polityką przechowywania (`RetentionPolicy_*`) kasuje starsze wiadomości i pliki. Klient ma własną
bazę, więc może je zachować i przeszukiwać bez serwera.

- [x] **ARC-01** Zachowanie wiadomości, które serwer usunął po terminie; ręcznie usunięte znikają jak dotąd. Ustawienie na konto, domyślnie wyłączone _(M; po: F-06)_
- [x] **ARC-02** Pobranie w tle całej historii dostępnej na serwerze (także wątki), z postępem, wznawianiem i limitem tempa _(M; po: ARC-01)_
- [x] **ARC-03** Lokalne kopie załączników z limitem miejsca _(M; po: ARC-01, MED-06)_
- [x] **ARC-04** Eksport i przywrócenie archiwum (nowe urządzenie nie odtworzy go z serwera) _(M; po: ARC-01)_
- [x] **ARC-05** Usunięta ręcznie wiadomość znika też z szukania, gdy jej pokój nie jest otwarty, a jej treść z pliku bazy (`secure_delete`, `secure-delete` w FTS5) _(M; najważniejsze; do ARC-01, SRCH-06)_
- [x] **ARC-06** Szukanie i archiwum sprawdzone na żywo w przeglądarce i w pokoju szyfrowanym; własny zakres dat; wejście do historii z menu konta; znak przy wiadomościach systemowych _(S; do SRCH-06)_
- [x] **ARC-07** Pełny automat: włączenie zachowywania historii samo pobiera wszystkie pokoje i obejmuje nowe (dołączone później, nowe rozmowy bezpośrednie), z możliwością wyłączenia pojedynczego pokoju _(S; do ARC-01, ARC-02)_
- [x] **ARC-08** Dopracowanie automatu: uzgadnianie po starcie najpierw w pokojach najbliższych terminu usunięcia; dobowe sprawdzenie rozłożone w czasie; licznik pobranych z pierwszą stroną pokoju _(S; do ARC-07)_
- [x] **ARC-09** Historia opuszczonego pokoju zostaje na urządzeniu, dopóki użytkownik jej nie usunie (decyzja z 2026-12-23) _(M; do ARC-07)_
- [x] **ARC-11** Opuszczone pokoje, reszta: odpowiedzi w wątkach bezpieczne przy powrocie do pokoju (możliwy wyścig z zapominaniem wątków bez okna) i w pokoju wyłączonym z zachowywania; przywrócenie pliku, w którym pokój był dołączony, a tu jest opuszczony, bez osieroconych danych; wątek, przyciski aplikacji i wideo w wiadomościach archiwalnych bez żądań do serwera; skasowanie pokoju opuszczonego dawniej niż 30 dni; licznik bez powtórzeń i właściwy zaraz po przywróceniu; pominięte przy przywracaniu duże kopie zgłaszane wprost; pliki z opuszczonych pokoi szyfrowanych po przywróceniu _(M; do ARC-09)_
- [x] **ARC-12** Historia na urządzeniu, drobiazgi z przeglądu ARC-11: licznik odświeżany też po uzgodnieniu; kopie plików pokoju szyfrowanego bez klucza nieprzywracane; tekst listy, gdy wszystkie pokoje są wyłączone z zachowywania; zatrzymanie archiwum w trakcie powrotu do pokoju; opis wątku, którego początku nie ma w bazie _(S; do ARC-11)_
- [x] **ARC-10** Kopie plików w trwałym katalogu aplikacji (dziś w pamięci podręcznej, którą Android, iOS i macOS mogą wyczyścić); pliki z pokoi szyfrowanych po przywróceniu historii; plik bazy konta usuwany przy wylogowaniu na Linuksie _(M; do ARC-03, ARC-04)_
- [x] **SRCH-06** Szukanie lokalne we wszystkich pokojach, także szyfrowanych i bez sieci: indeks pełnotekstowy, fragmenty słów, bez znaczenia ogonków i wielkości liter, filtry osoby, pokoju, daty i plików _(L; po: SRCH-01)_

## Etap 5: publikacja jako open source

- [x] **PUB-01** Identyfikator aplikacji `io.github.gudaja.flutchat` na wszystkich platformach
- [x] **PUB-02** Usunięcie prywatnych ścieżek, nazw komputerów i zrzutów oryginalnego klienta z całej historii _(S)_
      Także katalogi `failures/` i `android/build/`, które trafiły do historii przez pomyłkę.
- [x] **PUB-03** Adres `noreply` z GitHuba zamiast prywatnego w całej historii _(S)_
- [x] **PUB-04** Wybór licencji i plik `LICENSE` _(S)_
- [x] **PUB-05** README po angielsku i polsku: opis „nieoficjalny klient Rocket.Chat”, zrzuty własnej aplikacji, budowanie, informacja o własnym identyfikatorze dla forków _(M)_
- [x] **PUB-06** Licencje użytych bibliotek, ikon i fontów, ekran „O programie” _(M)_
- [x] **PUB-14** Licencje bibliotek natywnych w paczkach: czy gotowe libmpv i FFmpeg z media_kit (Windows, Android, Apple) są LGPL, obowiązek udostępnienia źródeł, zgodność BoringSSL z wybraną licencją _(S; przed PUB-04, tabela w raporcie f32)_
      Android, iOS i macOS: LGPL; BoringSSL: Apache-2.0 (docs/licencje-natywne.md). Windows: LGPL,
      przepis budowania odnaleziony 2026-12-26, źródła przy wydaniu, teksty licencji od `v0.1.0-beta.8`.
- [x] **PUB-07** Własne logo i ikona aplikacji na wszystkie platformy (`assets/logo`, `tool/gen_app_icons.py`) _(M)_
- [x] **PUB-08** `CONTRIBUTING.md`, zasady zgłaszania luk (`SECURITY.md`), szablony zgłoszeń _(S)_
- [x] **PUB-09** Polityka prywatności, wymagana przez sklepy _(S)_
      Uzupełniona 2026-12-25 dla wersji testowych.
- [ ] **PUB-10** Podpisywanie wydań: Android, Windows, macOS i iOS _(L; wymaga kont Google i Apple)_
      2026-12-25: Android podpisywany stałym kluczem spoza repo (`android/key.properties`).
- [ ] **PUB-11** Automatyczne wydania na GitHubie: apk, deb, AppImage, Windows, web _(M; po: PUB-10)_
      2026-12-25: `v0.1.0-beta.1` i `v0.1.0-beta.2` (apk, Linux tar.gz, web) zbudowane ręcznie;
      od `v0.1.0-beta.3` także deb (`tool/package_deb.sh`). 2026-12-26: zip i instalator Windows
      (`tool/package_windows.ps1`) od `v0.1.0-beta.7`, niepodpisane (PUB-10, PUB-14).
- [ ] **PUB-12** Sklepy: Google Play, F-Droid, Flathub, Microsoft Store, App Store _(L; po: PUB-11)_
- [x] **PUB-13** Publiczne repo założone od nowa z oczyszczoną historią _(S; po: PUB-02, PUB-03, PUB-04)_ — 2026-12-25: https://github.com/gudaja/flutchat

## Poza zakresem na teraz

Funkcje płatne (EE), wyłączone na serwerze albo spoza klienta zespołu. Można je przywrócić do etapu.

- **KS-14** Osobiste tokeny dostępu
- **KS-15** Zarządzanie urządzeniami/sesjami
- **RL-14** Własne kategorie
- **RL-16** Widok „Home”/„Inbox” web, banery
- **MSG-16** Potwierdzenia odczytu
- **MSG-23** Automatyczne tłumaczenie
- **MSG-24** Udostępnianie lokalizacji
- **NOT-08** Web push przy zamkniętej karcie
- **PRF-09** Pobranie danych użytkownika
- **ADM-08** Usuń pokój, wyczyść historię, eksport
- **ADM-12** Panel administracyjny workspace (użytkownicy, ustawienia, uprawnienia, integracje, aplikacje)
- **OMNI-01** Status agenta, kolejka zapytań, przejęcie czatu
- **OMNI-02** Zamknięcie, przekazanie, powrót do kolejki, wstrzymanie
- **OMNI-03** Info o odwiedzającym, edycja (tagi, dział, pola własne)
- **OMNI-04** Gotowe odpowiedzi
- **CALL-02** Dzwonienie w DM (ringing, CallKit/ConnectionService)
- **CALL-03** Natywne rozmowy (LiveKit), VoIP, historia połączeń
- **CALL-04** Udostępnianie ekranu, okno rozmowy
- **SYS-11** Auto-aktualizacja
- **SYS-12** Linki `tel:`/`callto:`, kalendarz Outlook
- **Livechat** widget dla odwiedzających strony WWW (osobny produkt)
