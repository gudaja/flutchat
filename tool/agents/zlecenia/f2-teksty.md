# f2-teksty: napisy rozmowy, wiadomości systemowe i szukanie rozmówców

Zakres plików: `lib/src/room/text/**` i `lib/src/directory/**` (nowe katalogi), `test/room/text/**`, `test/directory/**`, wpisy w
`lib/l10n/app_pl.arb` i `lib/l10n/app_en.arb` (tylko dopisywanie). Nie ruszaj ekranów, tras, `lib/src/session/**`, `packages/**`. Bez nowych
zależności. Styl jak w `lib/src/rooms/room_list_cubit.dart` i `lib/src/app/failures.dart`. Osobne zadanie równolegle zmienia pakiety
`rc_rest`, `rc_core` i `lib/src/session`, więc niczego tam nie poprawiaj: braki kontraktu opisz w raporcie.

## 1. Napisy rozmowy (czyste funkcje `(AppLocalizations, dane) → String`)
- Wiadomości systemowe (MSG-19): komplet typów z `docs/research/01-rest-i-logowanie.md` §6.8 i `docs/research/03-funkcje-i-parytet.md`,
  brzmienie jak w oryginale (polskie tłumaczenie Rocket.Chat, bez form zależnych od płci tam, gdzie da się ich uniknąć). Sprawdź na
  `Message` i w fixture, gdzie jest nazwa użytkownika, rola i nowa nazwa pokoju. Nieznany typ daje neutralny tekst, a nie wyjątek ani
  surowy kod. Usunięta wiadomość (`rm`) ma własny tekst. Nazwisko zamiast loginu, gdy włączone `UI_Use_Real_Name`.
- Daty: separator dnia („Dzisiaj”, „Wczoraj”, dalej pełna data), godzina przy wiadomości według `Message_TimeFormat` i
  `Message_DateFormat` serwera (podzbiór znaczników moment.js, nieznany format → format języka), czas na liście pokoi jak w oryginale.
  Zegar i strefa wstrzykiwane (`lib/src/room/clock.dart`).
- „X pisze…” dla jednej, dwóch i wielu osób; powody blokady pisania (`WriteBlock`); błędy operacji (`RoomActionFailure`); „edytowano” z
  datą; podgląd ostatniej wiadomości na liście pokoi (autor, „Ty:”, załącznik, wiadomość systemowa, usunięta, brak wiadomości), z
  tekstem oczyszczonym ze składni przez `plainText` z `rc_core` albo miejsce, w którym ta funkcja już jest.
- Opis wiadomości dla czytnika ekranu (A11Y-01): autor, czas, treść, reakcje, stan wysyłki, edycja.

## 2. Szukanie rozmówców i pokoi (SRCH-02, RL-09), bez ekranu
`DirectorySearchCubit`: zapytanie z opóźnieniem i odrzucaniem spóźnionych odpowiedzi, `RcRestApi.spotlight` plus natychmiastowe trafienia z
lokalnej listy pokoi, bez powtórzeń i bez własnego konta; osobne sekcje: moje pokoje, osoby, pozostałe kanały; stany pusty, szukam, błąd z
ponowieniem. Wybór wielu osób dla rozmowy grupowej (dodaj, usuń, limit `DirectMesssage_maxUsers` z ustawień serwera; sprawdź pisownię
klucza na serwerze) i otwarcie przez `RoomRepository.openDirectMessage`: zwraca `rid` do przejścia albo błąd. Podwójne naciśnięcie nie
tworzy dwóch rozmów.

Testy: tabela wszystkich typów systemowych w obu językach (żaden tekst nie jest pusty i żaden nie zawiera niepodstawionego parametru),
granice dni w dwóch strefach, odmiana liczebników po polsku, wyścigi wyszukiwania. `tool/check.sh` przechodzi. Raport:
`docs/raporty/f2-teksty.md` z opisem publicznych funkcji dla autora ekranu.
