# f11-przeglad-wejscia: niezależny przegląd ekranów wejścia i linków systemowych

Gałąź `pc2/f11-przeglad-wejscia`. Przegląd kodu z fali f9 (`docs/raporty/f9-ekrany-wejscia.md`, commit
scalający „Ekrany wejścia: …”) i tego, jak scalenie połączyło go z trasami `/channel/…?msg=`. Kod
porównywany ze źródłami Rocket.Chat 9.1.2 (tag `9.1.2`) i sprawdzany na jednorazowym serwerze 9.1.2 z
pocztą (mailpit), na którym wolno było zmieniać ustawienia globalne. Serwerów wspólnych (główny i E2EE)
nie dotykałem. Część prób na żywo (REST, aplikacja Linux z WebKitGTK, aplikacja web w headless Chrome)
prowadziły równolegle trzy pomocnicze sesje agenta na tym samym serwerze; wyniki są niżej razem z moimi.

## Znalezione i poprawione

Każdy błąd ma test, który bez poprawki nie przechodził (sprawdzone przed poprawką), i osobny commit.

| # | Commit | Błąd | Test |
|---|---|---|---|
| 1 | `2096c05` | Link systemowy `…/direct/<rid>` (tak wyglądają adresy klienta web i odnośniki do wiadomości w rozmowach bezpośrednich) wołał `im.create` z `rid` jako loginem: błąd zamiast rozmowy. | `system_links_test`: „rozmowa bezpośrednia po rid” |
| 2 | `679020f` | Link do wiadomości, której nie da się pobrać (brak uprawnień, błąd sieci), kończył się „Nie udało się otworzyć linku” i pokój się nie otwierał (na żywo: niedostępna grupa po `rid` z `messageId`). Linki systemowe pytały serwer o wiadomość tylko po to, żeby od razu otworzyć panel wątku; robi to już ekran pokoju po `?msg=` (także dla wiadomości usuniętej i niedostępnej, a `tshow` zostaje na osi jak w oryginale). | „wiadomość niedostępna: pokój otwiera się mimo to” |
| 3 | `400a06e` | Podwójna logika po scaleniu (opis niżej): różnice, które były błędami. | `test/rooms/room_links_test.dart` |
| 4 | `0a9e804` | Przycisk „Zaloguj”/„Otwórz” w oknie zgody miał `autofocus`. Okno pojawia się bez działania użytkownika, więc Enter lub spacja wciśnięte w tej chwili w innym polu logowały tokenem z cudzego linku albo zmieniały serwer (na żywo: jeden Enter potwierdził zmianę serwera w trakcie logowania OAuth). | „Enter i spacja nie potwierdzają okna…” |
| 5 | `e2f7d04` | „Przerwij”/Esc w kroku wymiany tokenu i zamknięcie ekranu logowania (np. zmiana serwera) tylko pomijały wynik `POST login`; sesja wydana przez serwer zostawała ważna. Teraz jest wylogowywana w tle. | `external_login_cubit_test`: „przerwanie w trakcie wymiany tokenu” |
| 6 | `7fc1067` | Logowanie na konto czekające na zatwierdzenie (`error-user-is-not-activated`) albo z niepotwierdzonym e-mailem (`error-invalid-email`) pokazywało „Nieprawidłowa nazwa użytkownika lub hasło”. Serwer odsyła oba kody z HTTP 401 (na żywo). Teraz własne teksty na karcie hasła i 2FA. | `login_cubit_test`, `login_page_test` |
| 7 | `7c7734f` | Odrzucenie pola własnego przy rejestracji (`errorType: Meteor.Error`, kod w `error`, na żywo) dawało „Błąd serwera (Meteor.Error)” zamiast komunikatu przy polach własnych. | `account_access_cubits_test`: „odmowa serwera … rozpoznana” |
| 8 | `ffb88a4` | Domena z `Accounts_BlockedDomainsList` (i domyślnej listy adresów jednorazowych) daje `error-email-domain-blacklisted`; rozpoznawane było tylko `error-invalid-domain` (lista dozwolonych). | jak wyżej |
| 9 | `2318f43` | „Załóż konto i dołącz” przechodziło na `/rejestracja?…&sekret=<token zaproszenia>`. Token działa w trybie Secret URL jak sekret rejestracji (na żywo); na web adres trafia do historii przeglądarki i, po odświeżeniu, do logów serwera aplikacji. Rejestracja bierze token z `InviteFlow`; parametr trasy `sekret` usunięty. | `app_test`: „zaproszenie: rejestracja dostaje token, ale nie ma go w adresie” |
| 10 | `8128c8f` | Filtr powrotu `dalej=` odrzucał `//host`, ale przepuszczał `/\host` (przeglądarka i `Uri.parse` czytają `\` jak `/`). Na web kończyło się to ekranem błędu go_router; przeglądarka nie pozwoliła wyjść na obcy host (`pushState` z obcym originem rzuca), więc to nie było otwarte przekierowanie. Odrzucane są też znaki sterujące i odstępy. | `routes_test`: „nie wychodzi poza aplikację…” |
| 11 | `8ad71a5` | Link do pokoju czekał na listę pokoi 10 s, a lista przychodzi dopiero po pierwszej synchronizacji (na żywo przy wolnym serwerze: do 35 s). Link z zimnego startu kończył się wtedy „Nie należysz do tego pokoju”. Limit = `firstSyncTimeout` (30 s), po którym bramka listy pokoi i tak pokazuje błąd. | `room_links_test`: „czeka na pierwszą synchronizację…” |
| 12 | `4b23197` | „Inna metoda logowania w przeglądarce” nie mieściła się w jednowierszowym przycisku już przy 360–390 px (wielokropek). Krótszy napis „Zaloguj w przeglądarce”; goldeny logowania zewnętrznego odświeżone. | `test/login/service_labels_test.dart` (prawdziwa czcionka) |
| 13 | `283e4d7` | Po zgodzie na logowanie z linku token czekał w `LinkHub.pendingLogin`; gdy serwer z linku nie odpowiadał, nie było komunikatu, a token zostawał w pamięci i logował bez nowego pytania przy późniejszym ręcznym wyborze tego serwera. | „serwer z linku nie odpowiada: token zapomniany, komunikat” |
| 14 | `f89f9af` | **KS-11 nie działał na prawdziwym serwerze.** Krok nazwy pytał `users.checkUsernameAvailability`, do którego 9.1 nie wpuszcza konta bez nazwy (500 „Users must have a username”, `authenticationHono.ts`), więc każda nazwa, także wolna, dawała „Logowanie nie powiodło się”. Błąd sprawdzenia nie przerywa już zapisu (`users.updateOwnBasicInfo` działa); zajętą albo złą nazwę odrzuca zapis kodem `error-could-not-save-identity`, z nowym tekstem „zajęta albo niezgodna z zasadami serwera”. | „serwer odrzuca sprawdzenie nazwy kontu bez nazwy” |
| 15 | `db994b6` | Po „Przerwij”/Esc i po zmianie serwera okno WebKitGTK zostawało otwarte i dało się w nim dokończyć logowanie: serwer wydawał token, którego nikt nie odebrał ani nie wylogował (na żywo liczba tokenów konta rosła). `WebAuthenticator.cancel()`; na Linuksie `clearAll` wtyczki okna zamyka je. | „okno logowania zamykane razem z próbą” |
| 16 | `8fd84ca` | Wylogowanie na `/pokoj/<rid>` dawało `/logowanie?dalej=/pokoj/<rid>`: następne konto lądowało w pokoju poprzedniego (dla grupy prywatnej „Nie znaleziono pokoju” z cudzym `rid` w adresie; na żywo). Po wylogowaniu cel zostaje tylko z ekranów wejścia (np. link z zimnego startu); po odrzuconym tokenie pokój zostaje. | `routes_test`: „po wylogowaniu” |
| 17 | `1997898` | Nieznany adres (na web np. `/invite/<token>` wklejone w pasek) pokazywał surowy, angielski ekran „GoException…” bez motywu. `onException` w routerze prowadzi do listy pokoi. | `app_test`: „nieznana ścieżka…” |

Do tego `f33bf86`: goldeny okna zgody linku (obcy serwer, logowanie z linku, jasny i ciemny motyw, dotyk
i desktop, oraz 320 px z tekstem 200%); raport f9 wymieniał ich brak.

## Podwójna logika po scaleniu (`room_links.dart` i `_findRoom`)

Jeden typ `RoomLinkKind` (`channel`, `group`, `direct`, `live`) i dwie funkcje w
`lib/src/rooms/room_links.dart`: `findLinkedRoom` (pokój po nazwie albo `rid`) i `roomLinkLocation`
(pokój, panel wątku, `?msg=`). Używa ich router dla adresów web i `SystemLinks` dla linków systemowych;
`deep_link.dart` eksportuje typ dalej. Zasady wspólne:

- dopasowanie po `rid` albo nazwie subskrypcji, jak `useOpenRoom` klienta web 9.1.2;
- kanały i grupy prywatne mają wspólną przestrzeń nazw, więc typ z linku tylko podpowiada (najpierw
  dokładny typ i `rid`): stary link `channel/` do kanału zamienionego na grupę dalej działa;
  rozmowy bezpośrednie i omnichannel nie mieszają się z kanałami;
- rozmowa bezpośrednia: najpierw lista konta (`rid` albo login), potem `im.create` przez serwer, jak web;
- lista pokoi z limitem 30 s; błąd listy albo serwera daje „nie znaleziono”, nie wyjątek.

Różnice, które okazały się błędami i zniknęły: adres web `/channel/<grupa>` lądował na liście pokoi, link
systemowy `channel/<rid>` nie znajdował pokoju, router czekał na listę bez limitu, link systemowy
`direct/<rid>` (pkt 1) i pytanie serwera o wiadomość (pkt 2). Zostaje celowa różnica w reakcji: adres web
do nieznanego pokoju prowadzi na listę pokoi (przekierowanie routera nie może pokazać komunikatu), link
systemowy pokazuje „Nie należysz do tego pokoju albo on nie istnieje”.

## Odrzucone i niepoprawione (z uzasadnieniem)

- **Logowanie na cudze konto z okna logowania (login CSRF).** Strona otwarta w oknie logowania (np.
  dostawca OAuth) może przekierować na `rocketchat://auth?host=<nasz serwer>&token=<token swojego konta>`;
  aplikacja loguje bez pytania (na żywo). Powrót z okna w protokole Rocket.Chat nie niesie `state` próby,
  a oficjalny klient mobilny ma tak samo. Po zalogowaniu aplikacja pokazuje komunikat z nazwą konta. Możliwe
  złagodzenie na później: sprawdzić, czy `me.services` z odpowiedzi `login` zawiera wybraną usługę. Linki
  `auth` z systemu (spoza okna) zawsze wymagają zgody.
- **Rezygnacja w kroku nazwy nie unieważnia tokenu.** `POST logout` dla konta bez nazwy zwraca 500 z tym
  samym „Users must have a username” (ograniczenie serwera 9.1); aplikacja próbuje i łapie błąd. Token
  wygaśnie wg ustawień serwera.
- **Okno nie zamyka się na Androidzie i iOS** (pkt 15): `flutter_web_auth_2` nie daje sposobu zamknięcia
  karty ani sesji systemowej. Windows nie był sprawdzany, więc `cancel()` działa tylko na Linuksie.
- **F5 na `/rejestracja` lub `/reset-hasla` na web** wraca do wyboru serwera i gubi cel (serwer nie jest
  jeszcze wybrany). Po pkt 9 nie ginie już sekret z adresu, bo go tam nie ma; rejestrację z zaproszenia
  trzeba wtedy zacząć od linku.
- **Adres web do kanału, do którego konto nie należy,** cicho prowadzi do listy pokoi; web Rocket.Chat
  pokazuje podgląd z „Dołącz”. Podgląd pokoju jest w `lib/src/room_create/**`, poza zakresem.
- **Baner wersji (KS-12): bez błędów.** Logika zgodna z mobile `checkSupportedVersions.ts` (pierwsze
  dopasowanie `major.minor`, wyjątki, najmniejszy próg, `enforcementStartDate`), link tylko http/https
  z hostem. `roles: ["admin"]` w komunikatach nie jest filtrowane — tak samo w mobile (parytet).
  Nie podstawiamy `message.params` i nie dopasowujemy `pt-BR` po regionie; dzisiejsze teksty serwera
  i języki aplikacji (pl, en) tego nie potrzebują.
- **Etykieta pól własnych (`label` w `Accounts_CustomFields`)** jest pomijana przez `CustomFieldDefinition`
  w `rc_core` (web 9.1.2 ją pokazuje); poza zakresem plików. Tekst serwera przy odrzuconym polu
  (`reason`) też ginie — zostaje ogólny komunikat przy polach własnych.
- **Adres Secret URL `<serwer>/register/<sekret>`** nie jest rozpoznawany jako link (mobile też go nie
  obsługuje); rejestracja w tym trybie działa z tokenem zaproszenia. To brak funkcji, nie błąd.
- **Wygląd przy 320 px i 200% tekstu:** tytuł `RcModal` łamie się w środku słowa („Zalogowa|ć”), a długi
  host w oknie zgody zawija się w dowolnym miejscu (także w środku portu); ostrzeżenie „Tego serwera nie
  ma w aplikacji” jest wtedy pod zgięciem (trzeba przewinąć, czytnik je czyta). Układ `RcModal` jest
  w `rc_ui`, poza zakresem. Golden `test/links/goldens/okno-zgody/logowanie_320_tekst200.png` to pokazuje.
- **Poza zakresem, do zgłoszenia:** na web token sesji trafia do adresów awatarów (`rc_uid`/`rc_token`,
  świadomie w `rc_rest`, bo serwer blokuje awatary bez logowania), a klucz `FlutterSecureStorage` leży
  w tym samym `localStorage` co zaszyfrowana sesja (ograniczenie biblioteki). Przy RTT ok. 5 s połączenie
  realtime nie zestawia się (limit uzgadniania 10 s w `rc_realtime`), a synchronizacja na nie czeka;
  bramka pierwszej synchronizacji poprawnie pokazuje wtedy błąd.
- **Wyścig w `rc_e2ee` (poza zakresem, dla zadania E2EE):** gdy konto zamyka się w trakcie startu E2EE
  zakończonego błędem, `E2eClient._start` woła `_setState` po zamknięciu strumienia stanów
  (`Bad state: Cannot add new events after calling close`, `packages/rc_e2ee/lib/src/client.dart`, gałąź
  `on Object catch`). Wychodzi w `test/session/live_test.dart` („ustawienia i uprawnienia … bez sieci”)
  na serwerze z wymuszonym `E2E_Enable` (serwer tego zadania ma to w konfiguracji kontenera); na
  serwerze bez E2EE ten test przechodził w poprzednich falach.

## Tabela: co potwierdzono na żywo

Serwer: Rocket.Chat 9.1.2 tego zadania z mailpitem. „Kod” = commit, na którym sprawdzano: `b41e46c`
(stan wyjściowy, przed poprawkami) albo HEAD po poprawkach.

| Punkt | Potwierdzone na żywo | Platforma | Nie potwierdzone / uwagi |
|---|---|---|---|
| KS-07 rejestracja | Tryby Public, Disabled, Secret URL (bez sekretu, zły, sekret serwera, ważny/wygasły/zużyty token zaproszenia), potwierdzenie e-mail, ręczne zatwierdzanie (`active:false`, logowanie 401 z kodem → pkt 6), pola własne (wymagane, lista, min/max, lista ze spacją; `regexp` nie sprawdza ani serwer, ani web), zasady hasła (`error-password-policy-not-met`), zajęty login i e-mail (także wielkimi literami), zły login i imię, dozwolone i zablokowane domeny (→ pkt 8), powód rejestracji. Rejestracja w aplikacji web (Public, zasady hasła) i Linux (f9). | REST + aplikacja web; mapowanie błędów porównane z kodem cubitu | Ekranów trybów innych niż Public nie klikano w aplikacji (pokryte testami widżetów z odpowiedziami z żywego serwera). Limit `users.register` (rate limiter wymuszony wyłączony w konfiguracji kontenera). |
| KS-08 reset hasła | List w mailpicie z `…/reset-password/<token>`, ustawienie nowego hasła (`resetPassword`), logowanie nowym, stare 401, ponowne użycie tokenu „Token expired”; reset wyłączony → `unavailable`; nieistniejący adres → 200 i ekran tego nie zdradza; w aplikacji web wysyłka prośby i ekran „Jeśli konto istnieje…”. | REST, web | Reset w aplikacji kończy się prośbą; nowe hasło ustawia się na stronie serwera, jak w mobile. |
| KS-09 zaproszenia | Nieistniejący token, zużyty (`maxUses`), wygasły (`expires` przestawione w bazie tego serwera), pokój już dołączony (200 bez `uses`), zbanowany (`validate` OK, `use` → `error-user-is-banned` → stan „zablokowany”), rejestracja z tokenem jako sekretem i dołączenie. Zaproszenie z drugiej kopii (f9) i nieważne zaproszenie z drugiej kopii. | REST, Linux | „Inny serwer” (drugi adres tego serwera) tylko w kodzie i testach. Na web nie ma drogi wejścia z linkiem zaproszenia (brak źródła linków; nieznany adres → lista pokoi, pkt 17). |
| KS-10 logowanie zewnętrzne | OAuth (GitLab z własnym dostawcą testowym) w oknie WebKitGTK: sukces, powrót z hostem `Site_Url` innym niż adres w aplikacji, 2FA e-mail w formularzu serwera, zamknięcie okna → „Logowanie przerwane”, Esc, zły `state` odrzucony przez serwer (PKCE i `state` pilnuje Passport), „Zaloguj w przeglądarce” (hasło na stronie serwera), link `auth` jak z zewnętrznej przeglądarki z drugiej kopii (okno zgody, bez kliknięcia nic, duplikat bez drugiego okna, Anuluj usuwa), zmiana serwera linkiem w trakcie (→ pkt 4, 15). Brak tokenów okna i `accessToken` dostawcy w danych aplikacji. Przyciski ukryte na web. Testy live `external_login_live_test` na tym serwerze. | Linux (WebKitGTK), web | Odmowa i błąd dostawcy: serwer 9.1 nie wraca wtedy do aplikacji (zostaje na swojej stronie; zamknięcie okna działa). OAuth po samym http nie działa w trybie production serwera (ciasteczko `Secure`); próby szły przez pośrednika. CAS: przycisk otwiera `/home`, przepływu nie dokończono; z kodu RC (`cas/middleware.ts`) token wraca przez `window.opener.postMessage`, więc w oknie aplikacji raczej nie zadziała. Prawdziwa zewnętrzna przeglądarka: link zbudowany w formacie `buildAuthDeeplinkURL.ts`, nie przechwycony z Chrome. Android, iOS, macOS, Windows: nie. |
| KS-11 nazwa po pierwszym logowaniu | Krok nazwy z propozycją serwera; na `b41e46c` zapis każdej nazwy kończył się błędem (→ pkt 14); rezygnacja nie unieważnia tokenu (ograniczenie serwera). | Linux | Wynik po poprawce: patrz „Weryfikacja poprawek”. |
| KS-12 baner wersji | Na tym serwerze (9.1, wsparcie do 2027-06-30) baner słusznie się nie pokazuje; podpis listy sprawdzony kluczem w teście live. | REST, web, test live | Komunikatu „kończy się” nie da się wymusić (lista podpisana); stany pokrywają testy i goldeny. |
| SYS-04 linki | Zimny start z linkiem i zapisaną sesją (pokój przewinięty do wiadomości), druga kopia (kod 0), trzy linki naraz (dwa wykonane, obcy serwer → zgoda → „jedno konto naraz”), link w trakcie logowania hasłem (login w polu zostaje, linki po kolei po zalogowaniu), link przy otwartym oknie modalnym (okno zostaje), `?msg=` na osi i w wątku (panel wątku; także z paska adresu na web), wiadomość usunięta („Nie znaleziono wiadomości”), grupa niedostępna (po nazwie „nie należysz”, po `rid` z `messageId` → pkt 2), złośliwe: `%00`, `%0A`, > 4096 znaków, `javascript:`, `user@`, `host=evil.com%40…`, bidi w hoście, krótki token → „Nieprawidłowy link”; punycode → zgoda z surowym `xn--…`; `dalej=` z `//host`, `https://`, `%2F%2F`, `/\host` na web. Pierwsza synchronizacja na koncie z 520 pokojami: normalnie < 2 s; wolny serwer (0,8 s na porcję) < 35 s; zrywanie połączeń → po ok. 30 s błąd z „Spróbuj ponownie”; po powrocie sieci lista sama; ponowienie przy zepsutej sieci → znów błąd po 30 s (bez kręciołka bez końca); zimny start bez sieci → błąd w 5 s, lista sama po powrocie. Hasła, tokeny i sekrety nie trafiają do adresów, historii, `sessionStorage` ani konsoli na web (wyjątek: awatary, wyżej). | Linux, web | Link w trakcie wylogowywania i odtwarzania sesji: tylko testy widżetów (`system_links_test`, zimny start z opóźnionym odczytem sesji). `//host` jako argument drugiej kopii GApplication bierze za plik. Android, iOS, macOS, Windows: nie. |

### Weryfikacja poprawek

Aplikacja Linux zbudowana z HEAD po poprawkach (`1997898`), WebKitGTK, ten sam dostawca i pośrednik:

| Poprawka | Wynik na żywo |
|---|---|
| pkt 14, KS-11 | Konto bez nazwy dostaje propozycję serwera; zajęta nazwa → komunikat przy polu „…zajęta albo niezgodna z zasadami serwera”; wolna nazwa → zalogowano, lista pokoi. |
| pkt 15, okno logowania | Esc w trakcie okna GitLab: okno WebKit znika, aplikacja wraca do formularza, liczba tokenów konta bez zmian (0 → 0). |
| pkt 16, wylogowanie | Wylogowanie w pokoju i logowanie innym kontem → lista pokoi, nie pokój poprzedniego konta. |
| pkt 4, okno zgody | Enter, Enter z klawiatury numerycznej i spacja przy oknie zgody: okno zostaje, bez fokusu na przycisku. |
| pkt 1, `direct/<rid>` | `http://<serwer>/direct/<rid>` z drugiej kopii otwiera rozmowę (konto zalogowane przez pośrednika, dopasowanie po `Site_Url`). |

### Dostawca testowy OAuth (poza repo)

Skrypty dostawcy nie trafiły do repo (nie są częścią testów; pełną drogę OAuth w testach prowadzi
istniejąca atrapa `test/helpers/fake_oauth_server.dart`). Jak go odtworzyć:

- Custom OAuth wymaga w Rocket.Chat 9.x licencji `oauth-enterprise`, więc dostawca udaje GitLab:
  `API_Gitlab_URL` = adres dostawcy, `Accounts_OAuth_Gitlab_id` i `_secret`, `Accounts_OAuth_Gitlab=true`.
- Skrypt Pythona (tylko biblioteka standardowa): `/oauth/authorize` to strona z przyciskami (zezwól jako
  użytkownik z nazwą, bez nazwy, z 2FA; odmów; błąd dostawcy; zły `state`; „cudza strona” z linkiem
  `rocketchat://auth`), do tego `/oauth/token` i `/api/v4/user`. Nasłuchuje na adresie bramy sieci
  dockera, widocznym i dla kontenera serwera, i dla aplikacji na hoście.
- Serwer w trybie production ustawia ciasteczko `oauth` z `Secure`, którego WebKitGTK nie odsyła po http.
  Przed serwerem stoi więc drugi mały pośrednik (asyncio): dodaje `X-Forwarded-Proto: https`, zdejmuje
  `Secure`/`SameSite=None` z `Set-Cookie` i przepuszcza WebSocket. Aplikacja łączy się przez pośrednika,
  a `Site_Url` zostaje adresem serwera, co przy okazji sprawdza przyjmowanie hosta `Site_Url`.
- 2FA e-mailem wymaga SMTP (mailpit) i konta starszego niż 30 min (serwer pomija 2FA w OAuth tuż po
  założeniu konta, `getRememberDate`).

## Wyniki testów

- `tool/check.sh --golden` po ostatnim commicie kodu: **wszystkie kroki OK** (pub get, format, analyze,
  testy flutchat, rc_core, rc_data, rc_e2ee, rc_realtime, rc_rest, rc_ui).
- `tool/check.sh --live` z `RC_URL` = serwer tego zadania (głównego serwera nie wolno było używać):
  wszystko OK poza dwoma testami w kodzie, którego ta gałąź nie zmienia (`git diff b41e46c..HEAD --
  packages` jest pusty, a `lib/src/session/**` nietknięte):
  - `test/session/live_test.dart` „ustawienia i uprawnienia z serwera są dostępne bez sieci”: wyścig
    w `rc_e2ee` opisany wyżej; ten serwer ma `E2E_Enable` wymuszone w konfiguracji kontenera, główny
    serwer nie (tam test przechodził w poprzednich falach). Powtarzalny.
  - `packages/rc_rest/test/live_test.dart` „komplet zmian flutchat-history (count 3)”: „strona bez
    postępu” — w danych seed tego serwera więcej niż 3 wiadomości mają ten sam `_updatedAt`, więc
    kursor `updatedMessages` przy `count: 3` stoi w miejscu. Prawdziwe ograniczenie stronicowania
    w `rc_rest` (poza zakresem), zależne od danych; przy `count` 7 i 13 przechodzi. Raz przeszedł,
    raz nie (zależnie od tego, które wiadomości trafiają na granicę strony).
- Testy live logowania zewnętrznego (`test/external_login/external_login_live_test.dart`) na tym
  serwerze: 3/3 OK.
- Testy obszaru: `test/links`, `test/rooms/room_links_test.dart`, `test/login`, `test/account_access`,
  `test/external_login`, `test/app` — wszystkie przechodzą; goldeny w `test/login`, `test/account_access`,
  `test/links`, `test/first_sync`, `test/server_support` — 78 OK.

## Czego nie zrobiono

- Platformy Android, iOS, macOS i Windows (nie da się ich uruchomić na Linuksie); zamykanie okna
  logowania (pkt 15) tylko na Linuksie.
- CAS do końca i prawdziwa zewnętrzna przeglądarka (wyżej).
- Czytnik ekranu na żywo (Orca) i dart2wasm; dostępność sprawdzona testami widżetów (semantyka,
  kolejność Tab, fokus po błędzie) i goldenami.
- Rzeczy poza zakresem plików wymienione w „Odrzucone…” (etykiety pól własnych, `RcModal` przy 200%,
  wyścig `rc_e2ee`, token w adresach awatarów).
