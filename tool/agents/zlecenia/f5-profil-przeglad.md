# f5-profil-przeglad: niezależny przegląd profilu, 2FA, rejestracji, resetu hasła, zaproszeń i katalogu

Kod napisał inny agent (opis: `docs/raporty/f5-profil.md`; zmiany: commit scalający „Profil, 2FA, rejestracja, reset hasła, zaproszenia i katalog
(logika)”, jego `^1...^2`). Nie zakładaj, że raport ma rację: sprawdzaj kod, źródła Rocket.Chat 9.1.2 (publiczne repo, tag 9.1.2) i serwer testowy.

Szukaj prawdziwych błędów, nie stylu. Najważniejsze jest bezpieczeństwo:
- hasła, kody, sekret TOTP, kody zapasowe i tokeny: czy nie trafiają do logów, wyjątków, stanu dłużej niż trzeba, `toString`, adresów URL; czyszczenie po
  zamknięciu, przerwaniu i wylogowaniu; drugi składnik trzymany między `enableTotp` a `verifyTotp`; odpowiedź po `close`;
- linki zaproszeń i rejestracji: obcy host, podmiana schematu, znaki sterujące i homografy w hoście, port, podkatalog, `secret` i token wysłane do
  niewłaściwego serwera, przekierowania; nic nie idzie do obcego serwera przed zgodą;
- własny SHA-256: porównaj z niezależną implementacją na losowych danych wszystkich długości 0–300 bajtów i Unicode;
- `ProfileCubit`: wyścig sprawdzania nazwy, zapis w trakcie zmiany z innego urządzenia, częściowy zapis, zmiana hasła a bieżąca sesja i token
  (czy klient nie wylogowuje się sam i czy DDP nadal działa), zmiana nazwy użytkownika a wzmianki i `session.me`;
- `TwoFactorCubit`: przerwanie w każdym kroku, dwa urządzenia, włączenie wylogowuje inne sesje, ale nie własną (sprawdź na żywo na koncie tymczasowym);
- `RegistrationCubit`: podwójne wysłanie, wszystkie tryby serwera, pola własne, błędy bez kodu; `PasswordResetCubit` nie zdradza istnienia konta;
- `AutoAwayController`: uśpienie komputera, zmiana zegara, wyłączenie w trakcie, status ustawiony ręcznie przez użytkownika nie może zostać nadpisany;
- `CatalogCubit`: spóźnione odpowiedzi, stronicowanie przy zmianach, zmiana sortowania w trakcie.

Zakres plików: `lib/src/profile/**`, `lib/src/account_access/**`, `lib/src/catalog/**`, ich testy, bloki f5-profil w `packages/rc_core` i `packages/rc_rest`. Nie
ruszaj ekranów, `lib/src/session`, `lib/src/app`, `lib/src/room*`, `lib/l10n`, `packages/rc_ui`. Konta i pokoje testowe tylko własne, usuwane także po błędzie.
Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` przechodzi.
W kodzie i raporcie nie używaj nazw naszych komputerów ani ścieżek domowych (przykładowy host: `chat.example.com`).
Raport: `docs/raporty/f5-profil-przeglad.md`: co znaleziono, poprawiono, odrzucono i dlaczego.
