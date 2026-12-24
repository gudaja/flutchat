# f40-drobne-interfejsu: drobne usterki interfejsu z f37 (6.3, 6.4, 6.5)

Źródło: `docs/raporty/f37-cala-aplikacja.md`, punkty 6.3–6.5. Wzorzec: oryginalny klient
9.1.2 (`apps/meteor/client`). Każda zmiana zachowania ma test, który bez niej nie przechodzi
(sprawdzone przez cofnięcie poprawki przed zapisem).

## 1. Punkty

| # | Usterka | Stan | Gdzie / test |
|---|---------|------|--------------|
| 1 | Panel wątku: fokus w polu pisania po otwarciu | poprawione | `thread_view.dart` (wstawka w `initState`); `thread_view_test` grupa „fokus po otwarciu panelu” (klawiatura, mysz, wątek wczytany później, dotyk bez fokusu) |
| 2 | Szybkie serce czarne w web | poprawione | `packages/rc_ui/.../rc_typography.dart`: `rcEmojiFamily` w web zwraca „Noto Color Emoji”; `rc_typography_test` |
| 3 | Okna niszczące: domyślny fokus na „Anuluj” | poprawione | 12 okien (usuwanie wiadomości, wylogowanie ×2, usuwanie motywu, porzucenie zmian profilu, wysłanie bez szyfrowania, zapomniany PIN, resety i wyłączenie E2EE, usunięcie konta właściciela, kreator zespołu przy działaniu niszczącym); `test/helpers/focus_helpers.dart` i asercje w 8 plikach testów |
| 4 | Ctrl+K: tekst szukania zostaje po Enter | poprawione | `rooms_shell.dart` `_openFirstResult` → `_clearSearch()`; `app_test`, `room_list_actions_test` |
| 5 | Separator nieprzeczytanych zostaje po własnej wiadomości | poprawione | `room_cubit.dart` (`_readUpTo`, `_clearUnreadAfterOwn`); 2 testy w `room_cubit_test` |
| 6 | Formularz dyskusji: × pokoju nadrzędnego w kolejności Tab | zostawione | patrz decyzje |
| 7 | „Dodaj konto”: pole z adresem poprzedniego serwera | poprawione | `ServerCubit.startNew()` w `AccountSwitcher.startAdding()`; `multi_account_test` |
| 8 | „opuścić grupę” zamiast „kanał prywatny” | poprawione | ARB pl i en (ukrycie, opuszczenie, „Pokój nadrzędny”, en „private rooms”); `test/l10n/slownictwo_test.dart` skanuje wszystkie teksty |
| 9 | Okno wylogowania milczy o kopii historii | poprawione | `logout_risks.dart`: `LogoutRisks.deviceHistory`, `hasDeviceHistory()`; nowy klucz `logoutDeviceHistory`; `room_list_top_bar_test` |
| 10 | Ekran blokady zawsze jasny | nie odtworzone, bez zmian | patrz decyzje |
| 11a | Web: `video-conference.capabilities` bez dostawcy | zostawione | patrz decyzje |
| 11b | Web: powtarzane `/api/apps/*` odrzucane przez CORS | poprawione | `app_actions.dart`: w web po błędzie sieci (nie 4xx/5xx) cubit już nie ponawia; `app_actions_test`; README.md i README.pl.md: wymagania CORS |

## 2. Wyniki testów

- `tool/check.sh --golden`: **OK, wszystkie kroki** (format, analiza, testy 7 pakietów, złote
  próbki) na zatwierdzeniu `0d0ca75a`; później zmieniał się tylko ten raport.
- Złote próbki: 10 plików `test/room/goldens/listy/okna_*.png` odświeżonych; jedyna różnica to
  etykieta „Pokój nadrzędny” (punkt 8).
- Na żywo, Linux (własny Xvfb, szyna z `linux_session_bus.conf`, serwer testowy, własne konta i
  pokoje):
  - punkt 1: tekst wpisany od razu po otwarciu wątku trafia do pola wątku;
  - punkt 2: serce czerwone;
  - punkt 3: przy usuwaniu wiadomości fokus jest na „Anuluj”, Enter niczego nie usuwa;
  - punkt 4: po Ctrl+K, „f18” i Enter pole szukania jest puste;
  - punkt 5: separator znika po własnej wiadomości;
  - punkt 7: „Dodaj konto” otwiera puste pole adresu;
  - punkt 8: „Czy na pewno chcesz opuścić kanał prywatny …?” z fokusem na „Anuluj”;
  - punkt 9: bez kopii brak ostrzeżenia; po włączeniu historii jest ostrzeżenie i przycisk
    „Wyloguj mimo to”;
  - punkt 10: przy ciemnym motywie ekran blokady jest ciemny, zarówno po „Zablokuj teraz”, jak i
    po zimnym starcie z blokadą.
- Na żywo, web (build release z innego źródła niż serwer, headless Chrome):
  - punkt 2: serce w szybkich reakcjach i w reakcji pod wiadomością czerwone;
  - punkt 11: `/api/apps/actionButtons` i `/api/apps/languages` wysłane po razie, bez powtórzeń;
    `video-conference.capabilities` raz, z odpowiedzią 400 (punkt 11a zostawiony).
- Na koniec usunięto utworzone konta, pokój publiczny i kanał prywatny `f40-prywatny`
  (logowanie do usuniętego konta zwraca 401).

## 3. Decyzje

- **Punkt 1, dotyk:** na dotyku bez fokusu, jak w oryginale (`useMessageBoxAutoFocus(!isTouchDevice)`),
  żeby nie wysuwać klawiatury ekranowej. Fokus pojawia się dopiero, gdy wątek jest gotowy:
  panel stawia wcześniej fokus na przycisku wstecz, więc sam `autofocus` nie wystarcza.
  Zmiana w `thread_view.dart` (plik ARC-12) to jedna wstawka w `initState`.
- **Punkt 2, plik poza `lib/src`:** wybór kroju emoji jest tylko w `rc_ui`, więc poprawka jest
  tam. Przyczyna: Inter ma U+2764, więc silnik web brał czarny znak z Inter (U+FE0F nie
  wymusza wersji kolorowej). Teraz w web emoji idą najpierw z Noto Color Emoji. Na innych
  platformach bez zmian.
- **Punkt 3, które okna:** fokus na „Anuluj” tylko w oknach z przyciskiem niszczącym i bez
  pola tekstowego. Okna z polem (zgłoszenie, PIN, hasło, 2FA) zostają z fokusem w polu.
  Okna, które już skupiały „Anuluj” (opuszczenie pokoju, menu pokoju, certyfikaty, UIKit), były
  w porządku.
- **Punkt 4, tylko Enter:** tekst znika po otwarciu pokoju Enterem, jak w oryginale
  (NavBarSearch czyści przy wyborze). Klik w pokój na liście filtr zostawia, bo istniejący
  test wymaga, żeby filtr przetrwał przejście do pokoju; to filtr listy, nie okno szukania.
- **Punkt 5:** oryginał przy wysłaniu woła `clearUnreadMark()`. U nas separator znika po
  własnej, nie systemowej wiadomości, która pojawiła się po pierwszym wczytaniu pokoju i jest
  nowsza od granicy. Własna wiadomość sprzed otwarcia (np. nieudana) separatora nie usuwa.
  Późniejsze cudze wiadomości dostają nowy separator nad sobą.
- **Punkt 6, zostawione:** × jest jedynym sposobem wyczyszczenia pokoju nadrzędnego z
  klawiatury (pole wyboru nie czyści się Backspace). Zadanie pozwala wyjąć go z kolejności Tab
  tylko wtedy, gdy klawiatura ma inną drogę, a jej nie ma. Oryginał w ogóle nie ma tego
  przycisku (RoomAutoComplete).
- **Punkt 7:** pole jest puste i nie ma podpowiedzi z poprzednim serwerem. Poprzedni serwer jest
  już na liście kont, a podpowiedź wymagałaby nowego tekstu i układu. „Zmień serwer” na stronie
  logowania dalej wstawia bieżący adres do poprawki, bo tam to pomaga.
- **Punkt 8:** oryginał mówi „opuścić grupę”. Zgodnie ze zleceniem wszędzie jest „kanał
  prywatny” (en „private channel”). Etykieta pola dyskusji to „Pokój nadrzędny” / „Parent
  room”, bo rodzicem bywa też rozmowa bezpośrednia. Literał „opuścić grupę” zostaje w
  `test/local_search/left_rooms_golden_test.dart`: to tekst testu ARC (poza zakresem), nie
  tekst aplikacji.
- **Punkt 9, czym jest kopia:** ostrzeżenie pokazuje się, gdy zachowywanie historii jest
  włączone, gdy archiwum ma choć jedną wiadomość albo gdy są kopie opuszczonych pokoi. Błąd
  odczytu archiwum ukrywa ostrzeżenie (lepiej nie straszyć niż blokować wylogowanie).
  Ostrzeżenie zmienia przycisk na „Wyloguj mimo to”, tak jak inne ryzyka w tym oknie.
- **Punkt 10, bez zmian:** w testach widżetów (jasny, ciemny, czarny, systemowy przy ciemnym
  systemie) i na żywo ekran blokady ma motyw zapisany na urządzeniu. Zawsze jasnego nie dało się
  odtworzyć. Najpewniej w f37 konto miało motyw „Systemowy”, a system pod Xvfb jest jasny,
  albo motyw zmieniono na innym urządzeniu i ta zmiana dochodzi dopiero po odblokowaniu. To
  jest motyw urządzenia, czyli to, czego chce zlecenie. Wysoki kontrast jest motywem jasnym z
  założenia.
- **Punkt 11a, zostawione:** publiczne `VideoConf_Default_Provider` jest puste także wtedy, gdy
  jest dokładnie jeden dostawca, więc nie mówi, że dostawcy nie ma. Pewną odpowiedź daje
  `video-conference.providers`, ale potrzebuje nowego kontraktu w `rc_core` i `rc_rest`, a to poza
  zakresem. Oryginał też woła capabilities bez warunku, na żądanie. Do backlogu: pytać o
  `providers` (pusta lista → bez capabilities).
- **Punkt 11b:** serwer nie wysyła nagłówków CORS na `/api/apps/*` (router aplikacji jest przed
  warstwą CORS), więc z innego źródła te zapytania zawsze zawodzą, a przeglądarka widzi to jako
  błąd sieci. W web cubit akcji aplikacji po błędzie sieci przestaje ponawiać (także po
  ponownym połączeniu i zdarzeniach `apps`). Odpowiedzi HTTP (404, 500) dalej są ponawiane, bo
  przechodzą CORS. Na innych platformach bez zmian. README opisuje `API_Enable_CORS`,
  `API_CORS_Origin` i zalecenie: web z tego samego źródła co serwer albo przez proxy.

## 4. Czego nie zrobiono / nie sprawdzono

- Separatora nieprzeczytanych (punkt 5) nie sprawdzono na żywo w web, tylko na Linuksie. Logika
  jest w `RoomCubit`, wspólnym dla platform, i ma testy jednostkowe.
- Fokusu wątku na prawdziwym urządzeniu dotykowym nie sprawdzono; jest tylko test widżetu z
  profilem dotykowym.
- Braku powtórzeń `/api/apps/*` po ponownym połączeniu w web nie sprawdzono na żywo (próba
  trwała krócej niż zerwanie połączenia); pokrywa to test `app_actions_test`.
- Punkt 6.3 z f37 „licznik pobranych wiadomości spada po wyjściu z pokoju” nie był w tym
  zleceniu (kod archiwum ARC-12).
- Punkt 11a (capabilities): opisany wyżej, do backlogu.

## 5. Zmiana po scaleniu

Punkt 11b: zapytania wyłącza teraz tylko błąd sieci w kliencie web z innego źródła niż serwer
(`isCrossOrigin`). Wcześniej jedna chwilowa awaria sieci chowała przyciski aplikacji do końca
sesji także w kliencie z tego samego adresu co serwer, gdzie CORS nie działa.
