# Raport f2-fundament: limity serwera, ustawienia bez sieci, wersje i licencja

Gałąź `pc2/f2-fundament`. Zmiany tylko w `packages/rc_core`, `packages/rc_rest`, `packages/rc_data`, `lib/src/session`,
`test/session` i (w zakresie dozwolonym zleceniem) w `lib/src/permissions/permissions_cubit.dart`. Bez nowych zależności,
bez zmian w `lib/l10n`, `lib/src/room`, `packages/rc_ui`.

## 1. Odpowiedź 429 (F-01)

### Sprawdzone na serwerze i w jego kodzie
- Limit jest sprawdzany **przed** wykonaniem endpointu (`ApiClass.ts`, `_internalRouteActionHandler`: `enforceRateLimit`
  stoi przed walidacją i akcją). Odpowiedź 429 znaczy więc, że serwer niczego nie zrobił.
- Treść 429 w 9.1.2: `"Error, too many requests. Please slow down. You must wait N seconds before trying this endpoint again.
  [error-too-many-requests]"`; nagłówki `X-RateLimit-Limit/Remaining/Reset` (reset w epoch ms) idą przy każdym limitowanym
  żądaniu, także udanym. Klucz limitu: IP + metoda + trasa.
- Powtórka `chat.sendMessage` z tym samym `_id` (sprawdzone we własnej grupie, potem usuniętej): `400 "Cannot read properties
  of undefined (reading 'u')"`, oryginał bez zmian, w historii jedna wiadomość. Istniejąca ścieżka `sendMessage` (sprawdzenie
  `chat.getMessage`) to obsługuje, więc wysyłkę uznałem za bezpieczną do ponowienia.

### Zachowanie klienta (`packages/rc_rest/lib/src/http.dart`, `rate_limit.dart`)
- `RateLimitPolicy(maxRetries: 3, maxWait: 90 s, clock: RetryClock)` w konstruktorach `DioRestApi` i `DioServerApi`;
  `RateLimitPolicy.none` wyłącza czekanie. Zegar (`now` + `schedule` z `Timer`) jest wstrzykiwany, testy nie czekają naprawdę.
- Czas czekania: liczba z komunikatu → `Retry-After` → `X-RateLimit-Reset` względem nagłówka `Date` → 60 s (jak dotąd).
- Gdy kolejne czekanie przekroczyłoby `maxWait` albo skończyły się ponowienia, wywołanie kończy się dotychczasowym
  `RcRateLimitedException` (z ostatniej odpowiedzi 429).
- Ponawiane: wszystkie operacje `DioRestApi` poza `logout` (odczyty, `chat.sendMessage` z własnym `_id`, `chat.update`,
  `chat.delete`, `chat.react` z jawnym `shouldReact`, odczyt/nieodczyt, ulubione, ukrycie, `im.create`, status, preferencje),
  w `DioServerApi`: `/api/info`, `settings.public`. **Nie ponawiane:** `login`, `users.2fa.sendEmailCode`, `logout`.
- Wspólny limit trasy (`RouteLimit`, klucz: metoda + adres bez zapytania): po 429 trasa jest zablokowana do czasu z odpowiedzi.
  Inne żądania do tej trasy czekają, zamiast po kolei dostawać 429. Po blokadzie najpierw idzie jedno żądanie próbne, reszta
  czeka na jego wynik (gdy znów 429, czekają dalej). Udana odpowiedź z `X-RateLimit-Remaining: 0` też blokuje trasę do
  odnowienia limitu. Żądanie nieponawiane (np. logowanie) przy zablokowanej trasie od razu dostaje `RcRateLimitedException`
  z pozostałym czasem, bez wysyłania.
- `close()` klienta i `CancelToken` (parametr `RcHttp.send/call`) przerywają czekanie od razu: wynik to `RcRateLimitedException`,
  timer jest odwołany, nic więcej nie idzie do serwera.

## 2. Ustawienia i uprawnienia bez sieci (F-04)

- Nowa tabela `server_cache (kind, id, value JSON)`; `kind` = `setting` albo `permission`. Schemat w wersji 2, krok migracji
  `2` tworzy tabelę na schemacie wersji 2 (`Schema2` z `database.steps.dart`), a nie na bieżących klasach tabel.
- Zrzuty schematu przeniesione do `packages/rc_data/drift_schemas/rc_data/` (układ wymagany przez
  `dart run drift_dev make-migrations`), dodany `drift_schema_v2.json`, wygenerowane `lib/src/db/database.steps.dart`
  i `test/drift/rc_data/generated/`.
- `SyncedAccount` (implementuje też nowy kontrakt `PermissionsCache` z `rc_core`):
  - po utworzeniu wczytuje pamięć w tle; `cacheRestored` nigdy nie kończy się błędem (błąd odczytu idzie do `onError`);
  - `watchSettings()` od pierwszej wartości daje zapamiętane ustawienia; `replaceSettings` (świeże z serwera) zastępuje
    je w całości i zapisuje; zmiana ze zdarzenia DDP zapisuje jedno ustawienie; daty z EJSON zapisywane jako ISO-8601;
  - świeże dane, które przyszły przed końcem odczytu, nie są nadpisywane zapamiętanymi;
  - `cachedPermissions` / `cachePermissions(roles)`; `wipe` czyści tabelę (przez `deleteEverything`) i pamięć uprawnień;
  - zapisy idą po kolei, `close` czeka na ich koniec, zapis po `wipe` jest ignorowany.
- `openAccount` nie czeka na sieć; czeka tylko na odczyt pamięci, najwyżej `cacheWaitLimit` (10 s, zabezpieczenie na bazę
  w przeglądarce, która nie odpowiada). Błąd odczytu nie przerywa otwarcia. Gdy pamięć wczyta się po limicie, ustawienia
  przychodzą zwykłą zmianą w `watchSettings`.
- `Account.permissionsCache` (nowe pole) i `PermissionsCubit(cache: …)`: stan startowy z pamięci (`Permissions(roles)` zamiast
  `Permissions.unknown`), każde udane pobranie zapisuje role. Zmiana w cubicie: konstruktor i jedna linia po pobraniu.
  Aplikacja jeszcze nie tworzy `PermissionsCubit`; przy jego podłączeniu trzeba podać `cache: account.permissionsCache`.

## 3. Wersja i licencja (F-07, KS-01)

- `ServerInfo.versionSupport` → `ServerVersionSupport.{supported, outdated, unknown}`; minimum `minimumServerVersion = 9.0`
  (kształty błędów 9.0, `rooms.history` od 8.9). Liczą się `major.minor`; napis nie do odczytania daje `unknown`. Tylko ostrzeżenie.
- `ServerInfo.logo` → `ServerLogo(url, isSvg, isDefault)` z `Assets_logo`: `url` (logo wgrane) ma pierwszeństwo przed
  `defaultUrl`; ścieżki względne łączone z adresem serwera z podkatalogiem, adres pełny zostaje, inne schematy i złe wartości
  dają `null`. Nazwa i logo z jednego `settings.public?_id=Site_Name,Assets_logo`; pusta nazwa to `null`. Obrazka nie rysuję.
- Licencja: `RcRestApi.license()` → `ServerLicense(status: unknown|community|licensed, modules, trial)` z `licenses.info`.
  Na serwerze: endpoint wymaga logowania (bez niego 401), konto bez praw administratora dostaje `activeModules`,
  `hasValidLicense`, `trial` (bez limitów i treści licencji). Publicznego odpowiednika nie ma. Każdy błąd albo brak endpointu
  (404 tekstowe na starszym serwerze, zły kształt, sieć) daje `ServerLicense.unknown`, bez wyjątku.

## Testy

| Plik | Testów | Co sprawdza |
|---|---|---|
| `packages/rc_rest/test/rate_limit_test.dart` | 19 | czekanie z komunikatu i z nagłówków, limit ponowień i łącznego czekania, `none`, ponowienie wysyłki z tym samym `_id` bez `getMessage`, idempotentne zapisy, brak ponowień logowania/2FA/wylogowania, blokada logowania bez wysyłki, `discover` po 429, `close` i `CancelToken` w czasie czekania, wspólny limit trasy z żądaniem próbnym, ponowne 429 próby, `X-RateLimit-Remaining: 0` |
| `packages/rc_rest/test/rest_api_test.dart` | +8 | licencja: community, z modułami, 404/403/500/zły kształt/sieć → nieznana |
| `packages/rc_rest/test/server_api_test.dart` | +4 | logo domyślne SVG w podkatalogu, własne przed domyślnym, pełny adres, brak/złe wartości |
| `packages/rc_core/test/models_test.dart` | +4 | ocena wersji, licencja nieznana |
| `packages/rc_data/test/server_cache_test.dart` | 6 | trwałość po ponownym otwarciu, zmiana na żywo i data EJSON, zastępowanie w całości, świeże przed odczytem, `wipe`, błąd bazy |
| `packages/rc_data/test/drift/rc_data/migration_test.dart` | 2 | schemat po migracji 1→2 równy nowemu, dane wszystkich tabel z v1 zostają |
| `test/session/open_account_test.dart` | +5 | ustawienia z pamięci bez sieci, `PermissionsCubit` z pamięci i zastąpienie świeżymi, wylogowanie czyści, błąd bazy, baza, która nie odpowiada |
| `packages/rc_rest/test/live_test.dart` | +1 (live) | `licenses.info` dla alice (community, bez modułów), wersja wspierana, nazwa, logo pod pełnym adresem pobiera się (200) |
| `test/session/live_test.dart` | 1 (live) | prawdziwe konto zapamiętuje ustawienia i uprawnienia, ponowne otwarcie bez sieci ma je od pierwszej wartości |

Zmienione istniejące testy (bez osłabiania): `rest_api_test.dart` używa zegara atrapy (po 429 klient ponawia, asercje bez
zmian); `server_api_test.dart` oczekuje jednego zapytania o nazwę i logo; `account_test.dart` sprawdza wersję 2 i tabelę
`server_cache`, a test mechanizmu migracji wstrzykuje krok `bieżąca + 1` zamiast stałego `2`.

Wyniki: `tool/check.sh` **OK**; `tool/check.sh --live` (z `RC_URL=http://127.0.0.1:3000` i `RC_TEST_PASSWORD`) **OK**.

## Decyzje

1. **Ponawiam też zapisy**, bo 429 serwer zwraca przed wykonaniem akcji, a każda ponawiana operacja daje przy powtórce ten
   sam wynik. Wyjątki: logowanie i 2FA (zlecenie; użytkownik widzi czas oczekiwania), `logout` (wylogowanie lokalne nie może
   czekać do 90 s).
2. **Limity domyślne**: 3 ponowienia, 90 s łącznie (domyślne okno serwera to 60 s).
3. **Przerwanie czekania** zgłasza `RcRateLimitedException`, a nie `RcNetworkException`: wiadomo, że serwer nic nie wykonał,
   więc `sendMessage` nie musi sprawdzać `chat.getMessage`.
4. **Limit trasy w obrębie jednego klienta** (`DioRestApi` konta, `DioServerApi`), nie w całym procesie. Serwer liczy limit
   per IP, więc dwa konta na tym samym serwerze mogą osobno trafić w 429; każde i tak poczeka.
5. **Anulowanie** tylko na poziomie `RcHttp` (`CancelToken`) i przez `close()`; kontrakt `RcRestApi` nie ma tokenu anulowania
   w metodach, nie zmieniałem wszystkich sygnatur.
6. **Pamięć uprawnień jako osobny kontrakt `PermissionsCache`**, nie część `AccountRepository`: tę klasę implementuje też
   atrapa w `test/room/fakes.dart` (poza moim zakresem), więc nowy członek interfejsu zepsułby kompilację testów rozmowy.
7. **Czekanie na pamięć przy otwarciu konta** (zamiast pierwszej wartości pustej): bez tego ekrany i `PermissionsCubit`
   startowałyby bez danych. Lista pokoi i tak czeka na tę samą bazę. Limit 10 s chroni przed bazą, która nie odpowiada.
8. **Zapamiętuję wszystkie ustawienia publiczne** (~370, publiczne z definicji), a nie wybrane klucze: aplikacja nie musi
   znać listy z góry.
9. **Minimalna wersja serwera 9.0.** Logo domyślne (znak Rocket.Chat) jest oznaczone `isDefault`, żeby aplikacja mogła je
   pominąć zgodnie z zasadą „bez jego logo i nazwy”.

## Czego nie zrobiono

- **429 na żywym serwerze nie sprawdzone**: na serwerze testowym `API_Enable_Rate_Limiter=false` (wyłącza też limity
  `rooms.history` i OAuth), a zmiany ustawień globalnych są zabronione. Zachowanie sprawdzone na atrapie i w kodzie serwera.
- Ekranu ostrzeżenia o starej wersji i logo w UI nie ma (zakaz zmian w `lib/l10n`). Potrzebne napisy:
  - `serverVersionOutdated(version, minimum)`: pl „Serwer ma wersję {version}, starszą niż wspierana ({minimum}). Część funkcji
    może nie działać.”, en „This server runs version {version}, older than supported ({minimum}). Some features may not work.”
  - `serverVersionUnknown`: pl „Nie udało się rozpoznać wersji serwera.”, en „Couldn't recognise the server version.”
  - `serverLogoLabel(name)` (opis dla czytnika ekranu): pl „Logo serwera {name}”, en „{name} server logo”.
- Rysowanie SVG wymagałoby nowej zależności (np. `flutter_svg`), więc `ServerLogo.isSvg` tylko to sygnalizuje.
- Licencji aplikacja jeszcze nie pobiera (brak odbiorcy); `RcRestApi.license()` jest gotowe np. do ukrycia potwierdzeń odczytu.
- `PermissionsCubit` nadal nie jest tworzony w aplikacji (zadanie ekranu rozmowy); trzeba mu podać `account.permissionsCache`.
