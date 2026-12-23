# f4-pokoje-przeglad: niezależny przegląd operacji na pokojach, członków i preferencji

Kod napisał inny agent (opis: `docs/raporty/f4-pokoje.md`; zmiany: `git log --oneline --first-parent` i commit scalający
„Operacje na pokojach, członkowie, preferencje (logika)”, czyli jego `^1...^2`). Nie zakładaj, że raport ma rację: sprawdzaj kod.

Szukaj prawdziwych błędów, nie stylu:
- `SubscriptionOverlay` i operacje z listy: wyścigi ze zdarzeniami (nieprzeczytane wraca na chwilę po „przeczytany”, bo zdarzenie poprzedniej
  operacji jest jeszcze w drodze: sprawdź, czy da się tego uniknąć bez zgubienia nowszej zmiany z innego urządzenia), kolejka operacji po błędzie,
  zamknięcie konta i `wipe` w trakcie, opuszczenie pokoju z niewysłanymi wiadomościami i otwartym wątkiem, wyrzucenie z pokoju w trakcie operacji.
- `SyncedPreferences`: zmiany z dwóch urządzeń, zmiana w toku i ponowne połączenie, nieznane wartości, start bez sieci.
- Cubity (`room_info`, `room_create`, `preferences`): spóźnione odpowiedzi, emisja po `close`, podwójne wysłanie, stronicowanie po usunięciu
  lub dodaniu członka, stan po częściowym błędzie zapisu ustawień.
- `RoomAdminRules`, `CreateRoomRules`, `checkRoomName`, `groupRooms`/`sortRooms`: zgodność z serwerem i klientem web 9.1.2 (źródła w
  publicznym repo i zachowanie serwera testowego), wydajność przy 2000 pokoi.
- `packages/rc_rest`: parametry i kody błędów na żywo we własnych pokojach.

Znane i do poprawy przy okazji: `canMarkUnread` i `canReport` w `lib/src/permissions/room_rules.dart` nie wykluczają omnichannel,
`canMarkUnread` pozwala na odpowiedzi w wątkach, `canPin` nie pozwala odpiąć w pokoju archiwalnym (sprawdź serwer), `canStartDiscussion` daje
prawdę dla niewczytanego pokoju; `pinnedMessages` w kontrakcie mówi „od najnowszej”, a serwer zwraca od najstarszej; `ThreadCubit.close()`
bez ochrony licznika po nieudanym `openThread`; pobranie pokoju od nowa przy otwartym oknie skoku opróżnia okno.

Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. Nie ruszaj ekranów (`*_page.dart`, `*_pane.dart`),
`lib/src/app`, `lib/src/session`, `lib/src/room/*.dart` poza koniecznym minimum, `lib/src/media`, `lib/src/emoji`, `lib/l10n`, `packages/rc_ui`.
`tool/check.sh --live` przechodzi. Raport: `docs/raporty/f4-pokoje-przeglad.md`: co znaleziono, poprawiono, odrzucono i dlaczego.
