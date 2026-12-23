# f13-przeglad-e2ee: niezależny przegląd szyfrowania end-to-end

Przegląd kodu E2EE z f6, f8 i f10 (`packages/rc_e2ee`, `lib/src/e2ee`, szyfrowanie w `lib/src/thread`).
Prawie wszystko sprawdzałem na żywo z **oryginalnym klientem web Rocket.Chat 9.1.2** w headless
Chrome jako drugą stroną. Serwer: jednorazowy serwer z E2EE (port 3100). Ustawienia E2EE serwera:
`E2E_Enable`, `E2E_Enable_Encrypt_Files`, `E2E_Allow_Unencrypted_Messages=false`. Założyłem własne
konta (`f13app`, `f13web`, `f13nowy`, `f13trzeci`) i pokoje (`f13-tajny`, dyskusja `f13-dysk`,
prywatny szyfrowany zespół z kanałem). Aplikacja linuksowa (build debug) działała na własnym Xvfb, z szyną
sesji z `test/helpers/linux_session_bus.conf`, własnym pękiem kluczy i portalem testowym. Ruch
przechwytywał tshark na pętli zwrotnej. Brak sieci symulował pośrednik TCP, który na żądanie
zrywał połączenia. Ustawień globalnych serwera nie zmieniłem (patrz „Czego nie zrobiono”).

## Wyniki testów

| sprawdzenie | wynik |
|---|---|
| `tool/check.sh --live` (serwer testowy przez `RC_URL`, serwer E2EE przez `RC_E2E_*`, `RC_E2E_NODE` na node 24) | OK, wszystkie kroki: pub get, format, analyze, testy 7 pakietów |
| `tool/check.sh --golden` | OK, wszystkie kroki |
| `dart test --tags live-e2e` w `rc_e2ee` (dla pewności, że nie są pomijane) | 3 OK: dwóch użytkowników Dart (86 żądań bez jawnych danych), przegląd (60 żądań), interop z kodem klienta web |
| `flutter test test/e2ee` | 122 OK |
| `flutter test test/room test/thread test/teams` | OK (778) |
| `packages/rc_data` | 408 OK, w tym nowy `wipe_file_test` |
| `flutter analyze` | bez uwag |

Pierwszy przebieg `--live` wykrył jeden test, który wymagał dostosowania po commicie z zasadami hasła:
`room_list_top_bar_test` „zmiana hasła z menu”. Używał hasła 10-znakowego. Dostał hasło zgodne z
zasadami, a scenariusz się nie zmienił (osobny commit).

## Znalezione i poprawione

Każda poprawka ma osobny commit i test, który bez niej nie przechodził.

1. **Wątek: blokady szyfrowania jak w pokoju** (`lib/src/thread/thread_cubit.dart`).
   - Panel wątku pozwalał edytować nieczytelną wiadomość (strzałka w górę i menu).
   - Nie miał też „Odrzuć” przy własnej wiadomości zablokowanej przez E2EE.
   - Błąd `RcE2eBlockedException` z akcji nie pokazywał powodu.
   - Po poprawce `actionsFor`, `lastEditableOwnMessage` i `_act` zachowują się jak w pokoju.
2. **Sprzątanie odszyfrowanych plików odtwarzacza** (`lib/src/e2ee/screens/e2ee_temp_io.dart`,
   `e2ee_media.dart`, `lib/main.dart`, `Account.wipe`).
   - Odszyfrowane dźwięki i wideo zostawały w katalogu tymczasowym po zabiciu procesu i po
     wylogowaniu.
   - Teraz katalog ma w nazwie PID. Start usuwa katalogi martwych procesów, a bez `/proc` te starsze niż dzień.
   - Wylogowanie usuwa pliki procesu.
   - **Na żywo:** po SIGKILL w trakcie odtwarzania następny start usunął katalog.
3. **Wymiary obrazu w zaszyfrowanym załączniku** (`lib/src/e2ee/e2ee_files.dart`).
   - Klient web dodaje `image_dimensions`, a nasz nie. Bez tego web rysuje obraz bez rezerwacji
     miejsca i oś skacze.
   - Wymiary czyta `ImageDescriptor` z `dart:ui`, do 32 MB.
   - **Na żywo:** web pokazuje obraz z aplikacji w proporcjach (320×200 → 318×199).
4. **Zasady nowego hasła szyfrowania jak w kliencie web** (`e2ee_dialogs.dart`, arb).
   - Wymagania: min. 30 znaków, mała i wielka litera, cyfra, symbol.
   - Pod polem jest lista spełnionych reguł (`PasswordRulesList`, jak przy haśle konta). Słabe
     hasło blokuje zapis z komunikatem.
   - Goldeny `test/e2ee/goldens/haslo` odświeżone.
5. **Wylogowanie: dane konta nie zostają w pliku bazy** (`packages/rc_data/.../database.dart`,
   poza zakresem, ale wymagane przez „brak odszyfrowanych danych na dysku”).
   - Odszyfrowane treści były po wylogowaniu nadal czytelne w wolnych stronach pliku SQLite.
     Sprawdziłem to na żywo przez `strings`.
   - `deleteEverything` włącza teraz `secure_delete` i robi `VACUUM`.
   - **Na żywo:** po wylogowaniu plik bazy nie zawiera znaczników testowych.
6. **Podpowiedź nad polem, gdy klucz pokoju nie jest gotowy** (zaległe z f10).
   - Odpowiednik „You're sending an unencrypted message” z oryginału, w naszej semantyce.
   - Pokazuje się tylko, gdy serwer pozwala na jawne wiadomości, a E2EE pokoju nie jest gotowe.
     Mówi, że wiadomości poczekają i wyjdą zaszyfrowane. Nasz klient nigdy nie wysyła jawnie do
     pokoju szyfrowanego, więc tekst oryginału byłby nieprawdziwy.
   - Działa w pokoju i w panelu wątku. Wstawki do `room_page.dart` i `thread_view.dart` mają po jednej linii.
7. **Opis obrazu widoczny jako podpis** (`encryptedFileAttachment`).
   - Opis zaszyfrowanego obrazu trafiał tylko do `image_alt`, więc nikt go nie widział.
   - Teraz idzie też jako `description`, jak w niezaszyfrowanych załącznikach.
   - Znalezione na żywo: opis wysłany z aplikacji nie był widoczny w web.
8. **Pokój nie pada po ponownym włączeniu szyfrowania** (`e2ee_room.dart`).
   - Wyłączenie i ponowne włączenie E2EE przy otwartym pokoju dawało czerwony ekran
     „Stream has already been listened to”. `watchRoom` to strumień jednokrotny, a był
     słuchany ponownie po przebudowie bramki.
   - Teraz każde zamontowanie tworzy własny strumień.
   - **Na żywo:** wyłącz, włącz i wyślij z menu „więcej” działa.
9. **Nagłówek kanału zespołu na wąskim ekranie** (`lib/src/room/room_header.dart`, jedna linia).
   - Przy 320 px nazwa zespołu i klucz dawały „RIGHT OVERFLOWED” (znalezione na żywo).
   - Nazwa zespołu jest teraz `Flexible`.
   - Test: 320 px, tekst 200%. Na żywo po poprawce nie sprawdzałem, bo wymagałoby to przebudowy.

## Odrzucone (sprawdzone, nie błąd)

- **„Rotacja: wiadomość aplikacji nieczytelna w web”:** fałszywy alarm. Wiadomość poszła do
  `#general`, nie do pokoju szyfrowanego. Po rotacji z web aplikacja szyfruje nowym `kid` i obie
  strony czytają wiadomości drugiej.
- **Wiadomość z kolejki wychodzi zaszyfrowana po wyłączeniu szyfrowania pokoju:** bezpieczne.
  Treść przygotowano przed zmianą, a na serwer nie wychodzi nic jawnego.
- **Nowy członek czyta historię sprzed rotacji:** zgodne z oryginałem (`oldKeys`).
- **Błąd 400 w konsoli naszej aplikacji web:** `video-conference.capabilities`, serwer nie ma
  aplikacji wideokonferencji. Nie dotyczy szyfrowania.

## E2E-01…E2E-05: co potwierdzono na żywo

Druga strona wszędzie: oryginalny klient web RC 9.1.2 (headless Chrome), chyba że napisano inaczej.

| pozycja | potwierdzone na żywo | druga strona | nie potwierdzone na żywo |
|---|---|---|---|
| **E2E-01 klucze i hasło** | hasło z web działa w aplikacji i odwrotnie; zmiana hasła w obie strony; reset w aplikacji (ostrzeżenie, hasło konta, ekran „zapisz hasło”, potem klucz od web i czytelna historia); reset w web, po którym klucz dała aplikacja przy wszystkich sesjach web offline; nowy członek dostał klucz od aplikacji przy zamkniętym web; prośba o klucz bez nikogo online („Sprawdź później”, „Poproś ponownie”), a po wejściu web klucz przyszedł sam; rotacja z web; uszkodzony magazyn kluczy kończy się prośbą o hasło, sesja zostaje, magazyn naprawiony | web; druga instancja aplikacji (konto `f13trzeci`) | rotacji z aplikacji nie ma (patrz niżej) |
| **E2E-02 treści** | wiadomość, edycja, cytat, wątek, reakcja, wzmianka w obie strony; obraz i dźwięk w obie strony; opis obrazu (po poprawce 7) | web | — |
| **E2E-03 ruch bez jawnych danych** | przechwycony ruch HTTP i WS aplikacji (3 sesje, 228+ strumieni): 0 znaczników, także przy braku sieci, zmianie szyfrowania w trakcie, w wątku, w dyskusji (`createDiscussion` bez `reply`), przy odrzuceniu przez serwer (komunikat „Not allowed”) i wylogowaniu. Nasza aplikacja web: 0 znaczników w ruchu. Logi aplikacji czyste, `toString` kluczy i haseł maskowane | web | bloki w pokoju szyfrowanym (serwer odrzuca jawne wiadomości, a zmiana ustawienia wymaga TOTP) |
| **E2E-04 pliki** | plik web → aplikacja identyczny co do bajtu (SHA-256); aplikacja → web odszyfrowany; nasza aplikacja web: zapis odszyfrowanego pliku identyczny co do bajtu, dźwięk odtwarzany z adresu `data:`; pliki tymczasowe sprzątane po SIGKILL i wylogowaniu | web | — |
| **E2E-05 pokoje, dyskusje, zespoły** | wyłączenie i włączenie z menu „więcej” (po poprawce 8); dyskusja z rodzicem szyfrowanym: pole pierwszej wiadomości wyłączone z napisem oryginału, a dyskusja szyfrowana z własnym kluczem; nagłówek prywatnego szyfrowanego zespołu na szerokim ekranie; menu „więcej”: Pliki, Przypięte, Gwiazdka, Powiadomienia, szyfrowanie | REST jako drugi użytkownik | nagłówek 320 px po poprawce 9 (jest test widżetu); przyciski aplikacji w menu (serwer nie ma aplikacji); bloki |

**Bez sieci i restart:**
- wysyłka bez sieci: „Czeka na sieć”, po powrocie wiadomość wychodzi zaszyfrowana aktualnym kluczem i web ją czyta;
- restart bez sieci: lista i odszyfrowane wiadomości z pamięci są widoczne, a po powrocie sieci E2EE wznawia się samo. Uwaga niżej.

**Wylogowanie:**
- okno z ryzykami („hasło niezapisane” z hasłem i „Kopiuj hasło”, „jedna niewysłana wiadomość”);
- „Wyloguj mimo to” działa także offline;
- po wylogowaniu pęk kluczy jest pusty, katalog tymczasowy nie ma plików odszyfrowanych, a plik bazy nie zawiera znaczników (po poprawce 5).

**Nasza aplikacja web** (build debug, ten sam serwer przez pośrednika z tego samego źródła):
- logowanie i odblokowanie hasłem szyfrowania;
- odszyfrowana historia, w tym obraz i dźwięk;
- wysłana wiadomość ma na serwerze `t=e2e` bez jawnego tekstu;
- zapis pliku i dźwięk jak wyżej.

## Decyzje

- **Podpowiedź pod polem** nie powtarza tekstu oryginału „wysyłasz niezaszyfrowaną wiadomość”, bo
  nasz klient tego nie robi. Wiadomości czekają na klucz.
- **Zasady hasła szyfrowania** są stałe, wzięte z kodu klienta web 9.1.2. Serwer ich nie
  udostępnia jako ustawień.
- **`secure_delete` + `VACUUM` w `rc_data`** to zmiana poza zakresem f13. Poszedłem na nią, bo bez niej
  wylogowanie zostawia odszyfrowane treści na dysku, co jest wprost w zleceniu. `VACUUM` jest w `try`:
  jeśli się nie uda, dane i tak są usunięte logicznie i nadpisane.
- **Pliki tymczasowe:** katalog z PID zamiast jednego wspólnego, żeby sprzątanie przy starcie nie
  kasowało plików drugiej działającej instancji.
- **Test menu konta** dostał hasło zgodne z nowymi zasadami. To dostosowanie do ostrzejszej reguły, nie osłabienie.

## Czego nie zrobiono / do backlogu

- **Start bez sieci pokazuje baner błędu E2EE** („Nie udało się uruchomić szyfrowania…”), bo
  `start` woła `fetchMyKeys`, choć klucze są lokalnie. Treści z pamięci są widoczne, a po powrocie
  sieci wszystko wraca samo. Oryginał startuje z kluczy lokalnych. To zmiana przepływu startu w
  `rc_e2ee`, za duża na tę rundę.
- **Po resecie kluczy w aplikacji** komunikat brzmi „Sesja wygasła. Zaloguj się ponownie.”, co myli.
  Lepszy byłby tekst o resecie.
- **Brak rotacji klucza pokoju z aplikacji** (oryginał ma „Reset E2E key” w menu pokoju). Rotację
  wykonaną w web aplikacja obsługuje poprawnie.
- `rc_e2ee` `E2eFiles.send` (aplikacja go nie używa, ma własną ścieżkę) nadal wysyła opis obrazu
  tylko jako `image_alt`.
- `sweepVoiceTemp` (nagrania głosowe) nie jest nigdzie wywoływany. To nie mój zakres (composer).
- `deleteE2eTempFiles` przy wylogowaniu usuwa pliki całego procesu. Przy wielu kontach naraz
  zamyka też odtwarzanie dźwięku z innego konta.
- **Orientacja EXIF:** `ImageDescriptor` podaje wymiary przed obrotem. Zdjęcie pionowe z EXIF może
  dostać zamienione `image_dimensions`. Web użyje ich tylko do rezerwacji miejsca.
- **Bloki w pokoju szyfrowanym i podpowiedź na żywo:** serwer odrzuca jawne wiadomości, a zmiana
  `E2E_Allow_Unencrypted_Messages` przez admina wymaga TOTP. Nic nie zmieniłem. Pokrywają je testy
  widżetów, a komunikat efemeryczny serwera („Not allowed…”) wyświetla się poprawnie.
- **Nagłówek 320 px po poprawce** sprawdzony tylko testem widżetu.
- **Uwagi spoza szyfrowania** (dla innych zespołów):
  - tytuł okna tworzenia kanału jest ucięty;
  - wiadomość wątku z „pokaż w kanale” nie ma oznaczenia;
  - grupa prywatna ma w części miejsc ikonę `#`;
  - licznik nieprzeczytanych rośnie przy otwartym pokoju.
