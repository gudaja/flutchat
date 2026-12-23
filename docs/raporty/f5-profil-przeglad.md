# Raport f5-profil-przeglad

Gałąź `pc2/f5-profil-przeglad`. Niezależny przegląd zadania f5-profil (commit scalający
„Profil, 2FA, rejestracja, reset hasła, zaproszenia i katalog (logika)”): `lib/src/profile`,
`lib/src/account_access`, `lib/src/catalog`, bloki f5-profil w `rc_core` i `rc_rest` oraz ich
testy. Ekranów, `lib/src/session`, `lib/src/app`, `lib/src/room*`, `lib/l10n` i `rc_ui` nie
ruszałem.

Porównanie z Rocket.Chat 9.1.2 opiera się na źródłach z publicznego repo (tag `9.1.2`, rzadkie
wybranie poza repo; w tej wersji kod serwera leży w `apps/meteor/server/…`) i na zachowaniu
serwera testowego. Raportu f5-profil nie przyjmowałem na wiarę: każde twierdzenie, na którym
opiera się poprawka, sprawdziłem w źródłach albo na żywo.

## Wyniki

- `tool/check.sh --live`: **wszystkie kroki OK** (format, analyze z `--fatal-infos`, testy
  6 pakietów razem z `live`).
- Każda poprawka ma test, który bez niej nie przechodzi. Dla każdej sprawdziłem to, cofając
  zmianę w `lib/` i uruchamiając test. Częściowy zapis profilu sprawdziłem tak również na
  żywo.
- Nowy test live `test/profile/session_live_test.dart` (konto tymczasowe `f5pp-…` zakłada i
  usuwa administrator, także po błędzie). Przeszedł kilka razy z rzędu.
- Po przebiegach katalog nie ma użytkowników `f5-…` ani `f5pp-…`. Pokoi nie zakładałem.
  Ustawień serwera, haseł ani danych seed nie zmieniałem.

## Znalezione i poprawione (jeden commit na błąd)

### Bezpieczeństwo i 2FA

1. **690283d: linki zaproszeń przyjmowały hosty ze znakami sterującymi, Unicode i złym portem.**
   - Sonda około 60 podchwytliwymi linkami pokazała, że jako „obcy serwer do potwierdzenia”
     przechodziły hosty z:
     - `%00` i `%7F`;
     - odwróceniem kierunku tekstu U+202E (`evil.pl‮chat.firma.pl`);
     - homografami (cyrylickie „а”, kropka U+3002);
     - zakodowanym `@` (`%2540`), średnikiem albo samym `%`;
     - portem 0 albo 99999.
   - Ekran pokazałby taki adres w pytaniu o dodanie serwera.
   - Zdublowane `host=`/`path=`/`secure=` dawały ostatnią wartość, a inny czytnik linku (np.
     podgląd) mógłby wziąć pierwszą.
   - Poprawka:
     - host musi być nazwą ASCII (litery, cyfry, `-`, `_`; punycode `xn--` przechodzi i
       jest widoczny jako taki) albo adresem IP;
     - port musi mieć wartość 1–65535;
     - zdublowane parametry odrzucam.
   - Co już działało i zostało bez zmian: znany serwer wygrywa schematem (`secure=no` nie
     obniża https), a `user@host`, `..`, zapytanie i fragment są odrzucane.
2. **ab85f2b: `TwoFactorCubit`: przerwanie włączania TOTP w trakcie żądania nie działało.**
   - `cancelEnrollment()` w czasie `users.enableTotp` nic nie dawał: po odpowiedzi sekret i
     kod QR wracały na ekran, a hasło zostawało zapamiętane do potwierdzenia.
   - Odpowiedź po `close()` zapisywała hasło w zamkniętym cubicie.
   - Teraz przerwanie i zamknięcie zmieniają numer włączania. Spóźniona odpowiedź (także prośba
     o składnik albo błąd kodu) tylko kończy operację. Udane potwierdzenie po przerwaniu nadal
     pokazuje kody zapasowe, bo serwer już włączył TOTP.
3. **1b09b44: `TwoFactorCubit` powtarzał zużyty kod e-mail przy potwierdzaniu TOTP.**
   - Raport f5-profil zakładał, że składnik z `enableTotp` można wysłać ponownie do
     `validateTotp`. Dla hasła to prawda. Kod e-mail serwer usuwa jednak po pierwszym
     użyciu (`EmailCheck.verify` → `removeEmailCodeOfUserId`).
   - Z włączonymi kodami e-mail potwierdzenie zawsze kończyło się więc „nieprawidłowym
     kodem”, a powtórka liczyła się do `Max_Invalid_Email_Code_Attempts`.
   - Drugi przypadek: hasło odrzucone przy potwierdzeniu (zmienione w trakcie) wracało przy
     każdej próbie, nawet gdy użytkownik podał nowe.
   - Teraz cubit pamięta tylko hasło przyjęte przez serwer. O kolejny kod e-mail serwer prosi
     sam.
4. **6c1bc53: `TwoFactorCubit`: TOTP włączone na innym urządzeniu w trakcie włączania tutaj.**
   - Ekran dalej pokazywał stary sekret.
   - Potwierdzenie szło z hasłem, które serwer sprawdzał już jako kod TOTP (metoda `password`
     nie istnieje w `checkMethods`, więc wybiera pierwszą aktywną), a potem `invalid-totp`.
   - Teraz odczyt profilu z włączonym TOTP czyści sekret, hasło i oczekujące potwierdzenie.
     Wyjątek: własne potwierdzenie w toku.
5. **29c8ba6: `Invite.toString` pokazywał token zaproszenia.** `_id` zaproszenia to jego token
   (`findOrCreateInvite`: `Random.id(6)`, adres `invite/<_id>`). `InviteLink` go ukrywał,
   `Invite` nie.
6. **f853b78: zapis profilu z kodem e-mail nie działał na webie.**
   - Kod e-mail szedł nagłówkami `x-2fa-*`. CORS serwera ich nie przepuszcza
     (`api/v1/middlewares/cors.ts` zezwala tylko na `Origin, X-Requested-With, Content-Type,
     Accept, X-User-Id, X-Auth-Token, x-visitor-token, Authorization`).
   - Tymczasem `users.updateOwnBasicInfo` sprawdza `currentPassword` metodą
     `getMethodByNameOrFirstActiveForUser(user, 'password')`. To pierwsza włączona metoda
     (TOTP, potem e-mail), a bez nich hasło, czyli ta sama, o którą serwer prosi.
   - Teraz każdy kod idzie w ciele. Ścieżkę e-mail sprawdziłem tylko w źródłach, bo na
     serwerze testowym kody e-mail są wyłączone. Hasło i TOTP w ciele działają na żywo.

### Profil

7. **6635bf7: częściowy zapis.**
   - `saveUserProfile` zapisuje po kolei: nazwę, status, opis, pseudonim, e-mail, hasło.
     Błąd dalszego pola (np. zajęty adres) zostawia wcześniejsze zapisane.
   - Zdarzenia `userData` wtedy nie ma, bo `notifyOnUserChange` jest dopiero na końcu.
     Potwierdziłem to na żywo: opis zapisany, cubit go nie widział.
   - Cubit pokazywał stary profil, a zapisane pola dalej jako niezapisane. Teraz po błędzie
     wczytuje profil od nowa; formularz i błąd zostają.
8. **6105309: zapis czekający na drugi składnik zostawał po błędzie.**
   - Po błędzie innym niż prośba o składnik (np. `error-password-same-as-current`) okno
     potwierdzenia zostawało w stanie, a `_pending` trzymał zmianę z jawnym nowym hasłem.
   - Kolejne potwierdzenie wysyłało tę starą zmianę zamiast poprawionego formularza.
   - Teraz błąd kończy zapis (czyści `_pending` i okno), a następny zaczyna się od `save()`.

### Nieobecność i katalog

9. **8d9f8e2: `AutoAwayController`: cofnięcie zegara opóźniało nieobecność o całe cofnięcie.**
   - Bezczynność liczona była zegarem ściennym, a liczniki Darta biegną czasem monotonicznym.
     Po cofnięciu czasu o godzinę licznik przestawiał się na godzinę z hakiem.
   - Teraz zegar cofnięty przed ostatni sygnał przesuwa ten sygnał na „teraz”, więc
     nieobecność przychodzi najpóźniej po upływie limitu.
   - Poprawka uwzględnia też kolejność wartościowania w `_arm`: `_last.add(...)` liczył się
     przed `_now()`.
10. **47bd8c0: `CatalogCubit`: `loadMore` w czasie opóźnienia wyszukiwania** pobierał stronę
    nowego zapytania (z przesunięciem starej listy) i doklejał ją do starych wyników. Teraz
    czeka, aż zapytanie pójdzie.
11. **e0c574a: `CatalogCubit`: stronicowanie przy zmianach na serwerze.**
    - Pokój dodany lub usunięty między stronami przesuwa wyniki, więc ten sam wiersz
      przychodził drugi raz (podwójny klucz na liście).
    - Gdy przybyło tyle wierszy, ile ma strona, następna strona była samymi powtórkami.
      Przesunięcie liczone z długości listy stało wtedy w miejscu i `loadMore` pytał w kółko.
    - Dodałem pole stanu `fetched` (liczba pobranych wierszy serwera, przesunięcie następnej
      strony). `hasMore` to teraz `fetched < total`. Powtórki są pomijane, a pusta strona
      kończy listę nawet przy nieaktualnym `total`.
    - Pominięcia przy usuwaniu zostają (bez kursora po stronie serwera nie da się ich
      uniknąć).

## Sprawdzone bez błędu

- **Własny SHA-256** (ab41e7e):
  - poza repo porównany z `package:crypto` na 35 tys. wejść: losowe bajty każdej długości
    0–300 (po 50), 20 tys. losowych tekstów Unicode (1–4 bajty UTF-8) i duże wejścia do
    1 MiB;
  - wynik zgodny na VM i w Chrome (dart2js), co sprawdza też obejście przesunięć 32-bitowych
    na webie;
  - w repo został test z wektorami policzonymi przez Pythonowy `hashlib`: łańcuch skrótów
    wszystkich długości ASCII 0–300, granice bloku 55/56/63/64/119/120 oraz Unicode z
    U+0000, U+07FF, U+FFFF i U+10FFFF.
- **Zmiana hasła a bieżąca sesja** (na żywo, `session_live_test.dart`):
  - serwer usuwa inne tokeny (`removeNonLoginTokensExcept` ze skrótem bieżącego tokenu
    REST), własny REST działa;
  - DDP z tym samym tokenem się nie rozłącza (żadnego `connecting`) i dalej dostaje
    `userData`;
  - klient sam się nie wylogowuje.
- **Włączenie TOTP** (na żywo): inna sesja wylogowana, własna REST i DDP działają, 12 kodów
  zapasowych.
- **Status ręczny**: na żywo `UserPresence:away` z `setActive(false)` nie zmienia statusu
  „zajęty”, a „dostępny” zmienia na „nieobecny” i z powrotem. Serwer zmienia tylko
  `statusConnection`, a `AutoAwayController` nie woła `setUserStatus`.
- **`AutoAwayController`, pozostałe przypadki**:
  - uśpienie komputera: licznik odpala po wybudzeniu, zegar ścienny pokazuje upływ czasu,
    więc nieobecność przychodzi;
  - DDP po ponownym połączeniu sam wysyła `away`, gdy aplikacja jest nieaktywna
    (`ddp_realtime.dart`);
  - wyłączenie w trakcie wraca do „aktywny” i kasuje licznik.
- **Reset hasła**: serwer zawsze odpowiada sukcesem (`sendForgotPasswordEmail` zwraca `true`
  dla nieznanego adresu). Cubit pokazuje jeden tekst, a `toString` stanu nie zawiera adresu.
- **Rejestracja**:
  - podwójne wysłanie zablokowane przez `canSubmit`;
  - kody i teksty odmów (`Username is already in use`, `Email already exists` itd.) zgodne
    z `users.register` i `registerUser` 9.1.2;
  - walidacja pól własnych zgodna z `validateCustomFields`;
  - hasła czyszczone po wyniku.
- **`toString`** stanów i modeli nie pokazuje haseł, kodów, sekretu ani kodów zapasowych.
  Komunikaty wyjątków `rc_rest` nie zawierają nagłówków ani ciała. Wyjątek naprawiony
  w pkt 5.
- **Sprawdzanie nazwy użytkownika**: spóźnione odpowiedzi odrzucane przez numer sprawdzenia,
  a zapis jest niemożliwy w czasie `checking`.
- **Zapis profilu w trakcie zmiany z innego urządzenia**: numer odczytu i `sent` w
  `_applyProfile` dają poprawny wynik w obu kolejnościach.
- **`InviteAcceptCubit`**: do obcego serwera nic nie idzie przed `validate()`. Token idzie do
  `link.target`, czyli do znanego serwera z jego schematem.

## Odrzucone albo niepoprawione (z powodem)

- **`verifyTotp` kończy się, zanim przyjdzie najnowszy odczyt profilu.** Wyścig znalazłem
  na żywo:
  - zdarzenie `userData` z `validateTotp` (`services.totp.enabled`) uruchamia odczyt,
    który zastępuje odczyt po potwierdzeniu;
  - przez chwilę po `await verifyTotp` stan ma kody zapasowe, ale `totpEnabled == false`;
  - chwilę później przychodzi poprawny stan.

  To krótkie mignięcie, a ekran i tak słucha strumienia stanu. Test live czeka na stan.
- **Dwa urządzenia włączają TOTP jednocześnie.** Drugie `users.enableTotp` nadpisuje
  `tempSecret`, więc potwierdzenie na pierwszym kończy się `invalid-totp`. Klient nie ma jak
  tego odróżnić od złego kodu. To zachowanie serwera.
- **`RegistrationCubit`: wyjątek inny niż `RcException` z `onSession`** zostawiłby stan
  `submitting`. `onSession` to kod warstwy sesji (poza zakresem). Uwaga dla tego, kto go
  podepnie.
- **Zdarzenia statusu odświeżają profil.** `statusText` jest w kluczach profilu, więc każda
  zmiana statusu (także z `users.setStatus`) to `GET me` w `ProfileCubit` i `TwoFactorCubit`.
  To koszt, nie błąd. Status w profilu jest potrzebny.
- **Host z kropką na końcu** (`chat.firma.pl.`) jest teraz odrzucany. Wcześniej przechodził
  jako obcy serwer. Takich linków serwer nie generuje.
- **Hasło (skrót) w pamięci między `enableTotp` a `validateTotp`** zostaje celowo, bo serwer
  żąda składnika przy obu wywołaniach (`disableRememberMe`). Jest czyszczone po potwierdzeniu,
  przerwaniu, zamknięciu i włączeniu TOTP gdzie indziej.

## Uwagi dla innych zadań

- `rc_rest` (cudzy kod `http.dart`): nie sprawdzałem, czy dio na natywnych platformach przy
  przekierowaniu GET przekazuje nagłówki, w tym `X-Auth-Token`, na inny host. Dotyczy całego
  klienta, nie f5-profil, i warto to sprawdzić osobno.
- Warstwa sesji powinna po zmianie nazwy użytkownika odświeżyć `session.me` (tak jak pisał
  raport f5-profil). Do tego czasu `AvatarChanged` z nową nazwą trafia do `ProfileCubit`
  dopiero po jego odczycie profilu.
- `CatalogState` ma nowe pole `fetched`. Ekran nadal używa tylko `hasMore`.
- Moje dwa skrypty pomocnicze po błędzie w zapytaniu nie wylogowały administratora. Zostały
  dwa tokeny logowania administratora, które wygasną same (`Accounts_LoginExpiration`).
  Nie usuwałem ich `users.removeOtherTokens`, bo wylogowałoby to też innych agentów.
