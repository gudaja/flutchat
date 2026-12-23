# f9-ekrany-wejscia: logowanie zewnętrzne, rejestracja, reset, zaproszenia, linki, wersja serwera

Gałąź `pc2/f9-ekrany-wejscia`. Ekrany do logiki z wcześniejszych fal (f5-profil, f7-linki):
logowanie przez usługi zewnętrzne, rejestracja, reset hasła, przyjęcie zaproszenia, linki systemowe
w działającej aplikacji, baner wersji serwera i błąd pierwszej synchronizacji. Każdy punkt ma
własny commit z testami zachowania i goldenami.

## Commity

| # | Commit | Punkt |
|---|---|---|
| 1 | `f87ee88` Logowanie zewnętrzne na ekranie logowania (KS-10/KS-11) | 1 |
| 2 | `f71f35c` Rejestracja i reset hasła (KS-07/KS-08) | 2 |
| 3 | `82f5d9b` Ekran przyjęcia zaproszenia (KS-09) | 3 |
| 4 | `98133f5` Linki systemowe w aplikacji (SYS-04) | 4 |
| 5 | `db2527b` Baner wersji serwera nad listą pokoi (KS-12) | 5 |
| 6 | `5e996c5` Błąd pierwszej synchronizacji zamiast kręciołka bez końca | 6 |
| 7 | `93dc708` Poprawki po bramce: styl gwiazdki pola własnego, Uri w harnessie | – |
| 8 | `544cf7a` Okno zgody linku nie znika przy przekierowaniu startowym | 4 (z próby na żywo) |

## Co zrobione

1. **Logowanie zewnętrzne (KS-10/KS-11)**: `lib/src/login/` i `lib/src/external_login/`.
   Przyciski usług OAuth/SAML/CAS pod formularzem (albo zamiast niego, gdy serwer wyłączył
   logowanie hasłem), postęp i błąd logowania, wybór nazwy użytkownika po pierwszym logowaniu,
   drugi składnik (`TwoFactorCard`). `ExternalLoginFactory` tworzy cubit dla serwera;
   `EntrySettingsCubit` czyta ustawienia publiczne (rejestracja, reset, usługi).
2. **Rejestracja i reset (KS-07/KS-08)**: `lib/src/account_access/registration_page.dart`,
   `password_reset_page.dart`, `password_rules.dart`. Rejestracja pokazuje zasady hasła serwera
   na bieżąco (długość, powtórzenia, małe/wielkie litery, cyfra, znak specjalny), pola własne
   z serwera (tekst i lista wyboru), tryb „tylko z sekretnym adresem”, potwierdzenie e-mail
   i ręczne zatwierdzanie kont. Reset hasła nie zdradza, czy konto istnieje. Trasy
   `/rejestracja` i `/reset-hasla`; linki na karcie logowania tylko, gdy serwer na to pozwala.
3. **Zaproszenie (KS-09)**: `invite_flow.dart` (cubit przepływu) i `invite_page.dart`.
   Potwierdzenie obcego serwera, sprawdzenie ważności, „Dołącz” dla zalogowanego, logowanie albo
   rejestracja i automatyczne dołączenie po powrocie, stany nieważne / zablokowany / błąd
   z ponowieniem. Po dołączeniu ekran czeka (do 10 s), aż pokój pojawi się w bazie konta,
   i dopiero wtedy go otwiera. `lib/src/links/server_address.dart`: czytelna etykieta serwera
   (port, ścieżka, `http://` widoczne, IPv6 w nawiasach, punycode bez dekodowania) i wariant bez
   łamania wiersza w środku hosta.
4. **Linki systemowe (SYS-04)**: `link_hub.dart` i `system_links.dart`. Kolejka linków z systemu
   (zimny start i druga kopia), okna zgody dla obcego serwera i logowania z linku, linki do pokoju
   (po id albo nazwie, rozmowy bezpośrednie), do wiadomości (otwiera pokój, w wątku panel wątku),
   zaproszenia, konferencji (zewnętrzna przeglądarka) i powrotu logowania `rocketchat://auth`.
   Bez konta: najpierw logowanie na serwerze z linku, potem link. Zalogowany gdzie indziej:
   komunikat zamiast cichego przełączenia. Okna pojawiają się dopiero po odczycie zapisanych sesji.
5. **Baner wersji serwera (KS-12)**: `lib/src/server_support/server_support_banner.dart` nad listą
   pokoi; tekst i link z danych serwera (tylko http/https), ukrycie do zmiany konta, kolory
   ostrzeżenia/błędu z motywu, czytelne we wszystkich motywach.
6. **Pierwsza synchronizacja**: `lib/src/first_sync/first_sync_gate.dart`. Gdy połączenie na żywo
   czeka na ponowienie zanim przyszły pierwsze dane albo minie 30 s, zamiast kręciołka jest błąd
   z „Spróbuj ponownie” (ponowne połączenie i start synchronizacji) i „Wyloguj”. Dane, które
   przyjdą w czasie błędu, od razu pokazują listę.

Teksty wszystkich ekranów w `lib/l10n/app_*.arb` (polski i angielski).

## Wyniki testów

- `tool/check.sh --live` (`RC_URL=http://127.0.0.1:3000`, hasło testowe z `.env` serwera, bez
  hasła administratora) po ostatnim commicie: **wszystkie kroki OK** (pub get, format, analyze,
  testy flutchat, rc_core, rc_data, rc_e2ee, rc_realtime, rc_rest, rc_ui).
- Testy obszarów (bez goldenów): `test/login` 92 (+1 pominięty), `test/account_access` 87,
  `test/links` 92, `test/server_support` 50, `test/first_sync` 18, `test/external_login` 49
  (+3 live pomijane bez serwera), `test/app` – wszystkie przechodzą.
- Goldeny (`--tags golden`, katalogi `test/login`, `test/account_access`, `test/server_support`,
  `test/first_sync`): 60 przechodzi; nowe wzorce w `goldens/logowanie-zewnetrzne`,
  `goldens/rejestracja-reset`, `goldens/zaproszenie`, `goldens/baner-wersji`,
  `goldens/pierwsza-synchronizacja` (motyw jasny i ciemny, wąskie i szerokie okno).
- Testy regresyjne poprawek sprawdzone na kodzie bez poprawki (padały): zamykanie ekranu resetu
  zaraz po wysłaniu, okno zgody linku usunięte przez przekierowanie.

## Sprawdzenie na żywo (Linux, Xvfb)

Debugowa aplikacja Linux na własnym Xvfb, szyna z `test/helpers/linux_session_bus.conf`, własne
`XDG_RUNTIME_DIR` i `XDG_DATA_HOME`, `FLUTCHAT_SINGLE_INSTANCE=1`. Konta i pokój utworzone na
serwerze testowym: `f9-a-…`, `f9-b-…`, pokój `f9-pokoj-…` z zaproszeniem (hasła losowe, tylko
w plikach tymczasowych, usuniętych po próbie).

- **Link z zimnego startu**: aplikacja uruchomiona z `rocketchat://room?host=127.0.0.1:3000&secure=no&path=channel/general`
  bez zapisanej sesji. Pierwsza próba ujawniła błąd: przekierowanie routera przy starcie usuwało
  okno zgody, a brak odpowiedzi był brany za odmowę i link przepadał (commit `544cf7a`). Po
  poprawce: okno zgody z adresem `http://127.0.0.1:3000` → ekran logowania tego serwera
  z komunikatem „Zaloguj się na …, aby otworzyć link.” → rejestracja → po założeniu konta
  otwiera się pokój `general`. **OK**.
- **Rejestracja**: formularz pokazuje zasady hasła serwera i odhacza je przy pisaniu, błąd
  „Hasło nie spełnia zasad serwera” przy brakującym znaku specjalnym, po poprawnym haśle konto
  `f9-a-…` założone i zalogowane. **OK**.
- **Reset hasła**: dla adresu `f9-b-…@example.com` ekran „Jeśli konto z tym adresem istnieje…”.
  **OK po stronie aplikacji**; serwer testowy nie wysyła poczty (mailpit pusty), a jego ustawień
  nie zmieniałem, więc samego e-maila nie sprawdziłem.
- **Zaproszenie z drugiej kopii**: druga kopia z `rocketchat://invite?…&path=invite/<token>`
  kończy się kodem 0, w pierwszej otwiera się ekran „Zaproszenie… jest ważne” → „Dołącz” →
  otwiera się pokój `f9-pokoj-…` z wpisem o dołączeniu. **OK**.
- **Link do pokoju z drugiej kopii** (zalogowany): przełącza na `general`. **OK**.

## Wstawki we wspólnych plikach

- `lib/main.dart`: `LinkHub(source: kIsWeb ? null : AppLinksSource())` tworzony zaraz po
  rejestracji licencji i przekazywany do `FlutchatApp(links: …)`, żeby link z zimnego startu nie
  przepadł przed pierwszym nasłuchem.
- `lib/src/app/app.dart`: parametr `links`, `RepositoryProvider` dla `ExternalLoginFactory`
  i `LinkHub`, `BlocProvider` dla `InviteFlow`, `builder` z `SystemLinks` nad routerem; aplikacja
  zamyka tylko hub, który sama utworzyła.
- `lib/src/app/router.dart`: trasy logowania, rejestracji, resetu i zaproszenia z
  `lib/src/login/entry_routes.dart`.
- `lib/src/app/routes.dart`: stałe tras `/rejestracja`, `/reset-hasla`, `/zaproszenie`,
  parametry `login`, `sekret`, przekierowanie sesji obejmuje nowe ekrany wejścia.
- `lib/src/rooms/rooms_shell.dart`: `ServerSupportBanner` pod `SessionNotices` i `FirstSyncGate`
  wokół listy pokoi.
- Testy: `test/helpers/fakes.dart` (`FakeAccounts.stubApi`), `test/app/app_test.dart` (linki
  rejestracji/resetu, zaproszenie z logowaniem, link z zimnego startu),
  `test/login/entry_harness.dart`.

## Decyzje

- Ikony usług zewnętrznych bez znaków firmowych (font ikon projektu ich nie ma; nowe zasoby
  wymagałyby licencji); przyciski usług nie są rozciągnięte na całą szerokość karty.
- „Nie pamiętasz hasła?” i „Załóż konto” ukryte, dopóki nie wczytano ustawień serwera albo gdy
  serwer je wyłączył.
- Link do wiadomości otwiera pokój (a w wątku panel wątku); skoku do konkretnej wiadomości na osi
  nie ma, bo ekran rozmowy (`lib/src/room/**`) jest poza zakresem.
- Rejestracja z zaproszenia w trybie „tylko sekretny adres” przekazuje token zaproszenia jako
  sekret; przycisk rejestracji w zaproszeniu jest zawsze, a gdy serwer nie pozwala na rejestrację,
  ekran rejestracji mówi to wprost.
- Baner wersji: treść w kolorze `fontPureBlack` na tłach ostrzeżenia/błędu, bo w ciemnych
  motywach jasna treść na jasnym tle miała kontrast ok. 2:1.
- Pierwsza synchronizacja: błąd po stanie „czeka na ponowienie” przed danymi albo po 30 s.
- Okno zgody zamknięte przez użytkownika (Esc, Anuluj) odrzuca link; okno usunięte przez
  nawigację wraca, a link zostaje w kolejce (rozróżnienie przez `PopScope`).
- Okna zgody linków pokazywane dopiero po odczycie zapisanych sesji, żeby znany serwer nie był
  pytany jak obcy.

## Czego nie zrobiono

- Logowania przez usługę zewnętrzną na żywo w tej fali nie powtarzałem (serwer testowy nie ma
  włączonych usług OAuth; ścieżkę `rocketchat://auth` w WebKitGTK sprawdzał f7-przeglad, tu jest
  pokryta testami widżetów i `app_test`).
- Rejestracji w trybie „tylko sekretny adres” i ręcznego zatwierdzania kont na żywo nie
  sprawdzałem: wymagałoby zmiany globalnych ustawień serwera testowego. Pokryte testami widżetów.
- Wysyłki e-maila resetu nie da się sprawdzić na tym serwerze (brak poczty).
- Brak goldenu okna zgody linku (jest test zachowania i zrzut z próby na żywo, nie zapisany
  w repo).
- Sprawdzenie na żywo tylko na Linuksie; web, Android i macOS nie były uruchamiane.
