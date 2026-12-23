# Raport f5-profil

Zakres: PRF-02 (automatyczny status „nieobecny”), PRF-03/05 (profil), PRF-07 (2FA),
KS-07 (rejestracja), KS-08 (reset hasła), KS-09 (zaproszenia) i SRCH-03 (katalog).
Zadanie obejmuje warstwy pod ekranami. Samych ekranów, l10n ani podpięcia w `lib/src/app`
nie ruszałem, bo leżą poza zakresem. Opis podpięcia jest niżej.

## Co zrobione

### Kontrakt i modele (`rc_core`)

- `two_factor.dart`: `TwoFactorCode(code, method)` z konstruktorami `.totp`, `.email` i
  `.password` (to ostatnie liczy SHA-256 hasła, tak jak oczekuje serwer), `.forMethod(method, input)`
  i `headers` (`x-2fa-code`/`x-2fa-method`); `toString` ukrywa kod. `sha256Hex` to czysty Dart,
  działa też na webie.
- `models/profile.dart`:
  - `UserProfile.fromJson` z `/me` (e-maile, bio, pseudonim, `hasPassword`, `totpEnabled`,
    `emailTwoFactorEnabled`, `requirePasswordChange`, role);
  - `ProfileChange` (różnica do wysłania, `needsSecondFactor`) i `ProfileErrorCodes`;
  - `ProfileRules.of(settings)`: które pola wolno zmieniać według `Accounts_Allow*Change`,
    wzorzec nazwy użytkownika;
  - `PasswordPolicy`: zasady z `Accounts_Password_Policy_*` / `pw.getPolicy` i `unmet(password)`,
    czyli lista niespełnionych zasad;
  - `TwoFactorSettings` i `TotpSetup` (`toString` ukrywa sekret).
- `models/account_access.dart`:
  - `RegistrationMode` i `RegistrationSettings.of(settings)`;
  - `CustomFieldDefinition`, czyli pola z `Accounts_CustomFields` wraz z walidacją;
  - `RegistrationRequest`, `RegisteredUser`;
  - `AccountAccessErrorCodes`, `RegistrationMessages` (odmowy, które serwer wysyła bez kodu);
  - `Invite`, `InviteRoom`, dozwolone wartości `inviteDays` i `inviteMaxUses`;
  - `isValidEmail`.
- `models/directory.dart`: `DirectoryType` (z polami sortowania dla każdego rodzaju),
  `DirectorySort`, `DirectoryEntry` (`DirectoryUser`, `DirectoryRoom`), `DirectoryPage`.
- `RcServerApi`, blok „Dostęp do konta (zadanie f5-profil)”: `passwordPolicy`, `register`,
  `forgotPassword`, `validateInviteToken`.
- `RcRestApi`, osobny blok na końcu „Profil, 2FA, katalog i zaproszenia (zadanie f5-profil)”:
  - profil: `profile`, `updateProfile(change, {twoFactor})`, `usernameAvailable`;
  - awatar: `setAvatarFromFile`, `setAvatarFromUrl`, `resetAvatar`;
  - 2FA: `enableTotp`, `verifyTotp`, `disableTotp`, `regenerateBackupCodes`,
    `backupCodesRemaining`, `enableEmailTwoFactor`, `disableEmailTwoFactor`;
  - katalog i zaproszenia: `directory`, `createInvite`, `useInvite`.

### REST (`rc_rest`)

- Implementacje w `DioRestApi` (sekcja na końcu klasy) i `DioServerApi`.
- `_call` przyjmuje opcjonalny `TwoFactorCode`, który trafia do nagłówków.
- `http.dart` uznaje gołe `invalid-totp` za kod błędu.
- Do testów doszła kopia `test/support/totp.dart`.
- W `rc_data` uzupełniłem tylko atrapy testowe (`CountingRest`, `FakeServer`) o nowe metody
  interfejsu. `sync_engine.dart` jest nietknięty.

### Aplikacja

- `lib/src/profile/profile_cubit.dart`: `ProfileCubit`, `ProfileState`, `UsernameCheck`, `ProfileSaveResult`.
- `lib/src/profile/two_factor_cubit.dart`: `TwoFactorCubit`, `TwoFactorState`, `TwoFactorAction`.
- `lib/src/profile/second_factor.dart`: `SecondFactorPrompt`, wspólny dla obu cubitów.
- `lib/src/profile/auto_away.dart`: `ActivitySource`, `ActivitySignal`, `AutoAwayController`.
- `lib/src/profile/flutter_activity_source.dart`: `FlutterActivitySource` (klawiatura, wskaźnik, cykl życia).
- `lib/src/account_access/invite_link.dart`: `parseInviteLink` i `InviteLink`.
- `lib/src/account_access/registration_cubit.dart`, `password_reset_cubit.dart`, `invite_cubits.dart`
  (`InviteCreateCubit`, `InviteAcceptCubit`).
- `lib/src/catalog/catalog_cubit.dart`: `CatalogCubit`.
- `test/helpers/profile_fakes.dart`: `FakeProfileRest` oraz dane `testProfile` i `testProfileSettings`.

## Przewodnik dla autora ekranów

### Profil: `ProfileCubit`

```dart
ProfileCubit(rest: rest, events: realtime.events, settings: data.watchSettings())
```

- Wczytuje `/me` w konstruktorze; przy błędzie `status == failed`, a `retry()` ponawia.
- Pola formularza: `setName`, `setUsername`, `setEmail`, `setBio`, `setNickname`, `setNewPassword`
  i `setConfirmPassword`. Pole wyłączone przez serwer ma `state.rules.<pole> == false`
  i trzeba je pokazać jako tylko do odczytu.
- Nazwa użytkownika: `state.usernameCheck` przyjmuje wartość `checking`, `available`, `taken`,
  `invalid`, `blocked`, `empty`, `failed` albo `unchanged`. Sprawdzenie na serwerze idzie z opóźnieniem 500 ms.
- Hasło: `state.unmetPasswordRules` to lista `PasswordRule(kind, limit)` do wyświetlenia
  zasad, które nie są jeszcze spełnione; dochodzi do tego `passwordsMatch`.
- Walidacja pozostałych pól: `emailValid`, `bioTooLong` (limit 260) i `nicknameTooLong` (limit 120).
- `canSave`, `isDirty` i `discard()` sterują przyciskami.
- `save()` zwraca `saved`, `secondFactorRequired`, `invalid`, `failed` albo `ignored`.
  - Przy `secondFactorRequired` ekran pokazuje okno na podstawie `state.secondFactor`
    (`method`: `password`, `totp` albo `email`; `invalidCode`; `codeSent`).
  - Okno wywołuje `confirmSecondFactor(input)`, `resendEmailCode()` albo `cancelSecondFactor()`.
  - Zmiana e-maila lub hasła zawsze wymaga drugiego składnika.
- Błędy serwera: `state.failure.code` porównuje się z `ProfileErrorCodes`, np. `identity`
  (zajęta albo zła nazwa), `passwordPolicy`, `samePassword` czy `emailUnavailable`.
- Awatar: `setAvatarFromFile(fileName:, length:, read:, mimeType:)`, `setAvatarFromUrl(text)`
  i `resetAvatar()`. Stan pokazują `avatarBusy` i `avatarFailure`. `avatarRevision` rośnie
  po każdej zmianie (też z innego urządzenia przez `AvatarChanged`) i służy jako klucz pamięci
  podręcznej obrazka.

### 2FA: `TwoFactorCubit`

```dart
TwoFactorCubit(rest: rest, events: realtime.events, settings: data.watchSettings())
```

- Odczyt stanu: `totpEnabled`, `emailEnabled`, `remainingCodes`, `canEnableTotp`,
  `canEnableEmail` (ta ostatnia wymaga potwierdzonego e-maila) oraz `settings`
  (co serwer w ogóle pozwala).
- Włączanie TOTP:
  1. `startTotp()` może najpierw zażądać drugiego składnika (`secondFactor`).
  2. Gdy pojawi się `state.setup`, ekran pokazuje kod QR z `setup.url` (`otpauth://`)
     i sekret do przepisania.
  3. `verifyTotp(code)` kończy włączanie; `invalidCode` oznacza zły kod. Po sukcesie
     `backupCodes` zawiera 12 kodów, które trzeba pokazać raz, z możliwością skopiowania.
  4. Po zapisaniu kodów przez użytkownika wołamy `acknowledgeCodes()`.
- `cancelEnrollment()` przerywa włączanie.
- `disableTotp(code)` przyjmuje kod z aplikacji albo kod zapasowy; `regenerateCodes(code)`
  generuje nowe kody zapasowe.
- `enableEmail()` i `disableEmail()`; to drugie zwykle żąda drugiego składnika.
- Okno drugiego składnika działa jak w profilu: `confirmSecondFactor(input)` albo `cancelSecondFactor()`.
- Ostrzeżenie do pokazania na ekranie: potwierdzenie TOTP i włączenie kodów e-mail wylogowują
  na serwerze wszystkie **inne** sesje użytkownika.

### Nieobecność: `AutoAwayController` (PRF-02)

Tworzy się go raz na sesję w warstwie sesji (`lib/src/session`, poza moim zakresem):

```dart
final activity = FlutterActivitySource();
final autoAway = AutoAwayController(
  realtime: realtime,
  source: activity,
  preferences: operations.preferences,
  preferenceChanges: operations.watchPreferences(),
  awayInBackground: Platform.isAndroid || Platform.isIOS, // na webie false
);
// przy wylogowaniu: await autoAway.dispose(); activity.dispose();
```

- Używa jednego, jednorazowego licznika. Sygnał tylko zapisuje godzinę, a licznik po odpaleniu
  sprawdza, ile minęło, i w razie potrzeby nastawia się na resztę czasu.
- Licznik nie działa, gdy użytkownik jest nieobecny, gdy funkcja jest wyłączona albo gdy
  aplikacja w trybie telefonu jest w tle.
- Limit krótszy niż 10 s jest podnoszony do 10 s.

### Rejestracja: `RegistrationCubit` (KS-07)

```dart
RegistrationCubit(api: serverApi, baseUrl: base, settings: cachedSettings /* lub null */,
  secret: secretFromLinkOrInviteToken, onSession: sessions.adopt)
```

- `available == false`: zamiast formularza ekran pokazuje `settings.disabledText` (albo
  domyślny tekst).
- Pola: `setName` (gdy `settings.requireName`), `setUsername`, `setEmail`, `setPassword`,
  `setConfirmPassword` (gdy `settings.requirePasswordConfirmation`), `setReason` (gdy
  `settings.manualApproval`) i `setCustomField(name, value)` dla każdego pola z
  `settings.customFields`. Pole typu `select` ma swoje `options`.
- Błędy pól: `invalidFields`, `unmetPasswordRules`, `customFieldErrors`.
- Odmowy serwera trafiają do `error` (`RegistrationError`) i gasną, gdy użytkownik edytuje
  pole, którego dotyczą. Pozostałe błędy trafiają do `failure`.
- Wynik `outcome`:
  - `signedIn`: sesja poszła do `onSession`;
  - `awaitingApproval`: konto czeka na administratora;
  - `verifyEmail`: trzeba kliknąć link w wiadomości e-mail;
  - `signInManually`: przejście do logowania z wpisaną nazwą użytkownika.
- W trybie „Secret URL” jako `secret` można podać token zaproszenia (serwer go przyjmuje).

### Reset hasła: `PasswordResetCubit` (KS-08)

- `setEmail` i `send()`. Potem `status == sent` zawsze z tym samym tekstem, bo serwer nie
  zdradza, czy konto istnieje.
- `unavailable` oznacza, że reset jest wyłączony. `again()` wraca do formularza.

### Zaproszenia (KS-09)

- `parseInviteLink(text, knownServers: [...])`: wynik `null` oznacza, że to nie jest link
  zaproszenia.
- Gdy `link.isKnownServer` jest fałszywe, serwer jest obcy: ekran musi pokazać jego adres
  (`link.server`) i zapytać, czy go dodać.
- Linki należy otwierać przez `link.target`: znany serwer zachowuje swój schemat, więc
  `secure=no` nie obniża https do http.
- `InviteAcceptCubit(api:, link:)`:
  - przy obcym serwerze zaczyna od `confirmServer`; po potwierdzeniu wołamy `validate()`;
  - potem stan `valid` albo `invalid`;
  - po zalogowaniu na `link.target` wywołanie `join(rest)` daje stan `joined` i `room`
    (`rid`, typ, nazwa) do otwarcia;
  - pozostałe stany to `banned` i `failed`.
- `InviteCreateCubit(rest:, rid:)` (tworzenie zaproszeń): `setDays` (1, 7, 15, 30, 0),
  `setMaxUses` (1, 5, 10, 25, 50, 100, 0) i `create()`. Wynik to `invite.url` do skopiowania.
  Wartość 0 oznacza „bez limitu”. Dostęp wymaga uprawnienia `create-invite-links`.

### Katalog: `CatalogCubit` (SRCH-03)

```dart
CatalogCubit(rest: rest, permissions: permissionsCubit, userRoles: session.me.roles,
  settings: settings)
```

- `setType` (kanały, użytkownicy, zespoły; domyślny rodzaj bierze z `Accounts_Directory_DefaultView`).
- `setText`: zapytanie idzie po 300 ms.
- Sortowanie: `toggleSort(field)` dla nagłówka kolumny, a `state.sortFields` podaje kolumny,
  po których da się sortować.
- Listę obsługują `loadMore()` przy końcu listy (sterowane przez `hasMore`) i `retry()`.
- `canSeeEmails` mówi, czy pokazywać kolumnę e-mail.

### Teksty potrzebne w l10n (pl / en)

| klucz (propozycja) | pl | en |
|---|---|---|
| profileTitle | Profil | Profile |
| profileName / Username / Email / Bio / Nickname | Imię i nazwisko / Nazwa użytkownika / E-mail / O mnie / Pseudonim | Name / Username / Email / Bio / Nickname |
| profileNewPassword / ConfirmPassword | Nowe hasło / Powtórz hasło | New password / Confirm password |
| usernameChecking / Available / Taken / Invalid / Blocked | Sprawdzanie… / Nazwa dostępna / Nazwa zajęta / Niedozwolone znaki / Ta nazwa jest zablokowana | Checking… / Username available / Username taken / Invalid characters / This username is blocked |
| passwordRuleMinLength(n) / MaxLength(n) / Repeating(n) / Lowercase / Uppercase / Number / Special | Co najmniej {n} znaków / Najwyżej {n} znaków / Najwyżej {n} takie same znaki z rzędu / Mała litera / Wielka litera / Cyfra / Znak specjalny | At least {n} characters / At most {n} characters / At most {n} repeated characters / A lowercase letter / An uppercase letter / A number / A special character |
| passwordsDontMatch | Hasła się różnią | Passwords don't match |
| bioTooLong(n) / nicknameTooLong(n) | Najwyżej {n} znaków | At most {n} characters |
| secondFactorPassword / Totp / Email | Podaj hasło, aby potwierdzić / Podaj kod z aplikacji / Podaj kod z wiadomości e-mail | Enter your password to confirm / Enter the code from your app / Enter the code from the email |
| secondFactorInvalid / Resend | Nieprawidłowy kod lub hasło / Wyślij kod ponownie | Invalid code or password / Resend code |
| profileSaved / profileIdentityError / emailUnavailable / samePassword | Zapisano / Nie można użyć tej nazwy / Ten adres jest już używany / Nowe hasło musi być inne niż obecne | Saved / This username can't be used / This email is already in use / The new password must differ from the current one |
| avatarUpload / avatarFromUrl / avatarReset / avatarInvalidUrl | Wgraj zdjęcie / Z adresu URL / Przywróć domyślny / Nieprawidłowy adres obrazu | Upload picture / From URL / Reset to default / Invalid image URL |
| twoFactorTitle / totp / email2fa | Weryfikacja dwuetapowa / Aplikacja uwierzytelniająca / Kody e-mailem | Two-factor authentication / Authenticator app / Email codes |
| totpScan / totpManual / totpEnterCode | Zeskanuj kod QR w aplikacji / Lub wpisz klucz ręcznie / Wpisz kod z aplikacji | Scan the QR code in your app / Or enter the key manually / Enter the code from the app |
| backupCodesTitle / backupCodesHint / backupCodesRemaining(n) / regenerate | Kody zapasowe / Zapisz je w bezpiecznym miejscu; każdy działa raz / Zostało {n} kodów / Wygeneruj nowe | Backup codes / Save them somewhere safe; each works once / {n} codes left / Generate new codes |
| twoFactorOtherSessions | Pozostałe urządzenia zostaną wylogowane | Your other devices will be signed out |
| disableTotp / enableEmail2fa / disableEmail2fa / emailNotVerified | Wyłącz / Włącz kody e-mailem / Wyłącz kody e-mailem / Najpierw potwierdź adres e-mail | Disable / Enable email codes / Disable email codes / Verify your email first |
| registerTitle / registerReason / registerDisabled | Załóż konto / Dlaczego chcesz dołączyć? / Rejestracja jest wyłączona | Create account / Why do you want to join? / Registration is disabled |
| registerUsernameTaken / EmailTaken / EmailDomain / NameInvalid / SecretInvalid / CustomFieldRequired | Nazwa zajęta / Adres już używany / Ta domena nie jest dozwolona / Imię zawiera niedozwolone znaki / Link rejestracyjny jest nieważny / Pole wymagane | Username taken / Email already in use / This domain is not allowed / Name contains invalid characters / The registration link is invalid / Required field |
| registerAwaitingApproval / registerVerifyEmail / registerSignIn | Konto czeka na zatwierdzenie przez administratora / Sprawdź skrzynkę i potwierdź adres e-mail / Konto założone — zaloguj się | Your account is waiting for administrator approval / Check your inbox to verify your email / Account created — please sign in |
| resetTitle / resetSend / resetSent / resetUnavailable | Nie pamiętasz hasła? / Wyślij link / Jeśli konto z tym adresem istnieje, wysłaliśmy link do zmiany hasła / Reset hasła jest wyłączony | Forgot password? / Send link / If an account with this email exists, we've sent a reset link / Password reset is disabled |
| inviteForeignServer(host) / inviteInvalid / inviteBanned / inviteJoin | Zaproszenie prowadzi do serwera {host}. Dodać go? / Zaproszenie jest nieważne lub wygasło / Masz blokadę w tym pokoju / Dołącz | This invite leads to {host}. Add this server? / This invite is invalid or expired / You are banned from this room / Join |
| inviteCreate / inviteDays(n) / inviteUses(n) / inviteNoLimit / inviteCopy | Utwórz link zaproszenia / {n} dni / {n} użyć / Bez limitu / Kopiuj link | Create invite link / {n} days / {n} uses / No limit / Copy link |
| catalogTitle / Channels / Users / Teams / SearchHint / Empty | Katalog / Kanały / Użytkownicy / Zespoły / Szukaj / Brak wyników | Directory / Channels / Users / Teams / Search / No results |
| catalogColName / Members / Created / LastMessage / Username / Email | Nazwa / Członkowie / Utworzono / Ostatnia wiadomość / Nazwa użytkownika / E-mail | Name / Members / Created / Last message / Username / Email |

## Testy

| plik | testów | wynik |
|---|---|---|
| `packages/rc_core/test/profile_test.dart` | 18 | OK |
| `packages/rc_core/test/account_access_test.dart` | 8 | OK |
| `packages/rc_core/test/directory_test.dart` | 4 | OK |
| `packages/rc_rest/test/profile_api_test.dart` | 21 | OK |
| `packages/rc_rest/test/profile_live_test.dart` (live) | 7 | OK |
| `test/profile/profile_cubit_test.dart` | 23 | OK |
| `test/profile/two_factor_cubit_test.dart` | 9 | OK |
| `test/profile/auto_away_test.dart` | 8 | OK |
| `test/profile/profile_live_test.dart` (live) | 1 | OK |
| `test/account_access/invite_link_test.dart` | 8 | OK |
| `test/account_access/account_access_cubits_test.dart` | 12 | OK |
| `test/catalog/catalog_cubit_test.dart` | 6 | OK |

`tool/check.sh --live` (ze zmiennymi z `~/flutchat-server/.env` i
`RC_URL=http://127.0.0.1:3000`) przechodzi w całości: format, analyze oraz testy wszystkich
6 pakietów.

### Co testy live sprawdzają na prawdziwym serwerze

Testy live w `rc_rest` sprawdzają:

- pola profilu, sprawdzanie nazwy użytkownika, zmianę e-maila i hasła z drugim składnikiem
  (hasłem);
- awatar z pliku, odrzucenie złego adresu URL i przywrócenie domyślnego;
- pełny przebieg TOTP (włączenie, kody zapasowe, zły kod, wyłączenie kodem zapasowym);
- katalog (stronicowanie, sortowanie, e-maile widoczne dla administratora) i zaproszenia;
- zasady haseł, reset hasła i rejestrację bez logowania.

Test live aplikacji przechodzi rejestrację publiczną z logowaniem, a potem:

- powtórną rejestrację z rozpoznaniem zajętej nazwy;
- zapis bio i pseudonimu w `ProfileCubit`;
- TOTP od początku do końca w `TwoFactorCubit`;
- wyszukiwanie w katalogu, reset hasła dla nieznanego adresu i nieważny token zaproszenia.

Każdy test zakłada własne konto `f5-…`. Administrator usuwa je w `addTearDown`, więc
sprzątanie działa także po błędzie. Po przebiegach sprawdziłem w katalogu, że nie zostało
żadne konto ani pokój `f5`. Ustawień serwera i danych seed nie zmieniałem.

## Decyzje

- **2FA a CORS (web)**:
  - Przy zapisie profilu kod TOTP lub hasło (jako SHA-256) idzie w ciele żądania
    (`data.currentPassword`). Serwer sprawdza to pole pierwszą włączoną metodą, co potwierdziłem
    na żywo, więc zapis działa także z przeglądarki.
  - Kod e-mail idzie w nagłówkach `x-2fa-*`.
  - Pozostałe operacje 2FA (`enableTotp` z wyzwaniem, `2fa.disableEmail`) przyjmują drugi
    składnik tylko w nagłówkach, więc z innej domeny na webie nie zadziałają, dopóki serwer
    nie przepuści tych nagłówków w CORS.
- **Ten sam drugi składnik do `verifyTotp`**: serwer żąda go także przy potwierdzaniu TOTP
  (bez „zapamiętania”). Cubit trzyma go w pamięci tylko między `enableTotp` a `verifyTotp`
  i czyści po zakończeniu lub przerwaniu. Sekretów i kodów nie loguje, a ich `toString` je ukrywa.
- **Awatar**: `/me` nie zwraca etagu awatara, więc ekran dostaje `avatarRevision` jako klucz
  pamięci podręcznej. Etag z `AvatarChanged` cubit też zapisuje.
- **E-mail**: walidacja lokalna `^[^@\s]+@[^@\s]+$` jest trochę ostrzejsza niż serwerowa, bo
  serwer dopuszcza spacje w środku adresu.
- **Rejestracja**: `register` nie ponawia żądania (nie jest idempotentne). Odmowy bez kodu
  rozpoznaję po tekście serwera (`RegistrationMessages`). Po założeniu konta cubit sam się
  loguje, bo serwer nie zwraca tokenu.
- **Nieobecność**: na komputerze zejście w tło nie zmienia statusu, a nieobecność wynika z
  braku sygnałów, tak jak w kliencie web. Na telefonie tło od razu oznacza nieobecność, tak
  jak w kliencie mobilnym.
- **Linki zaproszeń**:
  - Rozpoznaję także inne `DeepLink_Url` niż `go.rocket.chat`: dowolną ścieżkę kończącą się
    na `/invite` z parametrami `host` i `path`.
  - Odrzucam host z `@`, `://`, `..`, zapytaniem lub fragmentem oraz token spoza `[A-Za-z0-9_-]`.
  - Do obcego serwera nic nie jest wysyłane, dopóki użytkownik nie potwierdzi.
- **Katalog**: zawsze wysyłam `sort`, bo bez niego serwer sortuje po nazwie malejąco. Pola
  sortowania są ograniczone do tych, które serwer przyjmuje dla danego rodzaju. Sortowanie po
  e-mailu jest możliwe tylko z uprawnieniem `view-full-other-user-info`.

## Czego nie zrobiono i uwagi dla innych zadań

- Ekranów, tekstów l10n ani podpięcia w `lib/src/app` i `lib/src/session` nie robiłem (poza
  zakresem). Gotowe teksty i sposób podpięcia są opisane wyżej.
- Warstwa sesji powinna:
  - tworzyć `AutoAwayController` i obsługiwać linki zaproszeń (głębokie linki, schemat
    `rocketchat://` w manifestach);
  - po zmianie nazwy użytkownika odświeżyć `session.me`, które w przeciwnym razie zostaje
    nieaktualne.
- `room_list_peers` (cudzy kod) pomija `AvatarChanged` z pustym etagiem, czyli przywrócenie
  domyślnego awatara. Lista pokoi nie odświeży wtedy obrazka.
- Nie ma testu live, w którym drugi użytkownik odbiera `AvatarChanged` przez DDP. Parsowanie
  tego zdarzenia było już w `rc_realtime`, a cubit testuję na atrapie zdarzeń.
- Kody 2FA e-mailem nie były sprawdzone na żywo, bo na serwerze testowym są wyłączone, a
  ustawień nie wolno zmieniać. Pokrywają je testy jednostkowe.
- Pola dodatkowe rejestracji też nie były sprawdzone na żywo, bo `Accounts_CustomFields` na
  serwerze jest puste. Pokrywają je testy jednostkowe.
