# f10-ekrany-e2ee: ekrany szyfrowania end-to-end

Gałąź `pc2/f10-ekrany-e2ee`. Logika E2EE z f8 bez zmian, poza jednym rozszerzeniem `E2eeCubit`
(trwałość magazynu kluczy). Ekrany są w `lib/src/e2ee/screens/`, a do wspólnych plików trafiły
tylko małe wstawki (lista niżej).

## Wyniki sprawdzeń

| sprawdzenie | wynik |
|---|---|
| `tool/check.sh --live` (serwer testowy, serwer E2EE przez `RC_E2E_*` i `RC_E2E_NODE` na node 24) | OK, wszystkie kroki: format, analyze, testy 7 pakietów |
| `flutter test --tags golden` (pakiet główny) | 170 OK, w tym nowe goldeny `test/e2ee/goldens/{haslo,pokoj,wiadomosci}` (5 motywów × komputer i dotyk) |
| `flutter test test/e2ee` | 109 OK (2 pominięte: `live-e2e` bez zmiennych) |
| `flutter test test/room test/rooms test/message_lists test/media test/room_create test/thread` | OK |
| `packages/rc_ui`: testy komponentów i wiadomości | OK (nowe testy `titleIcon` i `encryptedLabel`) |
| `flutter analyze`, `dart format` | bez uwag |

## Co zrobiono (E2E-01…E2E-05 i wylogowanie)

Przy każdej pozycji osobno: co potwierdzono na żywo, a co tylko testami. Na żywo: aplikacja
linuksowa (build debug) na własnym Xvfb, z szyną sesji z `test/helpers/linux_session_bus.conf`
i własnymi `HOME`/`XDG_RUNTIME_DIR`, oraz serwer E2EE `http://localhost:3100` z nowym kontem
(`f10ania`, założonym przez API administratora). W tej konfiguracji nie ma Secret Service, więc
klucze są tylko w pamięci, a to akurat pozwoliło sprawdzić ostrzeżenie o nietrwałym magazynie.

### E2E-01 Hasło szyfrowania (baner, okna, menu konta)
- Baner nad listą pokoi dla każdego `E2eState`: `savePassword` (informacja, otwiera okno
  zapisu), `enterPassword` (otwiera okno hasła; przy `wrongPassword` tekst „wygląda na złe”),
  `error` (z „Spróbuj ponownie”), `ready` przy nietrwałym magazynie (ostrzeżenie do zamknięcia).
- Okna:
  - „Zapisz hasło”: hasło pokazane raz, kopiowanie, ostrzeżenie o magazynie w pamięci,
    „Później” i „Hasło zapisane”.
  - „Podaj hasło”: błędne hasło, link do resetu.
  - „Zmień hasło”: puste hasło, znaki spoza Latin-1 i różne powtórzenie.
  - „Resetuj klucze”: ostrzeżenie o skutkach, 2FA hasłem albo kodem.
  - Błędy `E2eeFailure` mają teksty.
- Menu konta ma sekcję „Szyfrowanie end-to-end”, której pozycje zależą od stanu: zapisz,
  podaj, ponów, zmień, resetuj.
- `E2eeCubit` dostał `E2eeStatus.keysPersistent` z `SecureE2eKeyStore.isPersistent`
  (wstawka w `open_account.dart`).
- **Na żywo:**
  - nowe konto pokazuje baner „Zapisz nowe hasło szyfrowania”;
  - okno pokazuje hasło, a „Kopiuj hasło” kopiuje je do schowka (sprawdzone odczytem
    schowka, 12 słów) i wyświetla „Hasło skopiowane do schowka”;
  - okno ostrzega o braku systemowego magazynu haseł;
  - „Hasło zapisane” zamyka okno i pokazuje „Szyfrowanie end-to-end włączone”;
  - potem pojawia się żółty baner o kluczach tylko w pamięci, z zamknięciem;
  - na drugim urządzeniu jest baner „Podaj hasło szyfrowania”; złe hasło daje „Złe hasło
    szyfrowania” w oknie i „wygląda na złe” w banerze, a dobre hasło odblokowuje;
  - menu konta pokazuje „Zmień hasło szyfrowania” i „Resetuj hasło szyfrowania”.
- **Tylko testy:** stan `error` z ponowieniem, zmiana hasła i reset (także z 2FA),
  „Później”, tekst 200% i szerokość 320 px, klawiatura (Enter, Esc), etykiety dla czytników.

### E2E-02 Pokój
- Klucz z podpowiedzią „Zaszyfrowany” w nagłówku (kolor sukcesu z motywu) i za tytułem na
  liście pokoi, także w opisie dla czytnika. Pokazany tylko przy `E2E_Enable` i `encrypted`.
- Włączanie i wyłączanie z menu pokoju (⋮), z oknem potwierdzenia i komunikatem. Zasady jak
  `useE2EERoomAction` w oryginale:
  - rozmowa zawsze, grupa prywatna z `edit-room` i `toggle-room-e2e-encryption`;
  - włączenie tylko w stanie `ready` albo `savePassword`;
  - wyłączenie nie przy `E2E_Force_Encryption_For_Private_Rooms`;
  - kod `error-encrypted-private-rooms-enforced` ma własny tekst.
- Gdy serwer nie przyjmuje wiadomości jawnych, pokój bez dostępu pokazuje zamiast osi rozmowy
  ekrany jak `RoomE2EESetup` w oryginale: „{pokój} jest szyfrowany” z „Zapisz hasło” albo
  „Podaj hasło”, a przy braku klucza pokoju „Sprawdź później” z „Poproś ponownie o klucz”
  (`E2eeCubit.requestRoomKey`).
- **Na żywo:**
  - utworzenie szyfrowanej grupy z aplikacji: klucz jest w nagłówku i na liście;
  - na drugim urządzeniu przed podaniem hasła ekran „tajny-f10 jest szyfrowany / Podaj hasło
    szyfrowania end-to-end, żeby uzyskać dostęp”, po haśle rozmowa.
- **Tylko testy:** włączanie i wyłączanie z menu, ekran „Sprawdź później” z prośbą o klucz,
  brak blokady przy `E2E_Allow_Unencrypted_Messages`, prawa i ustawienia.

### E2E-03 Wiadomości
- Treść zastępcza dla każdego nieczytelnego `E2eMessageState` (czekam na klucz, szyfrowanie
  nie jest gotowe, nieznany klucz, uszkodzona, nieobsługiwana) oraz dla wiadomości jeszcze
  nieprzetworzonej. Szyfrogramu nigdy nie pokazujemy.
- Klucz z podpowiedzią „Zaszyfrowana end-to-end” przy odszyfrowanej wiadomości
  (`RcMessageTile.encryptedLabel`). Podgląd na liście i opis dla czytnika mówią to samo.
- Wiadomości nieczytelnej nie da się cytować, przekazać ani edytować (pasek i menu). Cytaty
  odszyfrowanych wiadomości dokleja logika (`attachQuotes` z f8) i pokazuje je zwykły kod
  załączników.
- Edycja zatrzymana przez `RcE2eBlockedException` mówi dlaczego
  (`RoomActionFailure.e2eBlock`), np. „Nie można edytować tej wiadomości. Brak klucza
  szyfrowania pokoju.”
- Wiadomość z `sendBlock`:
  - zawsze tekst powodu;
  - czekająca (`waiting`) ma tylko „Odrzuć”, bo wyjdzie sama;
  - odrzucona (`failed`) ma też „Ponów”, poza `filesDisabled`;
  - „Wyślij bez szyfrowania” tylko przy `encryptionDisabled`, po potwierdzeniu
    (`allowPlaintext`).
  - Własną wiadomość czekającą na szyfrowanie można odrzucić (`RoomCubit.actionsFor`).
- Plik zatrzymany przez szyfrowanie: „Nie udało się wysłać pliku. Szyfrowanie end-to-end nie
  jest gotowe.”
- **Na żywo:**
  - wiadomość wysłana z aplikacji ma klucz;
  - przez REST sprawdziłem, że serwer ma tylko `t: e2e` z `content` `rc.v2.aes-sha2`, bez
    jawnego tekstu;
  - drugie urządzenie po haśle pokazuje odszyfrowaną treść z kluczem.
- **Tylko testy:** stany nieczytelne, blokady wysyłki i ich przyciski, okno „Wyślij bez
  szyfrowania”, blokada edycji z powodem.

### E2E-04 Pliki
- Obraz z pokoju szyfrowanego jest odszyfrowany w wiadomości, w podglądzie pełnoekranowym,
  w galerii pokoju i na liście plików (`encryptedAttachmentImage`). Plik pokoju bez klucza nie
  dostaje miniatury.
- Pobranie zapisuje plik odszyfrowany, strumieniem przez `decryptFileStream`.
  - Niezgodny skrót przerywa zapis (wtyczka usuwa nowy plik) i pokazuje „Plik jest
    uszkodzony albo został podmieniony”.
  - Na web plik nie idzie przez link przeglądarki, bo ta pobrałaby szyfrogram: przechodzi
    przez okno zapisu z bajtami.
- Dźwięk i wideo: odtwarzacz dostaje odszyfrowany plik tymczasowy (na web adres `data:`).
  Plik jest usuwany razem z odtwarzaczem, a błąd odszyfrowania widać pod odtwarzaczem.
- **Na żywo:** nie sprawdzone (patrz „Czego nie zrobiono”).
- **Tylko testy:** prawdziwe AES-CTR i SHA-256: zapis odszyfrowany, podmieniony plik, obraz,
  plik tymczasowy odtwarzacza i jego usunięcie. Rozszyfrowanie z serwera E2EE sprawdza
  `live_e2e_test` z f8 (przeszedł w `check.sh --live`).

### E2E-05 Pokoje i dyskusje
- W pokoju szyfrowanym pole pierwszej wiadomości dyskusji jest wyłączone, z napisem
  oryginału (`Discussion_first_message_disabled_due_to_e2e`), i `reply` nie idzie na serwer.
- Tworzenie grupy:
  - przełącznik szyfrowania z opisem;
  - grupa zaczyna szyfrowana przy `E2E_Enabled_Default_PrivateRooms`;
  - przy `E2E_Force_Encryption_For_Private_Rooms` przełącznik jest włączony i zablokowany,
    z napisem „Wymagane przez zasady bezpieczeństwa serwera”.
- **Na żywo:** grupa utworzona z przełącznikiem z formularza dostała `encrypted: true`
  i `e2eKeyId` (sprawdzone przez REST).
- **Tylko testy:** dyskusja w pokoju szyfrowanym, ustawienie domyślne i wymuszenie.

### Wylogowanie
- Przed wylogowaniem okno pokazuje ryzyka: niezapisane hasło szyfrowania (z polem do
  skopiowania), liczbę niewysłanych wiadomości ze wszystkich pokoi (zapytanie do bazy:
  `delivery != sent`) i liczbę wysyłanych albo nieudanych plików. Wtedy przycisk brzmi
  „Wyloguj mimo to”.
- **Tylko testy** (na żywo nie wylogowywałem).

## Wstawki we wspólnych plikach
- `lib/src/room/room_page.dart`: oś w stanie `ready` owinięta w `E2eeRoomGate`.
- `lib/src/rooms/rooms_shell.dart`: `E2eeBanner` pod powiadomieniami sesji i `e2ee` dla górnego
  paska.
- `lib/src/session/open_account.dart`: `keysPersistent` z magazynu kluczy dla `E2eeCubit`.
- `lib/src/room/room_header.dart`: znak szyfrowania i pozycja menu.
- `lib/src/room/timeline_tiles.dart`: `encryptedLabel` i powód blokady wysyłki.
- `lib/src/room/room_cubit.dart`:
  - brak edycji wiadomości nieczytelnej;
  - odrzucenie własnej wiadomości zablokowanej;
  - `RoomActionFailure.e2eBlock`.
- `lib/src/room/message_actions.dart`, `text/room_texts.dart`, `text/message_texts.dart`,
  `content/*` (obrazy, pobieranie, odtwarzacz, galeria), `panels/lists/files_panel.dart`,
  `composer/uploads.dart`: wywołania helperów z `lib/src/e2ee/screens/`.
- `lib/src/rooms/room_list_pane.dart`, `room_list_top_bar.dart`: klucz na liście, menu konta,
  okno wylogowania.
- `lib/src/room_create/create_room_cubit.dart`, `create_dialogs.dart`,
  `lib/src/message_lists/discussion_dialog.dart`.
- `packages/rc_ui` (poza wymienionym zakresem, tylko dodane parametry, bez zmian istniejących):
  - `RcRoomTile.titleIcon`;
  - `RcMessageTile.encryptedLabel`;
  - testy obu.
- Pomocnicze pliki testów: `test/helpers/fakes.dart` (`openE2ee`), `test/room/fakes.dart`
  (`roomEntry(encrypted:)`), `test/room/room_page_harness.dart` (`e2ee`).

## Decyzje
- Pokój jest blokowany także w stanie `savePassword`, jak w oryginale (ekran „zapisz hasło,
  żeby uzyskać dostęp”).
- Zmiana hasła nie wymusza 30-znakowej polityki złożoności oryginału, tylko ograniczenia
  klienta web: niepuste i Latin-1.
- Niewysłane wiadomości liczy zapytanie do bazy `rc_data`, bo `AccountRepository` nie ma takiego
  API. Konto nie z `rc_data` daje 0.
- Wiadomość czekająca (`waiting`) z `sendBlock` nie ma „Ponów”: wyjdzie sama, a `retry` działa
  tylko na `failed`. `filesDisabled` też nie ma „Ponów”, zgodnie z tabelą f8.
- Rozmowa bezpośrednia: bez przełącznika szyfrowania, jak w oryginale. Serwer sam szyfruje
  rozmowy przy `E2E_Enabled_Default_DirectRooms`, a w istniejącej rozmowie szyfrowanie włącza
  się z menu pokoju.
- Znak „Zaszyfrowany” w nagłówku czytnik dostaje jako podpowiedź (tooltip), a na liście pokoi
  jako część opisu wiersza.

## Czego nie zrobiono
- **Porównanie z oryginalnym klientem web w przeglądarce na żywo:** nie robiłem wiadomości ani
  pliku w obie strony z web, resetu kluczy na żywo ani restartu bez sieci. Zgodność formatu z
  klientem web sprawdzają testy interop z f8 (`rc_e2ee`, node), które przeszły w
  `check.sh --live`, ale ekranów f10 z web na żywo nie zestawiałem. Pliki (E2E-04) i
  wylogowanie sprawdzają tylko testy.
- **Wątki:** `ThreadCubit.actionsFor` (`lib/src/thread`, poza zakresem) nie wyklucza edycji
  wiadomości nieczytelnej. `rc_data` i tak jej odmawia, a powód pokazuje komunikat. Blokady
  wysyłki w panelu wątku nie mają własnych przycisków.
- **Pole wiadomości** nie ma podpowiedzi oryginału „You're sending an unencrypted message”,
  pokazywanej, gdy serwer przyjmuje jawne wiadomości, a E2EE nie jest gotowe.
- **Goldeny** są dla okien, banera, pokoju i wiadomości. Plików i dyskusji nie mają, bo
  wygląd się nie zmienił, doszły tylko teksty.
- **Uwaga z sesji na żywo:** przy pisaniu przez XTEST (`xdotool`) z Enter zaraz po tekście
  wysłana wiadomość nie miała ostatniej litery, a pole wiadomości zostało z pełnym tekstem.
  Wygląda to na wyścig wstrzykiwania klawiszy, ale może też być błędem szkicu pola wiadomości
  (`composer`, poza zakresem). Do sprawdzenia ręcznie.
- **Przerwanie sesji:** w trakcie testu na żywo zniknął mój ekran Xvfb :97, a wraz z nim
  pierwsza instancja aplikacji (kod 143, nie z mojej ręki). Uruchomiłem je od nowa. Zrzuty z
  hasłem szyfrowania usunąłem, a hasła kont były tylko w pliku tymczasowym poza repo.
