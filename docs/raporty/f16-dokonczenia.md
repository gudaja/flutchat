# f16-dokonczenia: uprawnienia na żywo, szyfrowanie bez sieci, reset klucza pokoju, bloki aplikacji

Gałąź `pc2/f16-dokonczenia`. Każda poprawka ma osobny commit i test, który bez niej nie
przechodzi (sprawdzone przez cofnięcie samej zmiany i ponowne uruchomienie testu).

## 1. Co zrobiono

| Commit | Punkt | Skutek |
|---|---|---|
| `bcd8b82` | NAP-30 | zmiana ról uprawnienia na serwerze i roli globalnej konta od razu zmienia akcje w aplikacji |
| `223bf70` | NAP-30 | atrapa strumienia zdarzeń w teście konta (test się wywracał po `bcd8b82`) |
| `2b25f8f` | NAP-24 | start bez sieci z kluczami na urządzeniu: szyfrowanie gotowe od razu, bez paska błędu; zgodność z serwerem sprawdzana po powrocie sieci |
| `8f95358` | NAP-25 | „Zresetuj klucz E2E” pokoju jak w web: uprawnienia, okno, `e2e.resetRoomKey`, rozdanie członkom |
| `4296273` | NAP-25 | po resecie własnych kluczy komunikat o resecie zamiast „Sesja wygasła” |
| `1225a6d` | NAP-25 | test na żywo z oryginalnym klientem web: reset klucza z Darta, web czyta nowy klucz |
| `508c8ff` | NAP-27 | wymiary zaszyfrowanego obrazu po obrocie EXIF także na web |
| `7f3615b` | NAP-31 | `time_picker`, `linear_scale`, `callout`, `conditional`, data i godzina w formacie języka, rozmiar obrazka, szerokość bloku w wiadomości, „Pokaż więcej”, przypięty nagłówek okna aplikacji |
| `fb191fe` | UIK-02 | poprawiane pole okna aplikacji od razu traci błąd |
| `bfef2a3` | UIK-02 | testy zmiany pokoju i zamknięcia konta w trakcie czekania na aplikację |

### NAP-30: uprawnienia na żywo

- **Przyczyna.** Aplikacja nie słuchała `permissions-changed` ani `roles-change` w
  `stream-notify-logged`. Pełne pobranie uprawnień było tylko przy starcie i po połączeniu.
- **Co przychodzi w 9.1.2 (kod serwera i próba DDP na serwerze jednorazowym).**
  - `permissions-changed` dostaje każdy zalogowany: `["updated"|"removed", {_id, roles, …}]`.
  - Nadanie roli globalnej daje tylko `roles-change` `{type: added|removed, _id: rola,
    u: {_id, username}}` bez `scope`, i tylko przy włączonym `UI_DisplayRoles`. `userData`
    ról nie niesie.
  - Rola w pokoju przychodzi w `subscriptions-changed` (pole `roles`), plus `roles-change`
    z `scope: rid`. Tę ścieżkę aplikacja już obsługiwała przez subskrypcję.
- **Poprawka.**
  - `rc_realtime`: subskrypcja obu zdarzeń, parser → `PermissionChanged` i `UserRoleChanged`.
  - `PermissionsCubit` nakłada zmianę jednego uprawnienia na stan i pamięć podręczną, bez
    pełnego pobrania. Zmiany w trakcie trwającego pobrania są buforowane i nakładane na
    jego wynik.
  - `OwnUser` aktualizuje role konta z `roles-change` bez `scope` dla własnego id.
  - `Permissions.userRoles` (role z `OwnUser`) mają pierwszeństwo przed rolami z sesji.
  - Po powrocie sieci zostaje pełne pobranie przy `connected`, więc zgubione zdarzenie
    się nadrabia (test).
- **Dowód.**
  - Testy: `packages/rc_realtime/test/permissions_events_test.dart`, `fixtures_test.dart`
    (prawdziwa ramka), `test/permissions/permissions_cubit_test.dart` grupa „na żywo
    (NAP-30)”, `test/profile/own_user_test.dart`.
  - Na żywo na serwerze jednorazowym (3200), prawdziwe `Account` konta testowego:
    - admin dodał rolę `user` do `pin-message` przez REST, a stan uprawnień konta zmienił
      się, zanim wróciła odpowiedź REST;
    - po przywróceniu stan wrócił tak samo szybko;
    - rola `bot` dodana i zdjęta kontu przez admina od razu zmieniła role konta.

    Skrypt był tymczasowy, nie ma go w repo.

### NAP-24: start bez sieci

- **Przyczyna.** `E2eClient._start` zawsze najpierw pytał serwer o klucze (`fetchMyKeys`).
  Bez sieci kończył błędem, choć klucze leżały na urządzeniu.
- **Poprawka (`packages/rc_e2ee/lib/src/client.dart`).**
  - Przy błędzie sieci (każdy `RcException` poza `RcUnauthorized`) z kluczami lokalnymi
    stan od razu przechodzi w `ready` (albo `savePassword`), a sprawdzenie u serwera czeka.
  - Przy następnym `start()` (po powrocie sieci) klucze są porównywane z serwerem:
    - ten sam klucz publiczny: zostają;
    - inny (zmienione hasło, reset z innego urządzenia) albo brak (usunięte): klucze
      lokalne są kasowane i start idzie od nowa, czyli do pytania o hasło.
  - Uszkodzony wpis w magazynie (`E2eFormatException`) liczy się jak brak kluczy lokalnych.
    Kończy się pytaniem o hasło, a nie nadpisaniem kluczy na serwerze.
- **Dowód.** `packages/rc_e2ee/test/keys_test.dart` grupa „start bez sieci z kluczami na
  urządzeniu (NAP-24)”: 9 testów, 4 nie przechodzą na starym kodzie.

### NAP-25: reset klucza pokoju i komunikat po resecie własnych kluczy

- **Jak w web 9.1.2.** Reset jest w oknie „Wyłącz szyfrowanie” tylko przy `canResetRoomKey`:
  - E2E włączone;
  - klucze konta gotowe;
  - rozmowa bezpośrednia albo uprawnienie `toggle-room-e2e-encryption`;
  - pokój bez gotowego klucza (NOT_STARTED, DISABLED, ERROR, WAITING_KEYS).

  Potem okno potwierdzenia i komunikat. Serwer (`e2e.resetRoomKey`) wymaga
  `toggle-room-e2e-encryption` i dopisuje członków z kluczem do `usersWaitingForE2EKeys`.
- **Poprawka.**
  - `E2eRoomSession.resetRoomKey` działa też bez klucza pokoju (czekam na klucz, błąd).
  - `E2eeCubit.resetRoomKey`, `canResetRoomKey`, opcja w oknie wyłączania, okno
    potwierdzenia.
  - Menu nagłówka pokoju pokazuje się też wtedy, gdy wolno tylko zresetować klucz (jedna
    linia w `room_header.dart`).
- **Reset własnych kluczy.** `users.resetE2EKey` wylogowuje wszystkie sesje, więc aplikacja
  dostawała 401 i pokazywała „Sesja wygasła”. Teraz `SessionState.keysReset` daje komunikat
  „Klucze szyfrowania zostały zresetowane… Zaloguj się ponownie.”
- **Dowód.**
  - Testy: `packages/rc_e2ee/test/rooms_test.dart`, `test/e2ee/e2ee_room_test.dart` grupa
    „reset klucza pokoju (NAP-25)” (7 testów, także 320 px i 200%), `test/app/app_test.dart`.
  - Na żywo z oryginalnym klientem web 9.1.2 (`packages/rc_e2ee/test/live_e2e_web_test.dart`,
    serwer z E2EE, druga strona to kod klienta web w przeglądarce bez okna):
    - po resecie z Darta pokój ma nowy `e2eKeyId`;
    - Dart rozdaje klucz, web go przyjmuje i czyta wiadomość zaszyfrowaną nowym kluczem;
    - Dart dalej czyta starą historię.

    Przeszło dwa razy z rzędu.
- **Znalezione w web.** Po zmianie klucza klient web woła `e2e.acceptSuggestedGroupKey`
  dwa razy. Przyjmuje sugerowany klucz przy każdej zmianie listy subskrypcji, a filtr
  `E2ESuggestedKey && !E2EKey` jest asynchroniczny. Drugie wywołanie dostaje 400
  `error-no-suggested-key-available` i zostawia nieobsłużoną obietnicę. Test dopuszcza
  tylko ten błąd po resecie; przed resetem dalej wymaga zera błędów.

### NAP-27: wymiary obrazu po obrocie EXIF

- **Ustalenie.**
  - Serwer liczy `image_dimensions` zwykłych plików sam (sharp, zamienia wymiary przy
    orientacji ≠ 1).
  - Aplikacja liczy wymiary tylko dla plików szyfrowanych (`readImageSize`).
  - Na desktopie i telefonie `ImageDescriptor.encoded` w silniku 3.50.3 już zwraca wymiary
    po obrocie (sprawdzone: JPEG 4×2 z orientacją 6 daje 2×4). Dopisanie własnej zamiany
    dałoby podwójny obrót, więc zostało wycofane.
  - Na web `ImageDescriptor.encoded` nie podaje wymiarów (`UnsupportedError`).
- **Poprawka.** Na web wymiary z dekodowanej klatki (`instantiateImageCodec`), które
  przeglądarka podaje po obrocie.
- **Dowód.** `test/e2ee/image_size_exif_test.dart`: orientacje 1, 3, 6 i 8 w obu ścieżkach.

### NAP-31: bloki aplikacji (wzór: fuselage-ui-kit i klient web 9.1.2)

- **Model (`rc_core`).**
  - `UiKitTimePicker` (`time_picker` i `timepicker`).
  - `UiKitLinearScale`: domyślnie 0–10, najwyżej 100 przycisków jak `MAX_ITEMS`.
  - `UiKitCallout` z rodzajem i przyciskiem.
  - `conditional` rozwijany przy odczycie: zostaje, gdy `when.engine` nie ma albo zawiera
    `rocket.chat` (jak web z `engine: 'rocket.chat'`).
- **Widok (`rc_ui`).**
  - **Data:** krótki format języka (`24.12.2026`, `12/24/2026`), jak pole daty
    przeglądarki. Do aplikacji dalej idzie `rrrr-mm-dd`.
  - **Godzina:** format języka i urządzenia (12/24 h). Okno wyboru godziny, wartość `HH:mm`,
    strefa za godziną.
  - **Skala:** małe zwarte przyciski (`RcButton.compact`). Wybrany jest główny, przy błędzie
    pola wszystkie czerwone. Wartość idzie jako tekst, jak w web. Opisy nad i pod rzędem.
  - **Callout:** ramka i ikona w kolorze rodzaju z motywu, tytuł, tekst, pod nimi przycisk
    (jak `rcx-callout__wrapper`).
  - **Actions:** ponad 5 elementów, reszta po „Pokaż więcej”.
  - **Obraz:** własny rozmiar, najwyżej 360 wysokości i szerokość bloku, ramka i promień jak
    w web. W wiadomości od początku wiersza, w oknie na środku.
  - **Szerokość w wiadomości:** bloki najwyżej na szerokość bloku wiadomości (368, ta sama
    zmienna co podgląd linku w web).
  - **Okno aplikacji:** tytuł i znak aplikacji stoją, przewija się treść
    (`RcModal.header`, bez niego okno działa jak dotąd).
  - **Pole wyboru i daty:** rośnie z tekstem zamiast go ucinać.
- **Dowód.**
  - Testy:
    - `packages/rc_core/test/uikit_commands_test.dart`;
    - `packages/rc_ui/test/uikit/rc_uikit_blocks_test.dart`, grupa „NAP-31”: 15 testów,
      w tym klawiatura i 320 px przy 200% w obu profilach;
    - `packages/rc_ui/test/components/rc_modal_test.dart` (przypięty nagłówek);
    - `test/uikit/app_surfaces_test.dart` (nagłówek okna aplikacji);
    - `test/room/content/uikit_content_test.dart` (szerokość w wiadomości).
  - Goldeny:
    - wiersz „NAP-31” w `rc_uikit_blocks` w 5 motywach, desktop i dotyk;
    - osobno 320 px z tekstem 200% (desktop i dotyk) oraz fokus z klawiatury na skali;
    - odświeżone goldeny okien aplikacji i „komend i bloków” po zmianie szerokości.

### UIK-02

- **Błąd pola.** W web 9.1.2 błąd znika dopiero przy następnej odpowiedzi aplikacji
  (`updateValues` nie rusza `errors`). Tu znika przy zmianie tego pola, błędy innych pól
  zostają, a fokus zostaje w polu. Testy: `uikit_views_test.dart`, `app_surfaces_test.dart`.
- **Zmiana pokoju w trakcie czekania.** Cubit wiadomości jest zamykany i nie wysyła stanu.
  Odpowiedź aplikacji (np. okno) i tak się otwiera, bo okna należą do konta, jak w web.
  Zamknięcie konta w trakcie czekania i po czasie oczekiwania nie rzuca. Kod już to
  obsługiwał, dopisałem testy (`uikit_cubit_test.dart`, wcześniej był
  `uikit_views_test.dart` „odpowiedź po zamknięciu konta nie rzuca”).
- **Okna z klawiatury.** Pokrywają je istniejące testy (Esc, Tab w oknie, powrót fokusu)
  oraz nowe: Tab i Enter na skali, golden z fokusem.

## 2. Wyniki testów

- `tool/check.sh --golden`: **OK, wszystkie kroki** (format, analyze, testy 7 pakietów z
  goldenami).
- `tool/check.sh --live` (`RC_URL` serwera testowego 3000, `RC_TEST_PASSWORD`, `RC_E2E_*`
  serwera z E2EE): wszystko przeszło poza dwoma miejscami:
  - `live_e2e_web_test.dart` za pierwszym razem: brak `node` w `PATH`. Z `RC_E2E_NODE`
    (Node 24) przechodzi, także z nowym scenariuszem NAP-25.
  - `test/e2ee/live_e2e_test.dart` „plik w pokoju szyfrowanym przez konto aplikacji”:
    403 przy pobraniu pliku przez drugiego członka. **Ten sam błąd jest na kodzie sprzed
    moich zmian** (sprawdzone przez przywrócenie plików z `b53b4c0`), więc to nie regresja.
    Na serwerze z E2EE włączone są `FileUpload_ProtectFiles` i
    `FileUpload_Restrict_to_room_members`. Ustawień globalnych nie zmieniałem, przyczyny
    nie dochodziłem.

## 3. Decyzje

- Role z `OwnUser` (z `roles-change`) mają pierwszeństwo przed rolami z sesji logowania.
- Uprawnienie usunięte (`removed`) znika z mapy, więc nikt go nie ma, jak w web.
- Start bez sieci (NAP-24) obejmuje każdy `RcException` poza 401. 401 dalej kończy sesję.
- Reset klucza pokoju jest dostępny tylko wtedy, gdy pokój nie ma gotowego klucza, jak w
  web. Nie dodawałem resetu przy działającym kluczu.
- NAP-27: bez własnego odczytu EXIF. Silnik na desktopie i telefonie już obraca, na web
  liczy przeglądarka.
- NAP-31:
  - data i godzina w formacie języka, nie `Message_DateFormat` serwera. Backlog mówi
    „format języka”, a web pokazuje natywne pole przeglądarki w formacie języka.
  - strefa w `time_picker` pokazana jako nazwa IANA, bo bez nowej zależności nie ma
    krótkich nazw stref;
  - opisy skali nad i pod rzędem, a nie obok, żeby na 320 px nic nie wychodziło poza
    wiadomość;
  - przycisk calloutu pod treścią, jak domyślny układ fuselage;
  - tytuł calloutu łamie się zamiast ucinać (duży tekst);
  - „Pokaż więcej” działa też w banerze aplikacji (web go tam pomija, ale baner w tej
    aplikacji używa tych samych bloków).
- UIK-02: błąd pola znika przy poprawianiu, choć web czeka na odpowiedź aplikacji (lepsze
  dla użytkownika, aplikacja i tak sprawdza przy wysłaniu).
- Zmiany poza zakresem, najmniejsze potrzebne:
  - `RcModal.header` i `RcButton.compact` w `rc_ui/components`;
  - `message: true` i nowe etykiety w `lib/src/room/content/uikit_content.dart`;
  - menu w `lib/src/room/room_header.dart`;
  - `SessionNotices` w `lib/src/app/widgets.dart`, `SessionState.keysReset`.

## 4. Ślady na serwerach

- **Serwer jednorazowy (3200):**
  - utworzone konto `f16a` (adres w domenie `example.invalid`) i kanał `f16-upr`;
  - `pin-message` kilka razy dostało rolę `guest` albo `user`, za każdym razem od razu
    przywrócone do `owner, moderator, admin` (sprawdzone przez `permissions.listAll`);
  - rola `bot` dodana kontu `f16a` i zdjęta;
  - `f16a` był moderatorem w `f16-upr` i przestał.
- **Serwer z E2EE (3100):** testy na żywo tworzą i usuwają własnych użytkowników i pokoje.
  Test pliku, który nie przechodzi niezależnie od zmian, może zostawiać po sobie konta
  `e2e-app-*`.
- **Serwer 3000:** tylko `tool/check.sh --live`.

## 5. Czego nie zrobiłem

- Nie uruchamiałem aplikacji w oknie (Xvfb). NAP-30 sprawdziłem na żywo na prawdziwym
  `Account`, ale bez interfejsu. Nie sprawdziłem na żywo zmiany roli w pokoju: ta ścieżka
  idzie przez subskrypcję i działała już wcześniej. Nie sprawdziłem też zgubionego
  zdarzenia przy zerwanym połączeniu (pokrywa to test pełnego pobrania przy `connected`).
- NAP-24 bez próby na żywo z wyłączoną siecią. Pokrywają go tylko testy jednostkowe.
- Okno resetu klucza pokoju i komunikat po resecie własnych kluczy sprawdzone testami
  widżetów, nie w działającej aplikacji obok web.
- NAP-31 bez porównania z web na emulatorze aplikacji (`docs/raporty/f14-aplikacje/emu/`):
  wygląd odwzorowany z kodu i CSS klienta web 9.1.2.
- `RcButton` małego rozmiaru ma stałą wysokość, więc przy tekście 200% etykieta jest
  lekko ucięta od dołu (widać na goldenach 320 px). To komponent wspólny, poza zakresem.
- Nie wyjaśniłem 403 w teście pliku na serwerze z E2EE (p. 2).
