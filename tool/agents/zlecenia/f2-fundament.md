# f2-fundament: limity serwera, ustawienia bez sieci, wersje i licencja

Zakres plików: `packages/rc_core/**`, `packages/rc_rest/**`, `packages/rc_data/**`, `lib/src/session/**`, `lib/src/server/**`, `test/session/**`,
`test/server/**`, `test/helpers/**`. Nie ruszaj `lib/src/room/**`, `lib/l10n/**` (równolegle zmienia je inne zadanie; potrzebne napisy
wypisz w raporcie) ani `packages/rc_ui/**`. Bez nowych zależności.

## 1. Odpowiedź 429 (domyka F-01)
Reguły: `docs/research/01-rest-i-logowanie.md` §9. Klient REST czeka i ponawia odczyty oraz operacje bezpieczne do powtórzenia, według
nagłówków serwera, z limitem łącznego czekania i liczby prób; po limicie zgłasza dotychczasowy błąd. `chat.sendMessage` ma własne `_id`: sprawdź
na serwerze, co daje powtórka, zanim uznasz ją za bezpieczną. Logowania i kodu 2FA nie ponawiaj sam. Zamknięcie klienta i anulowanie kończą
czekanie od razu. Równoległe żądania do tego samego endpointu nie mają uderzać po kolei w ten sam limit. Zegar wstrzykiwany, testy bez
prawdziwego czekania.

## 2. Ustawienia i uprawnienia bez sieci (domyka F-04)
Teraz konto startuje z pustymi `ServerSettings` do pierwszego połączenia (`lib/src/session/open_account.dart`). Zapamiętuj ostatnie ustawienia
publiczne i role uprawnień w bazie konta (nowa tabela, migracja do wersji 2 z testem przejścia z wersji 1 na danych, zrzut schematu w
`drift_schemas/`). Dane z pamięci widać od pierwszej klatki, świeże je zastępują, `wipe` je usuwa. `PermissionsCubit` w `lib/src/permissions`
wolno zmienić tylko tyle, ile trzeba, żeby startował z zapamiętanych danych. Uwaga: baza w przeglądarce otwiera się dłużej i czasem ponownie
(`lib/src/storage/reopening_executor.dart`), więc otwarcie konta nie może czekać na sieć ani wywracać się na błędzie odczytu.

## 3. Wersja i licencja (domyka F-07, KS-01)
- Licencja i dostępne moduły z publicznego lub dostępnego dla zwykłego użytkownika endpointu (sprawdź na serwerze, co widzi konto bez praw
  administratora); błąd albo brak endpointu oznacza „nieznane”, nie awarię.
- Wersja serwera starsza niż wspierana: wynik w `ServerInfo` jako typ (ostrzeżenie, nie blokada).
- Logo i nazwa serwera (`Assets_logo`, `Site_Name`) w `ServerInfo`: adres pełny, SVG i brak logo obsłużone; samego obrazka nie rysuj.

Testy jednostkowe i tag `live`. Zmiany danych testowych na serwerze tylko we własnych pokojach i po sobie sprzątaj; nie wywołuj limitów na
wspólnych kontach dłużej niż jedną krótką próbę. `tool/check.sh --live` przechodzi. Raport: `docs/raporty/f2-fundament.md`.
