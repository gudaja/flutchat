# f15-wiele-serwerow: kilka kont i serwerów naraz (KS-06)

## Projekt (przed kodem)

Najprostszy wariant, który spełnia zlecenie i nie rusza ekranów spoza zakresu.

**Właściciel kont: `SessionCubit`.** Trzyma uporządkowaną listę wpisów konta (`AccountEntry`: sesja,
otwarte `Account` albo stan „token odrzucony” / „nie dało się otworzyć”) i klucz aktywnego konta.
`SessionState.account` to nadal **aktywne** konto, a `status` opisuje aktywny wpis. Dzięki temu
wszystkie ekrany, które dziś czytają `context.select<SessionCubit, Account?>`, działają bez zmian i
przy przełączeniu budują się od nowa (są kluczowane kontem). Nowe operacje: `activate`, `startAdding`,
`cancelAdding`, `logOutAccount(key)`, `reorder`. Start: ostatnio używane konto otwiera się od razu,
pozostałe po nim, po kolei, w tle.

**Co ma każde konto osobno** (bez zmian w składaniu konta, bo już było kluczowane `accountKey`):
baza (`accountDatabaseName(accountKey)`), token w magazynie haseł, klucze E2EE
(`SecureE2eKeyStore(accountKey)`), połączenie DDP, klient REST, kolejka wysyłki (`SyncedAccount`),
pamięć plików, szkice. Nowe na konto: centrum powiadomień, auto-away, licznik nieprzeczytanych,
nazwa i logo serwera, ostatni adres w aplikacji, wyciszenie, motyw serwera.

**Co jest wspólne:** okno, zasobnik i licznik na ikonie (suma kont, bez wyciszonych), platforma
powiadomień (już rozdziela odpowiedzi po `accountKey`), kolejka linków, ustawienia urządzenia
(język, motyw globalny, rozmiar czcionki), nawigator.

**Trasy.** Ścieżki zostają. Przy dwóch i więcej kontach adresy ekranów konta dostają parametr
`?konto=<userId>@<host[:port][ścieżka]>`. Przekierowanie najwyższego poziomu:
- adres bez parametru (stary link, `context.go` z ekranu) dostaje parametr aktywnego konta,
- parametr innego otwartego konta przełącza na nie (to samo przy kliknięciu powiadomienia, przycisku
  paska i w przeglądarce „wstecz”), więc konto i adres zmieniają się w jednym przejściu, bez klatki z
  danymi poprzedniego konta,
- parametr nieznanego konta (np. po wylogowaniu) prowadzi do ostatniego adresu aktywnego konta.
Przy jednym koncie parametru nie ma, a dotychczasowe adresy działają jak dawniej. Dodawanie konta
(`adding`) wpuszcza na ekrany serwera i logowania mimo zalogowania.

**Interfejs.** Nowy komponent `RcServerBar` w `rc_ui` (pionowy pasek: logo albo litery, liczba
wzmianek, kropka nieprzeczytanych, znacznik aktywnego, przeciąganie, „+”). `RoomsShell` pokazuje go po
lewej na szerokim oknie od drugiego konta; na wąskim oknie nad górnym paskiem jest nazwa serwera, która
rozwija listę kont. Skróty Ctrl+1…9 (⌘ na Apple), menu konta: wycisz, motyw serwera, wyloguj.

**Motyw serwera (THM-04, WYG-24).** Lokalny wybór per `ServerKey`, ważniejszy od globalnego;
przełączenie konta zmienia motyw płynnie (animacja motywu `MaterialApp`). Przy kilku kontach
synchronizacja wyglądu z serwerem nie przenosi już motywu jednego konta na serwer drugiego.
