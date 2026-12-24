# Polityka prywatności flutchat

[English](privacy.md)

> **Szkic.** Miejsca oznaczone **[DO UZUPEŁNIENIA PRZEZ WŁAŚCICIELA: …]** musi uzupełnić
> właściciel projektu przed opublikowaniem polityki albo zgłoszeniem aplikacji do sklepu. Część
> techniczna opisuje kod z grudnia 2026 i została sprawdzona w źródłach; po zmianie kodu ten
> dokument trzeba zmienić razem z nim.

**Kto odpowiada:** **[DO UZUPEŁNIENIA PRZEZ WŁAŚCICIELA: osoba albo organizacja publikująca
aplikację i sposób kontaktu w sprawach prywatności inny niż publiczne zgłoszenia]**

**Obowiązuje od:** **[DO UZUPEŁNIENIA PRZEZ WŁAŚCICIELA]**

## W skrócie

flutchat to nieoficjalny klient serwerów Rocket.Chat. Nie ma własnego serwera: wszystko, co
piszesz, trafia na serwer Rocket.Chat, na który się logujesz, prowadzony przez twoją organizację
albo społeczność, a nie przez projekt flutchat. Aplikacja **nie zawiera analityki, reklam,
śledzenia, zgłaszania awarii ani usług push**, a projekt nie dostaje od niej żadnych danych.

Co dzieje się z wiadomościami i kontem na serwerze, określa polityka prywatności tego serwera.
Zapytaj o nią administratora.

## Z czym aplikacja się łączy

### Twój serwer Rocket.Chat

Aplikacja łączy się z adresem serwera, który podasz (REST i WebSocket): logowanie, pokoje,
wiadomości, pliki, awatary, własne emoji, dźwięki powiadomień i ustawienia. Gdy serwer podaje pliki
z CDN (`CDN_PREFIX`), pliki idą z tego adresu, a ciasteczko logowania aplikacja wysyła tylko do
serwera i tego CDN.

Gdy zamiast adresu wpiszesz jedno słowo (np. `acme`), aplikacja potraktuje je jako
`https://acme.rocket.chat`, czyli serwer prowadzony przez Rocket.Chat.

### Inne adresy, automatycznie

Wiadomości mogą wskazywać treści z innych stron. Część z nich aplikacja pobiera **bez żadnego
dotknięcia**, gdy tylko wiadomość jest na ekranie. Te strony widzą wtedy twój adres IP i czas, jak
każda otwarta strona. Danych logowania aplikacja im nie wysyła.

- **Obrazki podglądów linków.** Tytuł i opis strony pobiera serwer; obrazek podglądu aplikacja
  pobiera prosto ze strony. Włączenie „Zwijaj multimedia” w preferencjach to wyłącza.
- **Obrazki w załącznikach** dodanych przez integracje, boty albo webhooki z adresem na innej
  stronie oraz ikony ich autorów. Obrazki podlegają ustawieniu „Pobieraj automatycznie” (domyślnie: zawsze), ikony autorów nie.
- **Obrazki w blokach aplikacji Rocket.Chat** (UIKit) i w podglądach komend `/` (np. aplikacja do
  szukania GIF-ów na serwerze).
- **Pierwsza klatka filmów** z innych stron, gdy pozwala na to automatyczne pobieranie.
- **Przekierowania:** gdy serwer przekierowuje awatar albo plik na inną stronę, aplikacja idzie za
  przekierowaniem bez danych logowania.
- Przy włączonym **lokalnym archiwum** załączniki pobierają się też w tle (nie przez dane
  komórkowe).

Obrazków z Markdownu (`![](adres)`) aplikacja nie wczytuje; pokazuje je jako linki.

### Inne adresy, tylko gdy tego chcesz

- **Linki**, które dotkniesz, otwierają się w przeglądarce systemu. Gdy tekst linku pokazuje inną
  stronę niż ta, do której prowadzi, aplikacja najpierw ostrzega.
- **Wideokonferencje** otwierają w przeglądarce adres zwrócony przez dostawcę konferencji
  ustawionego na serwerze (Jitsi, Pexip, BigBlueButton…).
- **Logowanie przez zewnętrznego dostawcę** (OAuth, SAML) otwiera stronę logowania serwera, która
  przekazuje cię do dostawcy (np. Google, GitHub, firmowej usługi tożsamości). Na Androidzie, iOS i
  macOS przez przeglądarkę systemu, na Linuksie i Windows w osobnym oknie logowania. Na Linuksie
  dane tego okna są czyszczone po każdej próbie, na Windows nie.
- **Awatar z adresu** wpisany w profilu: podgląd pobiera go spod tego adresu.
- **Obrazy z obcych adresów w podglądzie dokumentu Markdown**: aplikacja pokazuje najpierw tylko
  adres i pobiera obraz dopiero po kliknięciu „Pokaż obraz”.
- **Linki pomocy**, np. strona o wzorach (KaTeX), i link ostrzeżenia o wersji serwera (podawany
  przez serwer).

### Z czym aplikacja się nie łączy

Bez usług analityki i reklam, bez zgłaszania awarii, bez Firebase i innych usług push, bez
sprawdzania aktualizacji (sprawdzenie wersji serwera korzysta tylko z danych twojego serwera), bez
usług czcionek (czcionki są w aplikacji), bez map i lokalizacji. Projekt nie ma serwera, który
dostawałby dane z aplikacji.

System operacyjny może łączyć się sam (np. sprawdzanie łączności, sprawdzanie certyfikatów przez
przeglądarkę); to dzieje się poza aplikacją. Od systemu aplikacja czyta tylko rodzaj sieci (np.
„dane komórkowe”), żeby zdecydować o automatycznym pobieraniu.

## Co aplikacja przechowuje na urządzeniu

| Co | Gdzie | Ochrona |
|---|---|---|
| Token logowania, identyfikator użytkownika i adres serwera każdego konta | Systemowy magazyn sekretów: Android Keystore, pęk kluczy Apple, Secret Service na Linuksie (GNOME Keyring, KWallet…); na Windows pliki szyfrowane kluczem z Menedżera poświadczeń; w przeglądarce szyfrowany magazyn strony. Na Linuksie bez Secret Service tylko w pamięci do zamknięcia aplikacji | Szyfrowane przez system |
| Klucz prywatny szyfrowania end-to-end (i wygenerowane hasło E2E, dopóki nie potwierdzisz, że je zapisałeś) | Systemowy magazyn sekretów | Szyfrowane przez system |
| Blokada aplikacji: skrót kodu PIN z solą (nigdy sam PIN), czas blokady, nieudane próby, czy włączono odblokowanie odciskiem palca lub twarzą | Systemowy magazyn sekretów | Szyfrowane przez system. Odciski palców i dane twarzy nie trafiają do aplikacji: system odpowiada tylko, czy sprawdzenie się udało |
| Certyfikaty klienta dla serwerów, które ich wymagają | Systemowy magazyn sekretów | Szyfrowane przez system |
| Klucz bazy każdego konta, gdy włączysz „Szyfruj bazę wiadomości” (losowe 256 bitów, osobny dla każdego konta) | Systemowy magazyn sekretów, nigdy w pliku | Szyfrowane przez system |
| Pokoje, wiadomości (także **odszyfrowana treść wiadomości z E2EE**), użytkownicy, szkice, oczekujące wysyłki, ustawienia serwera, indeks szukania, lista pobranych plików (nazwa pliku, także z pokoi szyfrowanych, adres pliku na serwerze, miejsce zapisu, stan i czas pobrania, a dla plików z pokoi szyfrowanych klucz pliku potrzebny do ponowienia) | Jedna baza SQLite na konto w katalogu danych aplikacji (Linux: `~/.local/share/flutchat/bazy/`; Windows: `%APPDATA%\flutchat\bazy`; Android, iOS, macOS: prywatna pamięć aplikacji; przeglądarka: pamięć strony) | Domyślnie **bez szyfrowania** przez aplikację. Po włączeniu w Preferencjach „Szyfruj bazę wiadomości” (jedno ustawienie dla wszystkich kont; nie w przeglądarce i nie na Linuksie bez Secret Service) cały plik razem z dziennikami (`-journal`, `-wal`) jest szyfrowany (SQLite3 Multiple Ciphers, ChaCha20-Poly1305) kluczem z magazynu sekretów; przy przełączaniu aplikacja zapisuje obok nową kopię, sprawdza ją i dopiero wtedy podmienia plik. Usunięte wiadomości są nadpisywane w pliku (`secure_delete`). Nazwa pliku koduje adres serwera i identyfikator użytkownika |
| Ustawienia: motyw, język, rozmiar czcionki, kolejność kont, ostatni ekran, pobieranie multimediów, usuwanie położenia ze zdjęć, zaakceptowane certyfikaty serwerów, położenie okna, zamykanie do zasobnika, start z samą ikoną w zasobniku | Preferencje aplikacji (Linux: `~/.local/share/io.github.gudaja.flutchat/shared_preferences.json`; Android: prywatna pamięć aplikacji) | Bez szyfrowania |
| Szybkie odpowiedzi wpisane w powiadomieniu, gdy aplikacja nie działała (Android, iOS) | Preferencje aplikacji, do następnego uruchomienia | Bez szyfrowania |
| Pobrane obrazy i pliki (pamięć podręczna, do 200 MB na konto) i pliki zachowane przez lokalne archiwum | Katalog pamięci podręcznej (Linux: `~/.cache/flutchat/media/`; Windows: `%LOCALAPPDATA%`; Android, iOS, macOS: prywatna pamięć podręczna aplikacji) | Katalog tylko dla ciebie; pliki z pokoi szyfrowanych zostają zaszyfrowane. Szyfrowanie bazy ich **nie obejmuje** |
| Pliki tymczasowe: nagrania głosowe przed wysłaniem, odszyfrowane pliki w trakcie odtwarzania | Systemowy katalog tymczasowy (na telefonie prywatny dla aplikacji) | Usuwane po użyciu, przy wylogowaniu i przy następnym starcie |
| Zdjęcia i filmy z aparatu albo z galerii (Android, iOS) | Prywatny katalog tymczasowy aplikacji (`flutchat-capture-…`) | Usuwane po wysłaniu, rezygnacji albo usunięciu z okna wysyłki; pozostałości (np. po awarii) przy następnym starcie, gdy mają 7 dni |
| Kopie zdjęć i filmów bez położenia przed wysłaniem (gdy włączone „Usuwaj położenie ze zdjęć i filmów”; nie w przeglądarce, tam kopia jest tylko w pamięci) | Systemowy katalog tymczasowy, na telefonie prywatny dla aplikacji (`flutchat-capture-clean-…`) | Usuwane po wysłaniu, anulowaniu, usunięciu z listy wysyłek i przy wylogowaniu; pozostałości po awarii przy pierwszej wysyłce po następnym starcie |
| Pliki otwierane w innej aplikacji na telefonie (Android, iOS), a na komputerach pliki otwierane z ekranu podglądu, **także odszyfrowane pliki z pokoi szyfrowanych** | Telefon: prywatny katalog pamięci podręcznej aplikacji (`flutchat-open`); komputer: systemowy katalog tymczasowy (`flutchat-open`) | Usuwane przy wylogowaniu i przy następnym starcie aplikacji; system może usunąć je wcześniej. Inna aplikacja dostaje dostęp tylko do odczytu tego jednego pliku i może zachować własną kopię |
| Wpis „Uruchamiaj razem z systemem” (komputery, tylko gdy go włączysz) | Linux: `~/.config/autostart/io.github.gudaja.flutchat.desktop`; Windows: klucz `Run` w rejestrze użytkownika; macOS: Rzeczy otwierane podczas logowania | Usuwany po wyłączeniu opcji. Odinstalowanie go nie usuwa na Linuksie i Windows: najpierw wyłącz opcję |
| Pliki udostępnione do aplikacji z innych aplikacji Androida | Prywatna pamięć aplikacji wyłączona z kopii zapasowej | Usuwane po wysłaniu albo anulowaniu, najpóźniej po 24 godzinach |
| Pliki i eksporty archiwum, które zapiszesz | Tam, gdzie wybierzesz | Eksport archiwum zawsze szyfrowany hasłem; tego, co zapiszesz, aplikacja nie usuwa |

Aplikacja **nie zapisuje plików logów ani zrzutów awarii**. Komunikaty diagnostyczne idą tylko do
konsoli programisty (`adb logcat`, terminal) i z założenia nie zawierają tokenów ani adresów.

**Kopie zapasowe:** na Androidzie dane aplikacji są wyłączone z kopii w chmurze i z przenoszenia na
nowe urządzenie.

**Położenie w zdjęciach:** zdjęcie albo film może zawierać miejsce wykonania (GPS), jeśli zapisuje
je aparat. Domyślnie aplikacja usuwa je przed wysłaniem (Preferencje → Wysyłanie zdjęć i filmów →
„Usuwaj położenie ze zdjęć i filmów”; zmiana działa od następnego pliku). Dotyczy to każdej drogi
wysyłki: aparatu, galerii, wyboru pliku, przeciągnięcia, wklejenia, udostępnienia z innej aplikacji,
przeglądarki i ponowienia z kolejki; w pokoju szyfrowanym położenie znika przed zaszyfrowaniem.
Wysyłana jest kopia, oryginał na urządzeniu zostaje bez zmian. Obraz i dźwięk nie są kodowane od
nowa: zmieniane są tylko metadane, a długość pliku się nie zmienia. Ze zdjęcia na awatar (Twój albo
pokoju) położenie znika zawsze, także przy wyłączonym przełączniku.

Usuwane są: współrzędne GPS z EXIF (JPEG, TIFF, HEIC/AVIF, PNG, WebP, także z miniatury i z
dodatkowych obrazów w pliku), z XMP (także rozszerzonego) właściwości położenia oraz miasto, region,
kraj i miejsce wykonania, pola miejsca w IPTC, w filmach MP4, MOV i 3GP wpisy położenia (`©xyz`,
`loci`, klucze QuickTime z położeniem) i ścieżki danych z zapisem trasy, a w „zdjęciach w ruchu”
także położenie w doklejonym filmie. Zostają pozostałe metadane, między innymi model i numer seryjny
aparatu, data i godzina, orientacja, profil kolorów i inne klucze QuickTime; puste pola IPTC
zostają jako spacje. Plik bez położenia idzie bez zmian, bajt w bajt (także wtedy, gdy ma tylko
pusty katalog GPS albo puste pola miejsca w XMP). Nie są rozpoznawane i zostają: nazwy miejsc
w prywatnych notatkach producenta aparatu (np. Panasonic, Nikon, Samsung) i położenie w surowych
plikach aparatów o własnej budowie (np. CR3).

Jeśli aplikacja wykryje położenie, ale nie potrafi go usunąć (np. nieznany albo uszkodzony układ
pliku, GIF z metadanymi XMP, XMP w UTF-16, znacznik położenia w filmie MKV albo WebM, ścieżka z
trasą w filmie pofragmentowanym), nie wysyła pliku i pokazuje komunikat z przyciskiem „Wyślij z
położeniem”; tylko wtedy plik idzie z położeniem, i to dopiero po twoim wyborze. Po wyłączeniu
przełącznika zdjęcia i filmy idą bez zmian. Nie należy liczyć na system: część wersji Androida
ukrywa położenie przed aplikacjami bez uprawnienia „położenie w multimediach”, o które ta aplikacja
nie prosi, ale zdjęcie wybrane przez systemowe okno plików przychodzi z położeniem. Serwery
Rocket.Chat mają też własne ustawienie usuwające metadane EXIF z wysyłanych obrazów (nie z filmów);
czy jest włączone, decyduje administrator serwera.

**Podgląd plików:** treść pliku oglądanego na ekranie podglądu (tekst, kod, Markdown) jest tylko w
pamięci. Plik pobrany do podglądu trafia do tej samej pamięci podręcznej co inne pobrane pliki (plik
z pokoju szyfrowanego zaszyfrowany, odszyfrowany tylko w pamięci). Podgląd nie trafia na listę
pobranych plików.

**Lista pobranych plików** obejmuje wszystkie konta i przetrwa ponowne uruchomienie. Usunięcie wpisu
nie usuwa pliku; plik z dysku aplikacja usuwa tylko po twoim potwierdzeniu. Wpisy konta znikają przy
wylogowaniu razem z bazą konta. Przy włączonym szyfrowaniu bazy lista jest zaszyfrowana razem z nią.

**Schowek:** aplikacja zapisuje do schowka tylko to, co skopiujesz (wiadomość, kod, link
zaproszenia, kody zapasowe 2FA, hasło E2E) i potem go nie czyści. Czyta schowek tylko przy
wklejaniu.

**Powiadomienia** pokazują nadawcę i treść wiadomości, także z pokoi szyfrowanych (odszyfrowaną na
urządzeniu), chyba że włączysz „Ukrywaj treść powiadomień”. Przy włączonej blokadzie aplikacji treść jest zawsze
ukryta.

## Wylogowanie i usuwanie danych

Wylogowanie konta usuwa z urządzenia: plik bazy konta (razem z listą pobranych plików konta) i jego klucz bazy, klucze E2EE, pliki z pamięci
podręcznej i archiwum, pliki tymczasowe, zapisane logowanie i część ustawień konta. Niektóre
ustawienia zostają do odinstalowania aplikacji albo wyczyszczenia jej danych: wybór motywu dla
serwera, zaakceptowane certyfikaty i certyfikaty klienta, blokada aplikacji, wybór szyfrowania bazy, ostatni serwer i
zamknięte ostrzeżenia o wersji. Plików i eksportów zapisanych przez ciebie aplikacja nie rusza.

Odinstalowanie aplikacji (albo „wyczyść dane” na Androidzie) usuwa wszystko, co aplikacja zapisała
we własnych katalogach. Na Linuksie i Windows usuń katalogi wymienione wyżej.

Wylogowanie nie usuwa danych z serwera Rocket.Chat; o nich decyduje serwer. Jeśli serwer na to
pozwala, konto można usunąć w ustawieniach profilu w aplikacji.

## Uprawnienia

Uprawnienia Androida w manifeście aplikacji (razem z dodanymi przez biblioteki):

- **Mikrofon** (`RECORD_AUDIO`): tylko do wiadomości głosowych, w trakcie nagrywania.
- **Powiadomienia** (`POST_NOTIFICATIONS`, `VIBRATE`): żeby pokazać nowe wiadomości.
- **Sieć** (`INTERNET`, `ACCESS_NETWORK_STATE`): połączenie z serwerem i rozpoznanie danych
  komórkowych.
- **Biometria** (`USE_BIOMETRIC` i `USE_FINGERPRINT` dodane przez bibliotekę AndroidX dla
  Androida 8 i starszych): tylko gdy włączysz odblokowanie blokady aplikacji odciskiem palca
  lub twarzą.
- **Uprawnienia liczników na ikonie** kilku producentów (Samsung, Huawei, Honor, Sony, HTC,
  vivo…), dodane przez bibliotekę licznika: tylko do pokazania liczby nieprzeczytanych.

Pliki i zdjęcia nie wymagają uprawnień: aplikacja dostaje tylko pliki wybrane w oknie systemu,
wklejone, upuszczone albo udostępnione do niej. Zdjęcia i filmy robi systemowa aplikacja
aparatu, więc na Androidzie aplikacja nie ma uprawnienia do aparatu. Aplikacja nie prosi
o lokalizację, kontakty, aparat ani dostęp do pamięci. Uprawnienia do pamięci, multimediów
i instalowania pakietów, które dopisałaby biblioteka otwierania plików, są usunięte z manifestu.

Na iOS aplikacja prosi o aparat (zdjęcia i filmy do wysłania), mikrofon (wiadomości głosowe
i dźwięk nagrywanych filmów) i Face ID (tylko gdy włączysz odblokowanie twarzą).

## Dzieci

**[DO UZUPEŁNIENIA PRZEZ WŁAŚCICIELA: oświadczenie dla sklepów, np. że aplikacja nie jest
skierowana do dzieci; zasady wieku na serwerze ustala jego operator.]**

## Deklaracje w sklepach

**[DO UZUPEŁNIENIA PRZEZ WŁAŚCICIELA przy publikacji: „Bezpieczeństwo danych” w Google Play,
„Prywatność aplikacji” Apple i podobne formularze. Z faktów powyżej: twórca nie zbiera danych;
dane idą na serwer wybrany przez użytkownika; w drodze są szyfrowane, gdy serwer używa HTTPS
(aplikacja pozwala też na adresy `http://` i ostrzega przed nimi).]**

## Zmiany

**[DO UZUPEŁNIENIA PRZEZ WŁAŚCICIELA: jak ogłaszane są zmiany polityki, np. w historii repozytorium
i opisach wydań.]**
