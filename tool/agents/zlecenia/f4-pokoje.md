# f4-pokoje: operacje na pokojach, członkowie i preferencje (bez wyglądu)

Zakres plików: `packages/rc_core/**`, `packages/rc_rest/**`, `packages/rc_data/**` (poza osią wiadomości i wątkami w `sync_engine.dart`,
`threads.dart`: równolegle trwa tam przegląd), nowe `lib/src/room_info/**`, `lib/src/preferences/**`, `lib/src/room_create/**`, ich testy,
atrapy w nowych plikach `test/helpers/`. Reguły uprawnień do pokoi w nowym `lib/src/permissions/room_admin_rules.dart`. Nie ruszaj ekranów,
`lib/src/rooms`, `lib/src/session`, `lib/src/app`, `lib/l10n`, `packages/rc_ui` (robią je inni; potrzebne napisy pl/en wypisz w raporcie).
Metody `RcRestApi` dopisz w osobnym, opisanym bloku na końcu. Bez nowych zależności. Źródła: `docs/research/01-rest-i-logowanie.md`,
`docs/research/03-funkcje-i-parytet.md`; zachowanie potwierdzaj na serwerze testowym.

1. **Pokój na liście (RL-05, RL-06, RL-07, ADM-09):** ulubiony, ukryj i otwórz ponownie, oznacz jako przeczytany i nieprzeczytany, opuść
   (ostatni właściciel nie może: czytelny błąd). Zmiana lokalna od razu, wycofanie po błędzie, zgodność z późniejszym zdarzeniem.
2. **Tworzenie i dołączanie (RL-10, RL-11):** kanał i grupa (prywatny, tylko do odczytu, broadcast, członkowie, temat), sprawdzenie nazwy
   według ustawień serwera, uprawnienia `create-c`/`create-p`; podgląd kanału bez członkostwa (historia tylko do odczytu) i dołączenie, także z hasłem.
3. **Informacje i członkowie (ADM-01…04):** opis, temat, ogłoszenie, strony członków z filtrem i statusem, role w pokoju (nadaj, zabierz
   właściciela, moderatora, lidera), dodaj i usuń członka, edycja ustawień pokoju, strony plików pokoju. Cubity `RoomInfoCubit`,
   `RoomMembersCubit`, `CreateRoomCubit` ze stanami ładowania, błędu i wyścigami po zmianie filtra.
4. **Preferencje (PRF-01, PRF-04, RL-04, NOT-05, NOT-06):** odczyt z `/me` i zapis przez istniejące `setPreferences`; model
   preferencji używanych przez klienta (sortowanie, grupowanie, format godziny, wysyłanie Enterem, dźwięki, powiadomienia), zmiany na żywo
   (`userData`/`…/preferences` ze strumienia), powiadomienia per pokój (`rooms.saveNotification`), własny status i opis. Czyste funkcje sortowania
   i grupowania listy pokoi (aktywność albo nazwa; nieprzeczytane, ulubione, typy) jak w oryginale, z testami tabelarycznymi.

Testy jednostkowe i `live` na własnych pokojach (sprzątane także po błędzie; preferencje kont testowych przywracane).
`tool/check.sh --live` przechodzi. Raport: `docs/raporty/f4-pokoje.md` z opisem klas dla autora ekranów.
