# f36 reszta bezpieczeństwa: raport

Zakres: blokada aplikacji (NAP-45, część o blokadzie), certyfikaty (NAP-45, część o certyfikatach),
odtwarzacz za pośrednikiem i `http_proxy` (NAP-45, KS-13) oraz przegląd SYS-02, SYS-03, NOT-02
i NOT-03 na Linuksie i w Chrome. Jest też lista braków na pozostałych platformach.

## Zmiany (commity)

Każda zmiana zachowania ma osobny commit i test, który bez niej nie przechodzi. Sprawdziłem to,
cofając zmianę w `lib/` przy zostawionym teście.

| Commit | Co | Test |
|---|---|---|
| `dfa95418` | Blokada: błąd odczytu magazynu haseł (`AppLockStoreUnreadable`) to co innego niż uszkodzony zapis. Treść zostaje zakryta. Ekran blokady pokazuje opis i przycisk „Spróbuj ponownie”. Odczyt jest ponawiany po powrocie aplikacji na pierwszy plan. Ponowienia nie nakładają się na siebie. | `app_lock_controller_test`, `app_lock_gate_test` |
| `9a9cda5a` | Blokada: przed sprawdzeniem kodu licznik złych prób jest czytany z magazynu. Z dwóch liczników brany jest większy i późniejsza data ostatniej próby. Inny skrót kodu w magazynie (kod zmieniony w innej karcie) oznacza przyjęcie zapisu z magazynu. Błąd odczytu: zostaje licznik z pamięci. | `app_lock_controller_test` |
| `a7bbacf9` | Blokada: gdy zapis licznika się nie uda, próba i tak liczy się w pamięci. Ekran mówi, że licznika nie zapisano. Kolejne sprawdzenie najpierw ponawia zapis, a bez udanego zapisu czeka co najmniej `unsavedPause` (30 s). | `app_lock_controller_test` |
| `e4bb8418` | „Nie pamiętam kodu”: `SecureSessionStore.delete()` nie połyka już błędu (`SessionDeleteFailed`, interfejs `DeletionAware`). Zostaje też zapamiętana sesja, która przy przejściu na zapas w pamięci została w magazynie systemowym. Po wylogowaniu jest jeszcze jedna próba skasowania. Jeśli się nie uda, kod zostaje, a okno pokazuje błąd z przyciskami „Zamknij” i „Spróbuj ponownie”. | `forgot_pin_test`, `secure_session_store_test` |
| `389b1e64` | Certyfikaty: odmowa obowiązuje dla całej pary host:port do końca uruchomienia (`CertificateTrust.decline/isDeclined`), a nie tylko dla jednego skrótu. Zdanie można zmienić na ekranie serwera i w ustawieniach: lista „odrzucone w tym uruchomieniu” z przyciskiem „Przejrzyj”. | `certificate_trust_test`, `certificate_ui_test` |
| `64d331f0` | Certyfikaty: zgoda zapisana, gdy certyfikat był jeszcze ważny, a dziś jest po terminie: pytanie wraca z tytułem i opisem, że certyfikat wygasł po udzieleniu zgody (daty zgody i wygaśnięcia). Zgoda na certyfikat już przeterminowany w chwili zgody nie pyta przy każdym starcie. | `certificate_trust_test`, `certificate_ui_test` |
| `8e1cf89a` | Certyfikaty: cofnięcie zgody oraz zmiana albo usunięcie urzędu lub certyfikatu klienta zrywa otwarte połączenia z tym serwerem (strumień `revocations`, śledzenie gniazd w `TrustHttpOverrides`). Działa także dla WebSocketu i połączeń przez pośrednika. | `certificate_tls_test` (prawdziwy TLS na 127.0.0.1) |
| `9dcce503` | Certyfikaty przez `HTTPS_PROXY`: tylko komunikat (decyzja niżej). Ekran certyfikatów serwera i ustawienia mówią, że przez pośrednika własny urząd i certyfikat klienta nie działają. | `certificate_tls_test` (`connectionUsesProxy`), `certificate_ui_test` |
| `5b73e83a` | Odtwarzacz: `stream-lavf-o=http_proxy=` w opcjach mpv, więc `http_proxy` ze środowiska nie przejmuje ruchu do 127.0.0.1. Lokalny pośrednik obsługuje teraz także zwykłe http. | `player_proxy_test` (prawdziwy mpv z `http_proxy`), `media_relay_test` |
| `16735c1c` | Odtwarzacz: nieudany start lokalnego pośrednika daje komunikat i przycisk „Spróbuj ponownie”. Nigdy nie ma bezpośredniego połączenia mpv z serwerem. Po nieudanym starcie pośrednik da się uruchomić ponownie. | `media_player_test`, `media_relay_test` |
| `b4c09d24` | Web: bez bezpiecznego kontekstu (http inny niż localhost) magazyn haseł jest niedostępny (`window.isSecureContext`). Blokady nie da się wtedy włączyć, a sesje są tylko w pamięci, zamiast się wywracać przy zapisie. | próba w Chrome (niżej) |
| `babc9c23` | Linux: zwrócenie uwagi ustawia też `urgent` w `com.canonical.Unity.LauncherEntry` (dok), a fokus okna je zdejmuje. Na Waylandzie GTK3 pomija podpowiedź urgency okna. | `integration_test/linux_notifications_test.dart` („zasobnik”) |
| `a7468af2` | Skrypt próby w Chrome dla powiadomień w prawdziwej aplikacji (`test/helpers/web_app_notifications_check.py`). | sam jest próbą |
| `2ff31b23` | Web: powiadomienia w języku aplikacji. Atrybut `lang` był zawsze „pl”, bo setter nikt nie wołał. Teraz `NotificationTexts.language` jest brany przy starcie i przy zmianie języka. | `notification_texts_language_test` |

Nowe teksty są w `app_pl.arb` i `app_en.arb`: `appLockUnreadable`, `appLockStillUnreadable`,
`appLockCounterUnsaved`, `appLockForgotFailedTitle`, `appLockForgotFailed`, `certExpiredTitle`,
`certExpiredIntro`, `certSettingsDeclined`, `certReview`, `certReviewLabel`,
`certProxyUnsupported`, `certProxyShort`, `mediaRelayFailed`. Zmienione: `certAppliesToNew`
(zmiany działają od razu i zrywają połączenia) i `appLockUnavailable` (wzmianka o https
w przeglądarce).

### Pliki poza listą zakresu

- `lib/src/app/app.dart`, jedna linia: `AppLockGate` dostaje `sessionStore`, żeby „Nie pamiętam
  kodu” wiedziało o nieskasowanych sesjach. Bez tego punktu 1(d) nie da się podłączyć.
- `lib/src/room/content/player_options_io.dart`, opcje mpv (`stream-lavf-o`). Leży w tym samym
  katalogu co `media_*` i należy do odtwarzacza. Lista zakresu wymienia tylko wzorzec `media_*`.

## Wyniki testów

| Co | Wynik |
|---|---|
| `tool/check.sh --live --golden` (serwer testowy przez `RC_URL`, bez serwera E2EE, więc testy `live-e2e` same się pominęły) | **OK**, wszystkie kroki: pub get, format, analyze, testy 7 pakietów, w tym goldeny |
| Nowe testy jednostkowe i widżetów | OK. Każdy pada bez swojej zmiany w `lib/` (błąd kompilacji albo zły wynik) |
| `player_proxy_test` (prawdziwy `mpv` z `http_proxy` wskazującym na podstawiony pośrednik) | OK. Bez opcji pośrednik dostaje `GET http://127.0.0.1:…`, czyli zjawisko z zamówienia zachodzi naprawdę |
| `integration_test/linux_notifications_test.dart --plain-name zasobnik` (Xvfb, własna szyna z `linux_session_bus.conf`) | OK: zdarzenia LauncherEntry `urgent` false → true → false. Bez zmiany w runnerze: TimeoutException |
| Próba blokady w headless Chrome (`test/helpers/web_app_lock_check.py`, aplikacja `integration_test/web_app_lock_app.dart`) | 14/14 OK (niżej) |
| Próba powiadomień w headless Chrome w prawdziwej aplikacji (`test/helpers/web_app_notifications_check.py`) | 6/6 OK (niżej) |
| Próba na żywo na Linuksie (Xvfb, `linux_live_session.sh`, podstawiona szyna pulpitu, tymczasowe konta i pokój, na koniec usunięte) | OK (niżej) |

### Blokada w Chrome (punkt 1(e))

Kontekst bezpieczny `http://127.0.0.1` i niebezpieczny: ta sama aplikacja pod nazwą spoza
localhost (`--host-resolver-rules`).

- Odświeżenie strony: blokada zostaje, licznik złych prób i czas oczekiwania przeżywają
  odświeżenie.
- Druga karta: złe próby z obu kart sumują się. Druga karta nie dostaje wolnych prób, a dobry
  kod w drugiej karcie w czasie oczekiwania nie odblokowuje.
- Kontekst niebezpieczny: `available=false`, włączenie blokady jest odmówione, sesja zostaje
  tylko w pamięci, nic się nie wywraca.
- Na kodzie sprzed zmian ta sama próba pada w 4 miejscach: druga karta miała wolne próby (licznik
  3 zamiast 4+), dobry kod w drugiej karcie odblokował i wyzerował licznik, odświeżenie gubiło
  licznik, a w kontekście niebezpiecznym było `available=true`.

### Linux na żywo (punkt 4)

- Powiadomienie `org.freedesktop.Notifications.Notify`: akcja domyślna „Otwórz”, kategoria
  `im.received`, dźwięk. Akcji odpowiedzi nie ma.
- LauncherEntry: licznik 1, `urgent` przy oknie w tle. Bit urgency w `WM_HINTS` jest ustawiony,
  gdy okno jest schowane.
- Wywołanie akcji domyślnej: okno się pokazuje, otwiera się właściwy pokój, licznik spada do 0,
  urgency znika.
- Ikona w zasobniku zarejestrowana (StatusNotifierItem).

### Chrome, prawdziwa aplikacja (punkt 4)

Logowanie na tymczasowe konto i wiadomość od drugiego konta przy ukrytej karcie:
- jest powiadomienie;
- nie ma akcji odpowiedzi;
- tytuł karty to „(N) flutchat”;
- kliknięcie skupia kartę i otwiera `/pokoj/<id>`;
- po wejściu tytuł wraca do „flutchat”.

## Decyzje

1. **2(d) tylko komunikat.** Własny urząd i certyfikat klienta przez `HTTPS_PROXY` wymagałyby
   własnego tunelu CONNECT z TLS na wierzchu, w kodzie bezpieczeństwa i z obsługą uwierzytelniania
   pośrednika. To nie jest proste ani łatwe do zrobienia bezpiecznie. Jest za to czytelny
   komunikat na ekranie certyfikatów serwera i krótka linia w ustawieniach przy serwerach, które
   idą przez pośrednika. Przypięta zgoda na certyfikat przez pośrednika działa dalej
   (`badCertificateCallback`).
2. **Zwykłe http też przez lokalnego pośrednika.** Wcześniej http szedł do mpv bezpośrednio.
   Teraz cała ścieżka jest jedna, a mpv łączy się tylko z 127.0.0.1. Dzięki temu „nigdy
   bezpośrednio” obowiązuje bez wyjątków.
3. **Wyścig dwóch kart.** Dwie próby wysłane naprawdę jednocześnie mogą obie liczyć od tej samej
   wartości, więc licznik wzrośnie o 1 zamiast o 2. Magazyn nie ma operacji atomowej. To najwyżej
   jedna dodatkowa próba na wyścig, a nie seria darmowych prób, jak było.
4. **Udane odblokowanie w innej karcie nie zeruje naszego licznika w pamięci** aż do naszego
   udanego odblokowania. To podejście zachowawcze.
5. **Web: zapis blokady przy błędzie odszyfrowania.** `flutter_secure_storage` na web zwraca
   wtedy null, więc ktoś z dostępem do `localStorage` może usunąć blokadę. Tego nie da się
   naprawić w aplikacji (klucz leży obok danych). Zapisuję to jako ograniczenie.
6. **„Nie pamiętam kodu”**: jeśli magazyn systemowy nigdy nie działał (sesje tylko w pamięci),
   kasowanie jest uznane za udane. Jeśli działał i sesja tam została, błąd jest zgłaszany.
7. **Linux, `desktop-entry` w powiadomieniu.** Próba dodania podpowiedzi się nie udała:
   `flutter_local_notifications` nie eksportuje klas podpowiedzi, a importu z `src/` nie
   używam. GNOME i tak wiąże powiadomienie z aplikacją po PID nadawcy.
8. **Linux, szybka odpowiedź.** Brakuje jej. Wymaga akcji z polem tekstowym i nasłuchu
   `NotificationReplied` po D-Bus (bezpośrednia zależność `dbus`, a nowe zależności są
   zabronione). Obsługuje to też tylko część serwerów powiadomień (KDE). Zostaje jako brak.

## Punkt 4: tabela platform

Legenda: **sprawdzone** = uruchomione w tym zadaniu; **w kodzie** = jest implementacja, ale
w tym zadaniu nie była skompilowana ani uruchomiona na tej platformie.

| Funkcja | Linux (X11) | Web (Chrome) | Windows | macOS | Android | iOS |
|---|---|---|---|---|---|---|
| NOT-02 powiadomienie systemowe | sprawdzone | sprawdzone (tylko przy otwartej karcie, bez service workera) | w kodzie (toast) | w kodzie | w kodzie, tylko gdy proces żyje (brak pusha) | w kodzie, tylko gdy proces żyje (brak APNs) |
| NOT-02 kliknięcie → pokój | sprawdzone | sprawdzone | w kodzie | w kodzie | w kodzie | w kodzie |
| NOT-03 szybka odpowiedź | **brak** (decyzja 8) | **brak** (wymaga service workera i `showNotification` z akcjami) | w kodzie (pole tekstowe w toaście) | w kodzie (kategoria z odpowiedzią) | w kodzie (RemoteInput), tylko gdy proces żyje | w kodzie, tylko gdy proces żyje |
| SYS-02 licznik | sprawdzone (LauncherEntry, zasobnik) | sprawdzone (tytuł karty) | w kodzie (nakładka paska zadań) | w kodzie (plakietka docku) | w kodzie (`app_badge_plus`), bez pusha nie w tle | w kodzie, bez pusha nie w tle; plakietka przed zgodą na powiadomienia nie działa |
| SYS-03 zwrócenie uwagi | sprawdzone (urgency X11 + `urgent` w LauncherEntry) | **brak** poza licznikiem w tytule (przeglądarka nie daje API) | w kodzie (miganie okna) | w kodzie (`requestUserAttention`) | nie dotyczy | nie dotyczy |

Braki do zapisania w planie:
- **Windows**:
  - nic nie było skompilowane ani uruchomione;
  - runner nie ma kanału `flutchat/desktop`, którego Linux i macOS używają do zwrócenia uwagi i licznika; trzeba sprawdzić, czy ścieżka przez wtyczki to pokrywa.
- **macOS**:
  - nic nie było skompilowane ani uruchomione;
  - plakietka, `requestUserAttention` i odpowiedź z powiadomienia są tylko w kodzie.
- **Android i iOS**:
  - brak pusha (Firebase/APNs), więc nie ma powiadomień, licznika ani odpowiedzi przy zamkniętej aplikacji;
  - wszystko działa tylko przy żywym procesie;
  - na iOS licznik przed zgodą na powiadomienia nie działa.
- **Web**:
  - nie ma service workera, więc nie ma szybkiej odpowiedzi ani powiadomień przy zamkniętej karcie;
  - w Chrome na Androidzie `new Notification()` rzuca wyjątek, więc tam trzeba `ServiceWorkerRegistration.showNotification`.
- **Linux, Wayland**:
  - nie był sprawdzony na żywo;
  - podpowiedź urgency okna jest pomijana, więc zostaje tylko `urgent` w LauncherEntry;
  - kliknięcie może nie podnieść okna, bo brak tokenu aktywacji;
  - nie ma odpowiedzi na `Query` LauncherEntry, więc dok uruchomiony później nie zobaczy licznika do następnej zmiany.

## Co można odhaczyć

- **NAP-45**: wszystkie punkty. Certyfikat przez pośrednika jest tylko w formie komunikatu
  (decyzja 1).
- **NOT-02**: na Linuksie (X11) i w web sprawdzone. Pozostałe platformy według tabeli: w kodzie,
  bez uruchomienia.
- **SYS-02**: tytuł karty (web) i Linux sprawdzone. Dok macOS, nakładka Windows i ikona z pusha
  na telefonach nie są sprawdzone, a pusha nie ma. Pozycji jako całości nie odhaczałbym.
- **SYS-03**: Linux X11 sprawdzone. macOS i Windows tylko w kodzie.
- **NOT-03**: nie. Brak na Linuksie i w web, reszta tylko w kodzie.

## Czego nie sprawdziłem

- Windows, macOS, Android i iOS: nic nie było uruchomione (brak tych systemów w tym zadaniu).
- Linux na Waylandzie na żywo (tylko Xvfb, X11).
- Odtwarzacz z `http_proxy` w samej aplikacji z libmpv. Sprawdziłem `mpv` z linii poleceń na tych
  samych bibliotekach (test `player_proxy_test`), a opcja trafia do libmpv tą samą drogą
  (`setProperty`).
- Zmiana `isSecureContext` na web jest sprawdzona tylko próbą w Chrome. Bramka nie uruchamia
  testów w przeglądarce.
- Certyfikaty przez prawdziwy pośrednik z TLS do serwera z własnym urzędem: tylko test
  `connectionUsesProxy` i komunikat. Tunelu nie ma (decyzja 1).
- Serwer E2EE: bramka `--live` przeszła bez niego, więc testy `live-e2e` się pominęły. Ta zmiana
  E2EE nie dotyka.
