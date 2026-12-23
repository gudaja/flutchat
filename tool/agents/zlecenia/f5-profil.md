# f5-profil: profil, bezczynność, odzyskiwanie hasła, 2FA, katalog i zaproszenia (bez wyglądu)

Funkcje: PRF-02, PRF-03, PRF-05, PRF-07, KS-07, KS-08, KS-09, SRCH-03. Zakres plików: `packages/rc_core/**`, `packages/rc_rest/**`,
`packages/rc_realtime/**` i `packages/rc_data/**` tylko w części potrzebnej do tych funkcji (nie ruszaj `sync_engine.dart`), nowe `lib/src/profile/**`,
`lib/src/account_access/**` (rejestracja, reset hasła, zaproszenia), `lib/src/catalog/**`, ich testy, nowe pliki w `test/helpers/`. Nie ruszaj ekranów,
`lib/src/rooms`, `lib/src/room`, `lib/src/session`, `lib/src/login`, `lib/src/server`, `lib/src/app`, `lib/l10n`, `packages/rc_ui`, `lib/src/notifications`,
`lib/src/desktop` (robią je inni; potrzebne napisy pl/en i sposób podłączenia opisz w raporcie). Metody `RcRestApi` dopisz w osobnym, opisanym bloku
na końcu. Bez nowych zależności. Źródła: `docs/research/01-rest-i-logowanie.md`, `02-realtime-ddp.md`, `03-funkcje-i-parytet.md`, publiczne repo
Rocket.Chat (tag 9.1.2); zachowanie potwierdzaj na serwerze testowym na WŁASNYCH kontach tymczasowych, usuwanych także po błędzie.

1. **Profil (PRF-03, PRF-05):** imię, nazwa użytkownika, e-mail, opis (bio), pseudonim, hasło; ustawienia serwera, które pozwalają na zmianę albo jej
   zabraniają; sprawdzenie nazwy (zajęta, niedozwolona); zasady hasła serwera (`pw.getPolicy` albo ustawienia) z listą niespełnionych; potwierdzenie
   hasłem albo kodem 2FA, gdy serwer go żąda (istniejąca droga wyzwania 2FA); awatar z pliku, z adresu i przywrócenie domyślnego, zmiana na
   żywo u wszystkich (`updateAvatar`). `ProfileCubit`.
2. **2FA (PRF-07):** włączenie TOTP (sekret i adres `otpauth://` do kodu QR, potwierdzenie kodem), kody zapasowe, wyłączenie, 2FA e-mail. Sekretów i kodów
   nie zapisuj ani nie loguj. `TwoFactorCubit`.
3. **Bezczynność (PRF-02):** automatyczne „zaraz wracam” po czasie z preferencji (`enableAutoAway`, `idleTimeLimit`), powrót po aktywności; źródło
   aktywności jako interfejs (klawiatura, wskaźnik, cykl życia aplikacji), bez zegarów, które budzą procesor bez potrzeby.
4. **Dostęp do konta (KS-07, KS-08, KS-09):** rejestracja według ustawień serwera (otwarta, sekretny adres, wyłączona, pola własne, zatwierdzanie przez
   administratora), prośba o reset hasła (bez zdradzania, czy konto istnieje), zaproszenia: utworzenie, sprawdzenie tokenu, użycie po zalogowaniu.
   Rozpoznanie linków `https://go.rocket.chat/invite?…`, `rocketchat://…` i `/invite/<token>` jako czysta funkcja z ochroną przed obcym hostem.
5. **Katalog (SRCH-03):** `directory` dla kanałów, użytkowników i zespołów ze stronami, sortowaniem i filtrem, `CatalogCubit` (spóźnione odpowiedzi,
   opóźnienie wpisywania, uprawnienia do e-maili).

Testy jednostkowe i `live`. `tool/check.sh --live` przechodzi. Raport: `docs/raporty/f5-profil.md` z opisem klas dla autora ekranów.
