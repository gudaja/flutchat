# f12-naprawy: NAP-01…NAP-06

Gałąź `pc2/f12-naprawy`. Pozycje z sekcji „Do naprawy” w `docs/BACKLOG.md`, znalezione w przeglądzie f11
(`docs/raporty/f11-przeglad-wejscia.md`). Kod porównywany ze źródłami Rocket.Chat 9.1.2 (tag `9.1.2`),
sprawdzany na jednorazowym serwerze 9.1.2 (`http://localhost:3200`). Z serwera korzystało równolegle inne
zadanie, więc zakładałem tylko własne konta i pokoje (po testach usunięte), a każde zmienione ustawienie
przywracałem od razu.

Każdy błąd ma test, który bez poprawki nie przechodził (sprawdzone na kodzie sprzed poprawki), i osobny
commit.

| # | Commit | Krótko |
|---|---|---|
| NAP-01 | `3e98d40` | zmiany i usunięcia pokoju nie giną przy stronicowaniu `chat.syncMessages` |
| NAP-02 | `cafddad` | E2EE: bez `Bad state` i bez nadpisania stanu po zamknięciu w trakcie operacji |
| NAP-03 | `6743dda` | token z okna logowania dla konta bez wybranej usługi jest wylogowywany |
| NAP-04 | `fd9c92e` | etykiety pól własnych i powód odmowy serwera przy rejestracji |
| NAP-05 | `22b0d83` | `RcModal` i okno zgody linku przy 320 px i tekście 200% |
| NAP-06 | `e6a9a5c` | połączenie realtime zestawia się przy opóźnieniu 5 s |

## NAP-01: grupa wiadomości o tym samym `_updatedAt` większa niż strona

**Przyczyna.** `chat.syncMessages` w 9.1.2 (`apps/meteor/server/publications/messages.ts`) w trybie
z kursorem (`type`, `next`, `count`) pyta `_updatedAt > kursor` z limitem `count + 1`, sortuje zawsze po
`_updatedAt` (także usunięte, choć dokumentacja mówi o `ts`) i podaje `next` z przedostatniego elementu.
Dla grupy o jednym `_updatedAt` większej niż strona `next` wskazuje czas grupy, a następne zapytanie
`$gt` pomija jej resztę. Tak powstaje grupa przy zmianie nazwy użytkownika albo usunięciu wielu wiadomości
naraz. Klient cofał kursor o 1 ms (`next - 1`), więc pobierał w kółko tę samą stronę: synchronizacja
w `rc_data` stawała na wykrywaniu zastoju („strona bez postępu”), a część zmian i usunięć ginęła.
Serwer nie ma kursora złożonego (czas + id). Jedyny sposób na resztę grupy to tryb `lastUpdate`
(`handleWithoutPagination`), który oddaje wszystkie zmiany i usunięcia po podanym czasie bez limitu.

**Poprawka** (`packages/rc_rest/lib/src/rest_api.dart`, `_changes`):
- strona zmian, której pierwszy element ma `_updatedAt` równe `next` (grupa wypełnia stronę): reszta
  pobierana jednym żądaniem `lastUpdate = next - 1 ms` i zwracana jako ostatnia strona (`next: null`);
- strona usunięć z `next`: serwer sortuje usunięte malejąco w obrębie grupy, więc nie da się bezpiecznie
  stronicować dalej. Usunięcia od kursora pobiera jedno żądanie `lastUpdate`;
- w pozostałych przypadkach jak dotąd `next - 1` (wiadomości z granicy strony przychodzą drugi raz,
  co jest nieszkodliwe).

Kontrakt `updatedMessages`/`deletedMessages` w `rc_core` ma opis: strona może być większa niż `count`,
a `next == null` oznacza koniec. `rc_data` nie wymagało zmian. Wykrywanie zastoju zostaje jako
zabezpieczenie, z komentarzem.

**Dowód.**
- `rest_api_test.dart`: atrapa wiernie odtwarzająca zapytania 9.1.2 (także odwróconą kolejność usuniętych).
  Grupa na początku, w środku, tuż za kursorem i na końcu, dla zmian i usunięć, oraz grupa większa niż
  strona. 8 nowych testów padało bez poprawki.
- Na żywo, przed poprawką: przy `count=1` po usunięciu 4 wiadomości od najnowszej serwer oddał w trybie
  kursora 1 z 4, a `lastUpdate` zwrócił wszystkie 4.
- Nowy `packages/rc_rest/test/sync_live_test.dart` (tag `live`): własne konto i grupa, 12 wiadomości,
  zmiana nazwy konta (jedna grupa `_updatedAt`), strony po 3; usunięcie 8 wiadomości, strony po 2. Bez
  poprawki: „strona bez postępu” przy zmianach i 2 z 8 usunięć. Z poprawką: komplet.

**Inne stronicowania** (sprawdzone w źródłach 9.1.2): `chat.syncThreadMessages`, `subscriptions.get`,
`rooms.get` i `emoji-custom.list` są bez limitu. `rooms.history` stronicuje po `ts` (`loadRoomHistory.ts`)
i przy grupie o jednym `ts` większej niż strona też zgubiłby resztę grupy, a serwer nie daje sposobu, żeby
ją dobrać (brak `lastUpdate` dla historii). W zwykłym użyciu `ts` jest w milisekundach i nie powtarza się
w takiej liczbie, więc zostawiam to jako ograniczenie (zdarzyć się może przy imporcie). Opisane niżej.

## NAP-02: wyścig zamknięcia w `rc_e2ee`

**Przyczyna.** `E2eeClient` emitował stan po `await` bez sprawdzenia, czy kontroler jest zamknięty
(`dispose` w trakcie startu, `resetKeys`, `stop`). `_states.add` po `close` rzucał
`Bad state: Cannot add new events after calling close`. Błąd startu przerwanego przez `stop` nadpisywał
też stan po zatrzymaniu.

**Poprawka** (`packages/rc_e2ee/lib/src/client.dart`): przejrzałem wszystkie emisje po `await`.
`_setState` nic nie robi po zamknięciu strumienia. Błąd w `_start` ustawia stan błędu tylko wtedy, gdy
epoka się nie zmieniła i to nie jest przerwanie. W przeciwnym razie idzie ścieżką przerwania, łącznie
z usunięciem zapisanych kluczy przy „zapomnij”. `enterPassword` przy błędnym formacie sprawdza epokę,
zanim zgłosi błąd hasła.

**Dowód.** `keys_test.dart`: 4 nowe testy (dispose i stop w trakcie nieudanego startu, dispose w trakcie
`resetKeys`, dispose w trakcie `stop`). Wszystkie padały bez poprawki. `rc_e2ee`: 95/95. Test aplikacji
`test/session/live_test.dart` („ustawienia i uprawnienia z serwera są dostępne bez sieci”) przechodzi na
żywo.

## NAP-03: konto z okna dostawcy a wybrana usługa

**Przyczyna.** Po logowaniu w oknie dostawcy (OAuth, SAML, CAS) aplikacja przyjmowała każdą wydaną
sesję. Jeśli w oknie zalogowano się na konto bez wybranej usługi (np. przeglądarka miała już sesję
Rocket.Chat innego konta albo dostawca przekierował na hasło), użytkownik trafiał na nie to konto, o które
prosił.

**Co mówi serwer** (źródła 9.1.2 i próby na żywo):
- `GET me` (projekcja `services: 1`) daje `isOAuthUser: true` dla konta z dowolną usługą zewnętrzną
  (Google, SAML, CAS, Apple, GitLab, LDAP…), ale z nazwy pokazuje w `services` tylko `github` i `gitlab`
  (`getUserInfo.ts`);
- `POST login` (`getDefaultUserFields`) pokazuje tylko `services.github`, `services.gitlab` i hasło.

Na żywo dopisałem tymczasowo własnemu kontu (w bazie, konto potem usunięte) `services.google`, `saml`,
`cas`, `apple`, `gitlab` i `ldap`. Wynik zgodny z powyższym.

**Poprawka.** Nowa metoda `RcExternalAuthApi.accountServices(Session)` (`rc_core`, implementacja
w `rc_rest`): `GET me` → `({bool? external, Set<String>? named})`. W aplikacji
`accountMayUseService` (`lib/src/external_login/login_services.dart`):
- konto bez żadnej usługi zewnętrznej (`isOAuthUser: false`) nie mogło przyjść z okna dostawcy, więc
  sesja jest odrzucana;
- dla GitHuba i GitLaba (serwer podaje je z nazwy) wymagane jest, żeby wybrana usługa była na liście;
- dla pozostałych usług serwer nie mówi, która to usługa, więc wystarczy „jakaś usługa zewnętrzna”.
  Nie zgaduję dalej;
- brak informacji (błąd `me`, brak pól) = dotychczasowe zachowanie (sesja przyjęta);
- link z tokenem i „inna metoda w przeglądarce” nie są sprawdzane (nie ma wybranej usługi).

Przy niezgodności sesja jest wylogowywana w tle (jak przy „Przerwij”), a ekran pokazuje
`externalLoginOtherAccount` („Okno logowania zwróciło konto, które nie loguje się przez wybraną
usługę. Logowanie przerwano, a sesję tego konta zamknięto.”).

**Dowód.** `external_login_cubit_test`: grupa „konto z okna logowania a wybrana usługa” (9 testów,
4 padały bez poprawki). `external_auth_api_test` dla nowej metody. `rc_rest` `live_test`: konto z hasłem
ma `external: false`. `test/external_login/external_login_live_test.dart` (pełna droga OAuth przez atrapę
dostawcy na prawdziwym serwerze, konto z hasłem): bez poprawki sesja była otwierana, z poprawką
`otherAccount`, wołane są `/api/v1/login` i `/api/v1/me`, a token jest unieważniony (`login {resume}`
odrzucony).

## NAP-04: pola własne rejestracji

**Przyczyna.** `CustomFieldDefinition` nie czytało `label` z `Accounts_CustomFields`, więc ekran
rejestracji pokazywał techniczną nazwę pola. Odmowa serwera (`validateCustomFields.js`:
`error-user-registration-custom-field` z `reason` „Field X is required”, „Value for field X is invalid”,
„Max length of field X N”, „Min length of field X N”) dawała tylko ogólny komunikat, bez wskazania pola.

**Poprawka.**
- `rc_core`: `CustomFieldDefinition.label` (przycięte, puste → `null`), `title` (= `label ?? name`, jak
  `CustomFieldsForm.tsx` klienta web), `label` w `==`/`hashCode`. Nowa klasa `CustomFieldRejection.parse`
  (pole, rodzaj błędu, granica). `RcApiException` ma nowe opcjonalne pole `serverReason` (`reason`
  z odpowiedzi), ustawiane w `mapErrorResponse` w `rc_rest`.
- Ekran rejestracji: etykieta `title`, błąd przy odrzuconym polu (z granicą z serwera), fokus w tym polu,
  ogólny komunikat z nazwą pola albo z tekstem serwera, gdy pola nie da się rozpoznać.
- Ekranów profilu nie ruszałem. Mogą użyć `title` i `CustomFieldRejection.parse`.

**Dowód.** Na żywo tymczasowo ustawiłem `Accounts_CustomFields` (pole z `label` i `maxLength: 5`)
i zaraz przywróciłem. Odpowiedzi „Field dzial is required” i „Max length of field dzial 5” są w teście
`profile_api_test` jako dane z serwera. `registration_page_test`: grupa „pola własne serwera” (3 testy,
padały bez zmian ekranu). Testy `account_access_test` w `rc_core`. `account_access`: 92 testy OK.

## NAP-05: `RcModal` i okno zgody przy 320 px i 200% tekstu

**Przyczyna.** Tytuł `RcModal` stał poza przewijanym obszarem obok przycisku zamykania. Przy 320 px
i 200% tekstu długie słowo w tytule łamało się w środku, a tytuł zabierał miejsce treści. Treść przewijała
się bez żadnego znaku, że jest coś niżej. W oknie zgody linku długi host łamał się w przypadkowym miejscu,
a ostrzeżenie o nieznanym serwerze było na końcu treści, poza ekranem (1360 px treści przy 584 px okna).

**Poprawka.**
- `packages/rc_ui/lib/src/components/rc_modal.dart`: tytuł i treść w jednym przewijanym obszarze
  z widocznym paskiem przewijania, gdy jest co przewijać. Przycisk zamykania nad obszarem
  (`PositionedDirectional`). Tytuł zmniejszany tylko wtedy, gdy najdłuższe słowo nie mieści się w linii.
  Nad stopką linia `strokeLight` z motywu, dopóki poniżej jest niewidoczna treść. Kolory i rozmiary
  tylko z motywu.
- `lib/src/links/server_address.dart`: `serverLabelBreakable` (miejsca łamania U+200B po `.`, `/`, `-`
  i przed `:` portu; adres IPv6 i schemat w całości). `serverLabelInline` bez zmian.
- `lib/src/links/system_links.dart`: w oknie zgody najpierw ostrzeżenie (znany albo nieznany serwer,
  nieznany pogrubiony), potem wstęp, host i podpowiedź. Czytnik ekranu dostaje host bez znaków łamania
  (`semanticsLabel`). Klucze arb `linkConfirmLoginBody` i `linkConfirmServerBody` zastąpione przez
  `linkConfirm{Login,Server}{Lead,Hint}`.

**Dowód.** `rc_modal_test`: tytuł przy 200% bez łamania słowa (pozycje znaków), pasek i linia przy długiej
treści, brak obu przy krótkiej. `server_label_test`: miejsca łamania. `system_links_test`: „320 px, tekst
200%: ostrzeżenie widoczne bez przewijania” (ze starym układem pada). Goldeny okna zgody
(`test/links/goldens/okno-zgody/`) odświeżone i obejrzane. Przy okazji: test „skala 1,5” w `rc_modal_test`
wcześniej w ogóle nie skalował tekstu (skalę nadpisywał `useFixedView`), teraz skaluje.

## NAP-06: limit uzgadniania połączenia w `rc_realtime`

**Przyczyna.** `handshakeTimeout` (10 s) liczył się od rozpoczęcia łączenia do ramki `connected`, czyli
obejmował TCP, upgrade WebSocket i `connect`/`connected`, co daje trzy okrążenia sieci (z TLS więcej).
Przy RTT 5 s to ok. 15 s, więc klient zrywał każde połączenie po 10 s i ponawiał bez końca.

**Poprawka** (`packages/rc_realtime/lib/src/{config,ddp_realtime}.dart`):
- nowe pole `DdpConfig.openTimeout` (domyślnie 30 s): od rozpoczęcia do otwarcia gniazda (DNS, TCP, TLS,
  upgrade). Sieć, która nic nie przenosi, wychodzi po tym czasie;
- `handshakeTimeout` liczy się od wysłania `connect` i jest wydłużany o zmierzony czas otwierania gniazda.
  W szybkiej sieci serwer, który nie odpowiada na `connect`, wychodzi jak dotąd po 10 s. W wolnej limit
  rośnie razem z opóźnieniem;
- ping po ciszy (`pingTimeout`) i sprawdzenie gniazda w `reconnectNow` (`probeTimeout`, 2 s) czekają co
  najmniej dwa okrążenia zmierzone między `connect` a `connected`. Wcześniej przy RTT 5 s `reconnectNow`
  (np. po powrocie aplikacji na pierwszy plan) zrywał zdrowe połączenie. Cisza 35 s i brak `pong` nadal
  kończą martwe połączenie.

Zmiana `DdpConfig` jest zgodna wstecz (nowe pole z wartością domyślną).

**Dowód.**
- Nowy pośrednik TCP `test/support/slow_proxy.dart`: opóźnia każdy kawałek o pół RTT, dane klienta
  dodatkowo o RTT od przyjęcia połączenia (uzgadnianie TCP), łączy się z serwerem dopiero z pierwszymi
  danymi. Ma tryby „sieć bez przepływu” i „zamrożenie” otwartych połączeń.
- `slow_network_test.dart` (prawdziwy zegar, `FakeDdpServer`): RTT 5 s z domyślnymi limitami, połączenie
  zestawia się za pierwszym razem (ok. 25 s), a `reconnectNow` nie zrywa gniazda. Na starym kodzie:
  „brak odpowiedzi na connect” po 10, 21, 33 i 47 s i brak połączenia. Dalej: sieć bez przepływu daje
  `waiting` po `openTimeout`, a zamrożone zestawione połączenie daje `waiting` po ciszy i braku `pong`
  (< 4 s przy skróconych limitach).
- `ddp_realtime_test.dart` (fałszywy zegar): 4 nowe testy z dokładnymi granicami (otwieranie 25 s nie
  przerywa, nieotwarte w 30 s → `waiting`; limit na `connected` = 10 s + czas otwarcia; odpowiedź po 12 s
  przy otwarciu 6 s zostaje; ping i sprawdzenie czekają dwa okrążenia, a po szybkim połączeniu znów 2 s).
  Wszystkie 4 padały na starym kodzie. Dotychczasowy test „brak connected w 10 s…” przechodzi bez zmian.
- `live_test.dart` (tag `live`): przez pośrednika z RTT 5 s do prawdziwego serwera połączenie jest
  `connected` za pierwszym razem, a wiadomość w obserwowanym pokoju dochodzi (ok. 27 s). Na starym kodzie
  „brak odpowiedzi na connect” co ok. 10 s.

Przy okazji wyszło, że serwer testowy zamyka połączenie TCP, przez które przez ok. 5 s nie przyszło
żądanie HTTP. Pierwsza wersja pośrednika łączyła się z serwerem od razu, więc to wyglądało jak błąd. Poza
taką atrapą problem nie występuje: prawdziwy serwer widzi połączenie razem z pierwszymi danymi.

## Wyniki testów

- `tool/check.sh --golden`: wszystkie kroki OK (format, analyze, testy 7 pakietów razem z goldenami).
- `tool/check.sh --live` z `RC_URL` serwera jednorazowego: wszystkie kroki OK. Osobno sprawdziłem, że testy
  live naprawdę się wykonały, a nie zostały pominięte: `rc_rest` 58, aplikacja 10, `rc_realtime` 4.
  Testy `live-e2e` same się pomijają (bez `RC_E2E_URL`).
- Liczby z przebiegów w trakcie pracy: `rc_ui` 1020 testów, goldeny `rc_ui` 374, goldeny aplikacji 199,
  `rc_e2ee` 95, `rc_realtime` 91 (bez live), testy `external_login`, `login` i `links` 268,
  `account_access` 92.
- `flutter analyze` i `dart analyze` bez uwag.

## Decyzje

- **Zmiana kontraktu `RcExternalAuthApi`**: nowa metoda `accountServices`. To jedyna niezgodna zmiana
  interfejsu (klasy implementujące go muszą ją dodać). Implementacje w repo: `rc_rest` i atrapa
  w `test/helpers/external_login_fakes.dart`, obie uzupełnione. Typ wyniku nazywa się
  `AccountExternalServices`, bo `AccountServices` to już klasa aplikacji.
- **`RcApiException.serverReason`** zamiast `reason`: `RcE2eBlockedException` (podklasa) ma już pole
  `reason` innego typu. Pole jest opcjonalne, więc istniejące wywołania się nie zmieniają.
- **NAP-01, koszt obejścia**: żądanie `lastUpdate` nie ma limitu, więc przy dużej grupie (np. zmiana nazwy
  konta z tysiącami wiadomości w pokoju) pobiera całą grupę naraz, a przy usunięciach także wszystkie
  zmiany od kursora (serwer zawsze zwraca obie listy, a klient bierze tylko usunięcia). To jedyna droga
  bez utraty danych w 9.1.2. Zdarza się rzadko (tylko gdy grupa wypełnia stronę).
- **NAP-03, granica pewności**: dla usług innych niż GitHub i GitLab serwer nie mówi, która usługa jest
  przypięta do konta. Sprawdzam tylko, czy jakaś jest. Konto z Google, które zaloguje się przez okno SAML
  (gdy przeglądarka ma już sesję), nie zostanie rozpoznane. Dokładniejsza informacja wymagałaby uprawnień
  administratora albo zmian po stronie serwera.
- **NAP-03, test live OAuth** (`external_login_live_test.dart`) oczekuje teraz `otherAccount`: atrapa
  dostawcy loguje na konto z hasłem, więc to właśnie jest przypadek z błędu. Unieważnienie tokenu jest
  sprawdzane, zanim atrapa zostanie zamknięta. Test sam niczego nie wylogowuje (sprząta tylko po porażce).
- **NAP-05**: klucze arb `linkConfirmLoginBody` i `linkConfirmServerBody` usunięte i zastąpione przez
  cztery nowe (`Lead`/`Hint`). Używało ich tylko okno zgody. Pliki `lib/l10n/generated` zregenerowane.
- **NAP-06**: zamiast podnieść jeden limit (np. do 30 s), co spowolniłoby wykrywanie milczącego serwera
  w dobrej sieci, limit na `connected` dopasowuje się do zmierzonego czasu otwarcia. `idleTimeout` (35 s)
  się nie zmienia.
- **Ustawienie `Accounts_CustomFields` na serwerze**: przed zmianą nie odczytałem pierwotnej wartości
  (filtr `query` w `settings.public` jest ignorowany) i przywróciłem pustą. Dziennik zdarzeń serwera
  (`settings.changed`) potwierdził, że pierwotna wartość była pusta, więc stan serwera jest jak przed
  testem.

## Czego nie zrobiłem

- `rooms.history` przy grupie wiadomości o jednym `ts` większej niż strona nadal gubi resztę grupy
  (opis w NAP-01). Serwer 9.1.2 nie pozwala jej dobrać. Do rozważenia, jeśli importy staną się ważne.
- Synchronizacja i bramka pierwszej synchronizacji poza `rc_realtime` (np. `firstSyncTimeout` 30 s)
  mają własne limity. Przy RTT 5 s i TLS samo zestawienie realtime z logowaniem i subskrypcjami trwa
  25–35 s, więc może się zbliżać do tych limitów. To poza zakresem plików tego zadania.
- `docs/research/02-realtime-ddp.md` (opis domyślnych limitów DDP) i odhaczenie pozycji w
  `docs/BACKLOG.md` są poza moim zakresem plików. Do zrobienia przy scalaniu.
- Nie uruchamiałem aplikacji na Xvfb. Układ okien z NAP-05 sprawdzają goldeny (obejrzane), zachowanie
  NAP-03 test live z prawdziwym serwerem, a NAP-06 test live przez wolnego pośrednika.
- Ekrany profilu (pola własne, odmowa serwera) bez zmian, zgodnie ze zleceniem. Mają gotowe
  `CustomFieldDefinition.title` i `CustomFieldRejection.parse`.
