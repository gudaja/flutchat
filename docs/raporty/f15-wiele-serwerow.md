# f15-wiele-serwerow: kilka kont i serwerów naraz (KS-06)

## Projekt (przed kodem)

Najprostszy wariant, który spełnia zlecenie i nie rusza ekranów spoza zakresu.

**Właściciel kont: `SessionCubit`.** Trzyma uporządkowaną listę wpisów konta (`AccountEntry`: sesja,
otwarte `Account` albo stan „token odrzucony” / „nie dało się otworzyć”) i klucz aktywnego konta.
`SessionState.account` to nadal **aktywne** konto, a `status` opisuje aktywny wpis. Dzięki temu
wszystkie ekrany, które dziś czytają `context.select<SessionCubit, Account?>`, działają bez zmian i
przy przełączeniu budują się od nowa (są kluczowane kontem). Nowe operacje: `activate`, `startAdding`,
`cancelAdding`, `logOutAccount(key)`, `reorder`. Start: ostatnio używane konto otwiera się od razu,
pozostałe po nim, po kolei, w tle.

**Co ma każde konto osobno** (bez zmian w składaniu konta, bo już było kluczowane `accountKey`):
baza (`accountDatabaseName(accountKey)`), token w magazynie haseł, klucze E2EE
(`SecureE2eKeyStore(accountKey)`), połączenie DDP, klient REST, kolejka wysyłki (`SyncedAccount`),
pamięć plików, szkice. Nowe na konto: centrum powiadomień, auto-away, licznik nieprzeczytanych,
nazwa i logo serwera, ostatni adres w aplikacji, wyciszenie, motyw serwera.

**Co jest wspólne:** okno, zasobnik i licznik na ikonie (suma kont, bez wyciszonych), platforma
powiadomień (już rozdziela odpowiedzi po `accountKey`), kolejka linków, ustawienia urządzenia
(język, motyw globalny, rozmiar czcionki), nawigator.

**Trasy.** Ścieżki zostają. Przy dwóch i więcej kontach adresy ekranów konta dostają parametr
`?konto=<userId>@<host[:port][ścieżka]>`. Przekierowanie najwyższego poziomu:
- adres bez parametru (stary link, `context.go` z ekranu) dostaje parametr aktywnego konta,
- parametr innego otwartego konta przełącza na nie (to samo przy kliknięciu powiadomienia, przycisku
  paska i w przeglądarce „wstecz”), więc konto i adres zmieniają się w jednym przejściu, bez klatki z
  danymi poprzedniego konta,
- parametr nieznanego konta (np. po wylogowaniu) prowadzi do ostatniego adresu aktywnego konta.
Przy jednym koncie parametru nie ma, a dotychczasowe adresy działają jak dawniej. Dodawanie konta
(`adding`) wpuszcza na ekrany serwera i logowania mimo zalogowania.

**Interfejs.** Nowy komponent `RcServerBar` w `rc_ui` (pionowy pasek: logo albo litery, liczba
wzmianek, kropka nieprzeczytanych, znacznik aktywnego, przeciąganie, „+”). `RoomsShell` pokazuje go po
lewej na szerokim oknie od drugiego konta; na wąskim oknie nad górnym paskiem jest nazwa serwera, która
rozwija listę kont. Skróty Ctrl+1…9 (⌘ na Apple), menu konta: wycisz, motyw serwera, wyloguj.

**Motyw serwera (THM-04, WYG-24).** Lokalny wybór per `ServerKey`, ważniejszy od globalnego;
przełączenie konta zmienia motyw płynnie (animacja motywu `MaterialApp`). Przy kilku kontach
synchronizacja wyglądu z serwerem nie przenosi już motywu jednego konta na serwer drugiego.

## Co zrobione

- **Sesja (KS-06).** `SessionCubit` trzyma listę kont (`accounts`, `activeKey`). Każde konto ma
  własną bazę, tokeny, klucze E2EE, połączenie i kolejkę wysyłki, bo wszystko było już kluczowane
  `accountKey`. Przy starcie ostatnio używane konto otwiera się od razu, a pozostałe po kolei w tle
  (stan `opening`, kafel bez wyboru). Do tego: dodanie, przełączenie, kolejność, wylogowanie jednego
  konta (pozostałe działają), usunięcie konta, odrzucony token jednego konta (stan `rejected`,
  znak na pasku i komunikat) oraz brak połączenia jednego serwera (znak `offline` na pasku).
- **Interfejs.**
  - Komputer i szerokie okno: `RcServerBar` (nowy komponent w `rc_ui`) od drugiego konta. Kafel
    pokazuje logo serwera albo literę, pigułkę wzmianek 99+, kropkę nieprzeczytanych oraz znak
    wyciszenia, braku połączenia, wygaśnięcia albo otwierania. Kolejność zmienia się
    przeciąganiem myszą; na dotyku przytrzymanie otwiera menu. Menu konta otwiera prawy
    przycisk, Shift+F10 albo klawisz menu.
  - Wąskie okno i telefon: `ServerSwitcherHeader`, czyli nazwa serwera nad listą pokoi i
    rozwijana lista kont.
  - Skróty Ctrl+1…9 (⌘ na Apple). Przełączenie wraca do ostatniego adresu konta i zachowuje szkic.
    Ekran konta z innym parametrem `konto` nie rysuje się ani przez jedną klatkę (bez
    „mignięcia”).
  - „Dodaj konto” jest też w menu awatara, bo przy jednym koncie paska nie ma. Ekrany wejścia
    przy dodawaniu mają „Wróć do kont” i obsługują Esc.
- **Powiadomienia i pulpit.**
  - Osobne `NotificationCenter` i auto-away dla każdego konta.
  - Wspólny licznik w zasobniku i na ikonie, bez kont wyciszonych.
  - Tytuł powiadomienia ma nazwę serwera. Przy powtórzonej nazwie, np. domyślnym „Rocket.Chat”,
    dochodzi adres, a na tym samym serwerze także użytkownik.
  - Dotknięcie powiadomienia otwiera właściwe konto i pokój.
  - Wyciszenie serwera wyłącza dźwięk i baner, licznik na kaflu zostaje.
- **Linki.** Link systemowy i adres web trafiają do konta z właściwego serwera. Nieznany serwer
  proponuje dodanie konta, nie zastąpienie obecnego. Okno zgody zostało bez zmian. Parametr
  `?konto=` dochodzi tylko przy dwóch i więcej kontach, więc stare adresy przy jednym koncie
  działają bez zmian.
- **THM-04.** Motyw serwera wybiera się w menu konta: „Jak globalnie”, systemowy, jasny, ciemny,
  wysoki kontrast, czarny.
- **NAP-15.** Te miejsca idą teraz za `Account.me`:
  - `NotificationCenter.ownUsername`;
  - `content_body` (podświetlenie własnych wzmianek);
  - `message_meta` („Ty” w reakcjach);
  - `room_page`;
  - `composer_bar` (nazwa z chwili otwarcia pokoju).
- **Oszczędność.** Pokoje i ich obserwacje istnieją tylko dla aktywnego konta: `RoomsShell` jest
  kluczowany kontem, a konta w tle mają tylko listę pokoi z bazy dla licznika i powiadomień. Po
  przełączeniu czyszczona jest pamięć obrazów Fluttera (`imageCache`).

## Wyniki testów

| Sprawdzenie | Wynik |
|---|---|
| `tool/check.sh --live --golden` (RC_URL, RC_E2E_*, node 24) | format, analyze, testy 6 z 7 pakietów **OK**; w pakiecie głównym 1 test **BŁĄD**: `test/e2ee/live_e2e_test.dart` „plik w pokoju szyfrowanym przez konto aplikacji” (opis niżej) |
| Pakiet główny bez testów na żywo | wszystkie przechodzą |
| `packages/rc_ui` z goldenami | OK; goldeny paska w 5 motywach × komputer i dotyk (10 plików) |
| Nowe i zmienione testy | `session_cubit_test` (grupa KS-06), `multi_account_test` (16 testów aplikacji z kontami), `server_switcher_test` (znak kafla, logo, nazwa w powiadomieniu), `rc_server_bar_test` (13), testy ustawień, tras, linków, centrum powiadomień, `appearance_sync`, NAP-15 w `content_parts_test` |

Testy dodane po błędach znalezionych na żywo sprawdziłem także bez poprawki: wtedy nie przechodzą.
Dotyczy to NAP-15 oraz stylu liter paska poza Scaffoldem.

**Test E2EE z plikiem (403).** Pobieranie pliku przez drugiego członka pokoju kończy się 403. Na
serwerze 3100 jest włączone `FileUpload_Restrict_to_room_members` (odczytane, nie zmieniane);
ustawił je ktoś inny. Ta gałąź nie zmienia kodu używanego przez test: `rc_rest`, `rc_data`,
`media` i `openAccount` są bez zmian, zmieniony jest tylko `SessionCubit`, którego test nie używa.
W raportach f10 i f13 ten sam test przechodził. W pierwszym przebiegu bramki raz zawiódł też
`rc_data/test/rooms_live_test.dart` (poziom powiadomień pokoju); w drugim przebiegu przeszedł,
a `rc_data` jest bez zmian.

## Na żywo

Aplikacja linuksowa (build debug, Skia) działała na własnym Xvfb. Szyna sesji pochodziła z
`test/helpers/linux_session_bus.conf`, z własnym `XDG_RUNTIME_DIR` i `HOME` oraz gnome-keyring
na tymczasowym pęku, więc sesje są trwałe. Konta i pokoje na serwerach były jednorazowe i na
koniec zostały usunięte. Hasła trafiały do aplikacji przez potok z pliku z prawami 600 i nigdzie
nie zostały wypisane.

| Przypadek | Platforma | Wynik |
|---|---|---|
| Jedno konto: brak paska, stare adresy | Linux | OK |
| Restart: zapisane konto bez logowania | Linux | OK (1, 2 i 3 konta) |
| Dodanie konta z menu awatara (3000 → 3100 E2EE → 3200) | Linux | OK; pierwsze konto działało dalej |
| Start: ostatnie konto od razu, reszta w tle | Linux | OK |
| Ctrl+1 / Ctrl+2 i klik w kafel; powrót do pokoju ze szkicem | Linux | OK (także z kursorem w polu wiadomości) |
| Wzmianka do konta w tle: licznik kafla i baner „#pokój · serwer” | Linux | OK (licznik rośnie, baner pokazany) |
| Baner E2EE tylko na koncie z E2EE (3100, 3200) | Linux | OK; 3000 bez banera |
| KS-16 na 3200 | Linux | OK (szczegóły niżej) |
| NAP-04 na 3200 | Linux | OK (szczegóły niżej) |
| Web, utrata sieci jednego serwera, wysyłka pliku, nagrywanie i wideo w trakcie przełączania, 320 px, tekst 200% | — | **nie sprawdzone na żywo** (tylko testy widżetów) |

**Błędy znalezione na żywo i poprawione (z testami):**
- Przy jednym koncie nie dało się dodać drugiego, bo pasek pojawia się dopiero od drugiego konta.
  Dodałem „Dodaj konto” w menu awatara.
- Dwa serwery z domyślnym logo Rocket.Chat wyglądały na pasku tak samo. Teraz kafel pokazuje
  tylko własne logo serwera (`Assets_favicon_192.url`). Przy powtórzonej nazwie litera pochodzi
  z adresu (`chat.firma.pl` → „firma”, przy adresie IP port bez wspólnego początku), a na tym samym
  serwerze z nazwy użytkownika (pole `RcServerBarItem.mark`).
- Litery kafla miały żółte podkreślenie ostrzegawcze, bo pasek stoi obok Scaffoldu. Teraz tło
  paska to `Material`.
- Powiadomienie mówiło „Rocket.Chat” niezależnie od serwera. Teraz dochodzi adres (patrz wyżej).

**Nie wyjaśnione: zamrożenie aplikacji (Linux).** Dwa razy, z dwoma kontami i po wzmiance
przysłanej przez REST, interfejs przestał reagować przy 0% CPU. Główny wątek czekał na futeksie,
izolat nie odpowiadał na VM service, a gniazdo konta w tle miało nieodczytane dane (Recv-Q). Pod
gdb, z identycznym scenariuszem i seriami wzmianek do obu kont, oraz w późniejszym przebiegu z
trzema kontami zamrożenie się nie powtórzyło, więc nie mam stosu natywnego. Podejrzenia: dźwięk
powiadomienia (osobny odtwarzacz media_kit na każde konto) albo inna wtyczka blokująca wątek
platformy. Nie wiem, czy to skutek wielu kont, czy błąd, który był wcześniej. Do sprawdzenia:
uruchomienie pod gdb z dźwiękiem i bez niego, wspólny odtwarzacz dźwięku dla wszystkich kont.

## Pomiary (Linux, debug, Skia programowo)

- RSS: 785 MB przy dwóch kontach, 803 MB przy trzech kontach (po synchronizacji, bezczynnie).
  Trzecie konto kosztuje około 18 MB. Build debug z programowym renderowaniem, więc liczby
  bezwzględne są zawyżone.
- Ruch w bezczynności (`ss -ti`, liczniki gniazd WebSocket, 90 s): na każdy serwer 60 B
  wysłane i 48 B odebrane, czyli tylko ping DDP. Konta w tle nie odpytują REST w kółko.

## KS-16 i NAP-04 (serwer 3200)

- **NAP-04.** Ustawiłem `Accounts_CustomFields` z dwoma polami: lista wyboru „Dział firmy”
  (wymagana, wartość domyślna, `label`) i tekst „Telefon służbowy” (`minLength` 3, `maxLength` 12,
  `label`). Profil konta 3200 pokazał oba pola z etykietami i listą. Wpisanie „12” dało komunikat
  „Co najmniej 3 znaków” i wyłączyło „Zapisz zmiany”. Ustawienie przywrócone do wartości sprzed
  próby (puste); profil od razu, bez restartu, przestał pokazywać pola.
- **KS-16.** Włączyłem `Accounts_AllowDeleteOwnAccount`. W profilu od razu, bez restartu, pojawił
  się przycisk „Usuń moje konto”. Okno wymagało hasła. Po potwierdzeniu konto 3200 zniknęło z
  paska, aplikacja przeszła na konto 3000, a konta 3000 i 3100 działały dalej. `users.info`
  zwraca błąd, czyli użytkownika na serwerze nie ma. Ustawienie przywrócone (`false`).
  Zmiana ustawień wymagała potwierdzenia hasłem administratora (2FA `password`). Hasło było
  czytane z `.env`, nie wypisywane.

## Decyzje

- Parametr adresu to `?konto=<userId>@<host[:port][ścieżka]>`, tylko przy dwóch i więcej kontach.
- Aktywne konto z odrzuconym tokenem zostaje aktywne i pokazuje logowanie z „Wróć do kont”.
  Konto w tle z odrzuconym tokenem dostaje znak na pasku i komunikat.
- Konto, które nie otworzyło się w tle, znika z listy. Sesja zostaje w magazynie i otworzy się
  przy następnym starcie.
- Ponowne dodanie już otwartego konta tylko na nie przełącza. Formularz dodawania podpowiada
  adres obecnego serwera, żeby można było dodać drugie konto na tym samym serwerze.
- Wyciszenie dotyczy konta (`accountKey`). Wyłącza konto ze wspólnego licznika i z dźwięków, ale
  kafel dalej pokazuje liczby.
- Motyw serwera wybiera się w menu konta, a nie na ekranie preferencji, bo ekran preferencji jest
  poza zakresem plików. Przy kilku kontach synchronizacja wyglądu nie wysyła lokalnego motywu na
  serwer.
- Status i statusy w zasobniku dotyczą aktywnego konta. Auto-away działa dla każdego konta.
- `composer_bar` bierze własną nazwę z chwili otwarcia pokoju. Podświetlenie i reakcje śledzą ją
  na bieżąco.
- Link logowania przy otwartych kontach dodaje konto zamiast je zastępować.
- Logo serwera tylko własne. Litera kafla i nazwa w powiadomieniu rozróżniają serwery o tej
  samej nazwie.

## Czego nie zrobiono

- Próby w przeglądarce (web) na żywo. Ścieżka web (adresy z `?konto=`) jest pokryta testami tras
  i aplikacji, ale w Chrome jej nie uruchamiałem.
- Na żywo nie sprawdziłem: utraty sieci jednego serwera, wylogowania i przełączania w trakcie
  wysyłki pliku, nagrywania, rozmowy wideo i synchronizacji, dwóch kont z tym samym pokojem,
  okna 320 px, tekstu 200% ani obsługi samą klawiaturą poza skrótami. Te przypadki mają testy
  widżetów (`multi_account_test`, `rc_server_bar_test`), ale nie próbę w aplikacji. Na Xvfb bez
  menedżera okien nie dało się zmienić rozmiaru okna.
- Przyczyna zamrożenia opisanego wyżej.
- Pomiar pamięci dla jednego konta w tym samym przebiegu (porównanie jest tylko dla 2 i 3 kont).
- `deleteDecryptedMedia` przy wylogowaniu jednego konta czyści odszyfrowane pliki tymczasowe
  całego procesu, także innych kont. To bezpieczne (pliki odtworzą się z pamięci podręcznej
  szyfrogramów), ale kosztuje ponowne odszyfrowanie.
- Ostrzeżenie drift w buildzie debug o kilku instancjach `RcDatabase`. To fałszywy alarm, bo
  każde konto ma osobny plik, ale go nie wyciszałem.
