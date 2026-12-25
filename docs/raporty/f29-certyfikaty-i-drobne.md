# f29-certyfikaty-i-drobne: zaufanie do certyfikatów serwera, media według sieci, Enter z IBus, resztki dostępności

Gałąź `pc2/f29-certyfikaty-i-drobne`. Główny punkt to KS-13 (zgoda na jeden certyfikat serwera,
własny urząd, certyfikat klienta). MED-11, NAP-37 i NAP-43 robili podagenci w tym samym
worktree; ich zmiany są w osobnych commitach i opisane niżej.

## Commity

| Commit | Punkt |
|---|---|
| `3c0972b` Ustawienie urządzenia: automatyczne pobieranie mediów wg sieci i rozmiaru | MED-11 |
| `f167f9f` Certyfikaty: zgoda na certyfikat dla pary host:port, własny urząd i certyfikat klienta | KS-13 |
| `13e2b78` Obrazy w wiadomościach według ustawienia pobierania mediów | MED-11 |
| `2b575ee` Pierwsza klatka filmu według ustawienia pobierania mediów | MED-11 |
| `a3c7a75` Pole wiadomości: Enter zjedzony przez metodę wprowadzania nie zmienia rodzaju następnego | NAP-37 |
| `b14bede` Preferencje: sekcja pobierania multimediów na tym urządzeniu | MED-11 |
| `52e2092` Testy zakresu pobierania mediów: rodzaj sieci i ustawienie z SettingsCubit | MED-11 |
| `7c0f556` Pole wiadomości: kopia Enter od IBus i Fcitx nie zostaje w kolejce | NAP-37 |
| `beec681` Test pobierania mediów bez zbędnego importu | MED-11 |
| `fad8d17` Dostępność: obszary na żywo zawsze z container | NAP-43 |
| `52cb1c0` Reakcje: przycisk reakcji czyta kod bez podkreśleń, jak opis wiadomości | NAP-43 |
| `3c70f83` Lista pokoi: nagłówek zwijanej grupy jako nagłówek także w przeglądarce | NAP-43 |
| `b6bcc9d` Certyfikaty: okno zgody na ekranie serwera i dla zalogowanych kont, lista w ustawieniach | KS-13 |
| `9b52b19` Test kopii Enter bez przestarzałego keyEventManager | NAP-37 |
| `8b86f92` Odtwarzacz: pliki HTTPS przez lokalnego pośrednika z zasadami certyfikatów aplikacji | KS-13 |
| `524f39e` Test pośrednika bez zbędnego importu | KS-13 |
| `8fb4685` DDP: gniazdo przez nowy HttpClient, więc z zasadami certyfikatów aplikacji | KS-13 |
| `ab2ff30` Test na żywo: zgoda, urząd i certyfikat klienta za pośrednikiem TLS przed serwerem | KS-13 |
| `0cbd6a4` Certyfikaty: osobny komunikat, gdy nie da się wybrać pliku; adres w treści okna; odcisk w dwóch wierszach | KS-13 (z próby na żywo) |

## KS-13: jak działa zaufanie do certyfikatów

Kod: `lib/src/server/tls/`.

- **Jeden punkt dla całego ruchu.** Na Linuksie, Windows, macOS, Androidzie i iOS `main.dart`
  ustawia `HttpOverrides.global = TrustHttpOverrides(trust)`. Każdy `HttpClient()` w procesie
  (dio w `rc_rest`, `NetworkImage` i `cached_network_image`, wysyłanie i podgląd plików) dostaje
  `connectionFactory`, które samo otwiera `SecureSocket` z kontekstem dla danej pary host:port
  (domyślne urzędy systemu, do tego własny urząd z PEM i certyfikat klienta z PKCS#12, jeśli są
  ustawione dla tego serwera) i z `onBadCertificate`, które przepuszcza certyfikat tylko wtedy,
  gdy jego SHA-256 (z DER) zgadza się z zapisaną zgodą dla **tej samej** pary host:port.
  Kontekst jest w pamięci podręcznej do zmiany ustawień (licznik `revision`).
- **WebSocket.** `WebSocket.connect` z dart:io używa statycznego klienta, który może powstać
  przed ustawieniem nadpisań (tak robi m.in. środowisko testów). `rc_realtime` łączy się teraz
  przez `IOWebSocketChannel.connect(..., customClient: HttpClient())`
  (`packages/rc_realtime/lib/src/socket_connect_io.dart`), więc gniazdo podlega tym samym
  zasadom. Bez tej zmiany próba na żywo dawała `HandshakeException` na gnieździe przy
  działającym REST; test `socket_connect_test.dart` bez niej nie przechodzi.
- **Odtwarzacz.** mpv (media_kit) ma domyślnie `tls-verify=no`, czyli przyjmuje każdy
  certyfikat. Zamiast przekazywać mu adres HTTPS, `MediaRelay`
  (`lib/src/room/content/media_relay_io.dart`) wystawia lokalny adres
  `http://127.0.0.1:port/<losowy 128-bitowy znacznik>/nazwa` i pobiera plik klientem aplikacji
  (z zasadami certyfikatów), przekazując `Range`. Ciasteczka sesji idą tylko do pierwotnej pary
  host:port; przekierowania obsługuje sam pośrednik i na inny host ciasteczek nie wysyła.
  Odtwarzacz nie dostaje już ciasteczka w nagłówkach. Wpis (znacznik z ciasteczkiem) znika
  razem z odtwarzaczem (`mediaSourceRelease`); macOS potrzebuje do gniazda nasłuchującego
  uprawnienia `com.apple.security.network.server` w obu plikach uprawnień.
- **Odcisk liczony synchronicznie.** `onBadCertificate` jest synchroniczne, więc SHA-256 liczy
  własna funkcja `sha256Bytes` (bez nowych zależności), sprawdzona na wektorach NIST.
- **Pytanie o zgodę.** Ekran serwera: przy błędzie sieci `ServerCubit` sprawdza, czy w czasie
  tej próby był odrzucony certyfikat **dla wpisanego hosta**; jeśli tak, otwiera okno z adresem,
  podmiotem, wystawcą, okresem ważności i odciskiem SHA-256. Domyślny i mający fokus przycisk to
  „Anuluj”; Esc też anuluje. Zalogowane konta: `CertificatePrompt` nasłuchuje odrzuceń i pyta
  tylko dla par host:port serwerów zapisanych kont (inny port tego hosta okna nie dostaje)
  albo gdy certyfikat się zmienił. Podmiot i wystawca w oknie mają zwinięte odstępy i są
  skracane do 256 znaków (wpisuje je właściciel certyfikatu). Zmieniony certyfikat ma
  tytuł „Certyfikat serwera się zmienił” i pokazuje stary i nowy odcisk. Odmowa obowiązuje do
  końca uruchomienia (bez ponownego pytania co chwilę).
- **Nigdy globalnie, nigdy dla innego hosta.** Nie ma żadnego przełącznika „ufaj wszystkim”.
  Zgoda jest kluczowana parą host:port i odciskiem; ten sam certyfikat na innym hoście albo
  porcie jest odrzucany, także po przekierowaniu (test w `certificate_tls_test.dart`).
- **Własny urząd i certyfikat klienta** ustawia się dla serwera przyciskiem „Certyfikaty…” na
  ekranie serwera albo w ustawieniach. Plik jest sprawdzany przed zapisem (zły PEM, złe hasło
  PKCS#12 mają osobne komunikaty). Urząd działa tylko dla swojego serwera.
- **Przechowywanie.** Zgody i urzędy (publiczne dane) w SharedPreferences (`tls_zgody`,
  `tls_urzedy`). Certyfikat klienta z hasłem w `flutter_secure_storage`
  (`flutchat.tls.klient.<host:port>`), nigdy w preferencjach ani w logach (`toString` je
  ukrywa, test sprawdza preferencje). Gdy Secret Service jest niedostępny, certyfikat klienta
  trzyma się tylko w pamięci do końca uruchomienia i okno mówi o tym wprost.
- **Ustawienia.** Sekcja „Certyfikaty” w preferencjach: lista zgód (adres, odcisk, koniec ważności
  certyfikatu) z usuwaniem i lista serwerów z własnym urzędem lub certyfikatem klienta z edycją.
- **Web.** Certyfikatami zarządza przeglądarka; sekcja w ustawieniach ma krótki opis: otworzyć
  adres serwera w nowej karcie i zaakceptować certyfikat albo dodać urząd w ustawieniach
  przeglądarki lub systemu; certyfikat klienta też wybiera przeglądarka.

### Czego to nie obejmuje

- **Pośrednik HTTP(S) z `HTTPS_PROXY`**: przez pośrednika działa tylko zgoda na odcisk
  (`badCertificateCallback` klienta, tylko dla swojej pary host:port, test w
  `certificate_tls_test.dart`); własny urząd i certyfikat klienta nie są wtedy używane.
- **Web**: tylko opis, aplikacja nie ma tam wpływu na TLS.
- **Logowanie OAuth/SAML w przeglądarce systemowej** idzie poza aplikacją i jej zasadami.
- **Usunięcie zgody** działa dla nowych połączeń; połączenia już otwarte w puli klienta żyją do
  wygaśnięcia bezczynności. Okno mówi „Zmiany obowiązują od następnego połączenia”.
- **Wygasły certyfikat z zapisaną zgodą** jest dalej przyjmowany (zgoda dotyczy tego konkretnego
  certyfikatu; okno pokazuje okres ważności przy zgodzie). Do decyzji w przyszłości.
- **Łańcuch z certyfikatem pośrednim**: `onBadCertificate` dostaje certyfikat serwera (liść),
  także gdy serwer wysyła go z pośrednim; urząd główny z PEM wystarcza (test w
  `certificate_tls_test.dart`, Linux).
- **Pośrednik dla mediów** zmienia źródło odtwarzania dla wszystkich użytkowników na io (także
  bez własnych certyfikatów); filmy i dźwięk idą przez 127.0.0.1.

## Próba na żywo KS-13

Certyfikaty tworzone w katalogu tymczasowym (`test/helpers/tls_certificates.dart`, openssl),
nic nie trafiło do repozytorium ani do magazynu certyfikatów systemu.

1. **Test na żywo w bramce** (`test/server/certificate_live_test.dart`, tag `live`): pośrednik
   TLS w Darcie przed serwerem z `RC_URL`. Własny podpis: odrzucenie z odciskiem, zgoda, logowanie
   REST i gniazdo DDP, zmieniony certyfikat odrzucony z poprzednim odciskiem, inny host
   odrzucony. Drugi scenariusz: urząd z PEM i wymagany certyfikat klienta (mTLS), logowanie i
   gniazdo przechodzą, bez certyfikatu klienta nie. Wynik: 2/2.
2. **Aplikacja na własnym Xvfb** (sesja z `test/helpers/linux_live_session.sh`), pośrednik TLS
   (Python + openssl) przed jednorazowym serwerem, konta z `rc_fixture`:
   - okno zgody z odciskiem zgodnym z `openssl x509 -fingerprint -sha256`, fokus na „Anuluj”;
   - po zgodzie: logowanie, pokój, obraz, pierwsza klatka i odtwarzanie filmu przez pośrednika
     mediów, nowa wiadomość na żywo przez gniazdo;
   - podmiana certyfikatu w pośredniku: samo wyskoczyło „Certyfikat serwera się zmienił” z oboma
     odciskami; odmowa → „Brak połączenia”, bez ponownego pytania;
   - zgoda widoczna w ustawieniach; usunięcie i powrót pierwszego certyfikatu → pytanie
     „Niezaufany certyfikat” dla hosta konta; zgoda, restart aplikacji → połączenie bez pytania
     (zgoda zapisana);
   - okno „Certyfikaty…” otwiera się; wybór pliku na tym Xvfb nie działa (brak portalu), co
     ujawniło mylący komunikat „zły plik certyfikatu”. Poprawione w `0cbd6a4` (osobny komunikat),
     tam też adres przeniesiony z tytułu do treści (długi adres był ucinany) i odcisk w dwóch
     wierszach (łamał się w środku pary).
   - Po próbie: sesja zamknięta, pośrednik zatrzymany po PID, konta i pokoje usunięte
     (`rc_fixture.py cleanup`).

## MED-11: pobieranie mediów według sieci

Punkt decyzji `MediaAutoDownload.decide(...)` w `lib/src/settings/media_auto_download.dart`,
zakres w drzewie widżetów. Ustawienie urządzenia: zawsze / tylko Wi-Fi / nigdy oraz limit
rozmiaru (bez limitu, 1, 5, 20, 100 MB); domyślnie „zawsze, bez limitu”, czyli jak dotąd.
Ustawienie konta `autoImageLoad` jest respektowane; `saveMobileBandwidth` tylko gdy rodzaj
sieci jest nieznany (web) i układ jest mobilny. Obraz bez zgody: rozmyty podgląd z przyciskiem
i rozmiarem; pierwsza klatka filmu czeka na zgodę. Sekcja w
`lib/src/preferences/media_download_section.dart`.
Nie obejmuje: podglądów linków, listy plików pokoju i dźwięku; bez goldena stanu oczekiwania.

## NAP-37: Enter i metoda wprowadzania GTK

W `RcComposer`: Enter zatwierdzający kompozycję jest oznaczany i nie zmienia znaczenia
następnego Shift+Enter; zdublowany Enter z tym samym znacznikiem czasu (IBus bez snoopera)
jest pomijany. Sprawdzone na żywo z IBus 1.5.34 (cangjie5) na własnym Xvfb. Fcitx5 nie jest
zainstalowany, więc niesprawdzony na żywo (tylko test z tą samą sekwencją zdarzeń).

## NAP-43: resztki dostępności

- **Obszary na żywo** (`fad8d17`): test architektury `test/architektura/obszary_na_zywo.dart`
  pilnuje, by każde ogłaszane miejsce miało własny węzeł (`container`); poprawionych 43 wywołań
  w 31 plikach. Wyjątki z uzasadnieniem: `device_history_page.dart`, `device_history_rooms.dart`.
- **Nazwy emoji** (`52cb1c0`): w danych projektu nie ma polskich nazw emoji, a nowych
  zależności nie wolno dodawać. Etykiety reakcji czytają teraz kod bez podkreśleń
  (`emojiCodeName`), tak samo jak opis wiadomości. Propozycja na później: dane emojibase
  (`pl`/`en` compact.json) jako zasób.
- **Rozmowa w drzewie dostępności Chrome** (`3c70f83`): sprawdzone przez CDP po zalogowaniu;
  poprawiony nagłówek zwijanej grupy pokoi (`headingLevel: 2`).

## Decyzje

- Zgody i urzędy w preferencjach (to dane publiczne), certyfikat klienta z hasłem w bezpiecznym
  magazynie; przy braku Secret Service tylko w pamięci, z komunikatem.
- Odmowa zgody obowiązuje do końca uruchomienia, żeby okno nie wracało przy każdym ponowieniu.
- Okno na ekranie serwera tylko dla wpisanego hosta; dla kont tylko dla par host:port
  zapisanych kont (albo zmienionego certyfikatu). Obce hosty (np. obrazy z innych serwerów) nie dostają okna.
- `RcException` w `rc_core` jest zamknięta, więc odrzucenie certyfikatu idzie bocznym kanałem
  (`CertificateTrust.lastRejection` i strumień `rejections`), bez zmiany kontraktów.
- Własne SHA-256 (synchroniczne, bez zależności) obok istniejącego w `rc_core`; tamto nie
  pasowało do synchronicznego `onBadCertificate` bez zmiany pakietu.
- Poza wymienionym zakresem plików minimalne zmiany w `lib/main.dart` (utworzenie zaufania i
  nadpisań) i `lib/src/app/app.dart` (przekazanie zaufania i `CertificatePrompt`); bez nich
  funkcja nie byłaby podłączona.
- Pośrednik mediów zamiast `tls-verify=yes` w mpv: samo włączenie weryfikacji odrzuciłoby
  serwery z zapisaną zgodą i nie dałoby mTLS.

## Co można odhaczyć w BACKLOG

- **KS-13**: tak, z zastrzeżeniami z sekcji „Czego to nie obejmuje”.
- **MED-11**: tak.
- **NAP-37**: tak (Fcitx5 niesprawdzony na żywo).
- **NAP-43**: częściowo: obszary na żywo i drzewo Chrome tak; polskie nazwy emoji wymagają
  nowych danych, zostają otwarte.

## Czego nie sprawdziłem

- Wyboru pliku urzędu i certyfikatu klienta w prawdziwym oknie wyboru (na Xvfb nie ma portalu);
  ścieżka zapisu sprawdzona testami i testem na żywo.
- Innych platform niż Linux (Android, iOS, macOS, Windows): kod jest wspólny dla io, ale nie
  uruchamiałem.
- Fcitx5 dla NAP-37.

## Bramka

`tool/check.sh --live --golden` (z `RC_URL` głównego serwera testowego): wszystkie kroki OK.
