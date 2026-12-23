# f7-linki-logowanie-nagrania: linki systemowe, logowanie zewnętrzne i nagrania głosowe (bez wyglądu)

Funkcje: SYS-04, KS-10, KS-11, KS-12, MED-07. Zakres plików: nowe `lib/src/links/**`, `lib/src/external_login/**`, `lib/src/voice/**`, `lib/src/server_support/**`, ich
testy i nowe pliki w `test/helpers/`; `packages/rc_core/**` i `packages/rc_rest/**` tylko w osobnym, opisanym bloku na końcu; pliki platform (`android`, `ios`, `macos`,
`windows`, `linux`, `web`) tylko w części potrzebnej do linków, powrotu z logowania i mikrofonu. Nie ruszaj ekranów, `lib/src/app`, `lib/src/session`, `lib/src/login`,
`lib/src/room*`, `lib/src/notifications`, `lib/src/desktop`, `lib/l10n`, `packages/rc_ui`, `packages/rc_data`, `packages/rc_e2ee` (robią je inni; potrzebne napisy
pl/en i sposób podłączenia opisz w raporcie). Dozwolone nowe zależności (zaakceptowane przez właściciela): `app_links`, `flutter_web_auth_2`, `record`. Żadnych innych.
Źródła: `docs/research/*.md`, publiczne repo RocketChat/Rocket.Chat (tag 9.1.2), Rocket.Chat.Electron i Rocket.Chat.ReactNative.

1. **Linki systemowe (SYS-04):** `rocketchat://<akcja>?…`, `https://go.rocket.chat/<akcja>?…` i adresy serwera (`/channel/…`, `/group/…`, `/direct/…`, `?msg=`,
   `/invite/…`): jedna czysta funkcja → typ akcji (`auth`, `room`, `invite`, `conference`); użyj istniejącego `lib/src/account_access/invite_link.dart`
   i `MessageLinks`, nie twórz drugiego. Nieznany serwer wymaga zgody użytkownika. `auth` z tokenem z linku: jak w oryginale, ale nigdy bez potwierdzenia
   i nigdy z tokenem w logach. Zimny start i działająca aplikacja (druga instancja na Linuksie i Windowsie przekazuje link pierwszej), kolejka do czasu zalogowania.
2. **Logowanie zewnętrzne (KS-10, KS-11):** lista usług z serwera (OAuth: Google, GitHub, GitLab, własne; SAML; CAS), budowa adresu i `credentialToken`, powrót do
   aplikacji według platformy (`flutter_web_auth_2`; na desktopie to, co ona daje), wymiana na sesję przez istniejącą drogę logowania, 2FA, przerwanie,
   ustawienie nazwy użytkownika po pierwszym logowaniu. Zabezpieczenia: losowy stan, zgodność hosta, brak tokenów w logach i historii. Usług nie zakładaj na
   głównym serwerze testowym; pełną drogę sprawdź na atrapie dostawcy OAuth uruchomionej lokalnie i tylko w testach. Czego nie sprawdzono, opisz.
3. **Obsługiwane wersje (KS-12):** `supportedVersions` z `/api/info`: sprawdzenie podpisu tylko, jeśli da się to zrobić istniejącymi, zaakceptowanymi bibliotekami;
   wynik: w porządku, kończy się wsparcie (ile dni), niewspierana; tylko ostrzeżenie, nigdy blokada.
4. **Nagrania głosowe (MED-07):** nagrywanie `record` w formacie, który przyjmuje serwer i odtwarza oryginał (sprawdź: mp3/ogg/m4a na każdej platformie),
   zgoda na mikrofon z odmową i odmową trwałą, czas, poziom głośności, przerwanie, limit długości i rozmiaru, plik tymczasowy zawsze usuwany, wynik jako
   `MediaSource` do istniejącej wysyłki. `VoiceRecorderCubit` z interfejsem nagrywarki do atrap; zamknięcie pokoju i przejście w tło kończą nagranie.

Testy jednostkowe i `live`. `tool/check.sh --live` przechodzi, `flutter build linux --debug` i `flutter build web` przechodzą. Pakiety systemowe potrzebne na Linuksie
wypisz w raporcie. Raport: `docs/raporty/f7-linki-logowanie-nagrania.md` z opisem klas dla autora ekranów.
