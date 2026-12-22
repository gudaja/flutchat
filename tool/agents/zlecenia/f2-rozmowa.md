# f2-rozmowa: logika ekranu rozmowy i uprawnień (bez wyglądu)

Zakres plików: `lib/src/room/**` i `lib/src/permissions/**` (nowe katalogi), `test/room/**`, `test/permissions/**`. Nic poza tym: ekran, trasy
i napisy l10n dołoży następne zadanie, a komponenty `packages/rc_ui` robią równolegle inni. Bez nowych zależności. Styl jak w
`lib/src/rooms/room_list_cubit.dart` i `lib/src/session/session_cubit.dart`: Bloc/Cubit, stany z równością wartości, atrapy w
`test/helpers/fakes.dart` (rozszerz je we własnym pliku w `test/room/`). Żadnych tekstów dla użytkownika w cubitach: zwracaj typy.
API i zachowanie oryginału: `docs/research/03-funkcje-i-parytet.md` (pozycje RL, MSG, CMP), `docs/research/01-rest-i-logowanie.md` §5–§7.

## Oś rozmowy: `RoomCubit`
Wejście: `AccountRepository`, `RcRealtime`, sesja, `rid`. Wyjście: gotowa lista elementów osi do narysowania (sealed), od najnowszego:
wiadomość (pierwsza w grupie albo kolejna tego samego autora), separator dnia, separator nieprzeczytanych, wiadomość systemowa.
- Budowanie listy to czysta funkcja z osobnymi testami. Grupowanie jak w oryginale (`Message_GroupingPeriod`, ten sam autor i dzień, bez
  wątków/systemowych/`groupable: false`; sprawdź listę warunków w research/03). Dzień liczony w strefie urządzenia; strefa i zegar
  wstrzykiwane.
- Separator nieprzeczytanych stoi przy pierwszej cudzej wiadomości nowszej niż `lastSeen` z chwili otwarcia pokoju i nie przeskakuje, gdy
  w trakcie przeglądania pokój zostaje oznaczony jako przeczytany.
- Otwarcie i zamknięcie pokoju w repozytorium; starsze strony przez `loadOlder` bez równoległych wywołań, z ponowieniem po błędzie i
  znacznikiem początku historii.
- Oznaczanie jako przeczytane: tylko gdy pokój jest na wierzchu, aplikacja aktywna i użytkownik jest na dole osi (te trzy informacje podaje
  ekran); z ograniczeniem częstotliwości, bez pętli po własnym zdarzeniu.
- Kto pisze: ze zdarzeń `TypingChanged` tego pokoju (bez wątków). Obecność rozmówcy w rozmowie bezpośredniej, jeśli dane na to pozwalają.
- Akcje: ponów, porzuć, usuń, reakcja, edycja. Błąd akcji to jednorazowe zdarzenie dla ekranu, a nie zmiana listy.
- Pokój usunięty albo brak dostępu: osobny stan.

## Pole wiadomości: `ComposerCubit`
Tekst, wysyłanie (przycinanie, pusty tekst, limit `Message_MaxAllowedSize`), tryb edycji (wejście, zapis, anulowanie; strzałka w górę w pustym
polu edytuje ostatnią własną wiadomość, którą wolno edytować), szkic osobny dla każdego pokoju zapamiętany w obrębie sesji aplikacji, sygnał
„pisze…”: start przy pisaniu, koniec po wysłaniu, wyczyszczeniu i opuszczeniu pokoju. Tryb tylko do odczytu (`ro`, pokój zarchiwizowany,
brak uprawnienia `post-readonly`, zablokowana rozmowa) z powodem jako enum. Nieudana edycja nie traci wpisanego tekstu.

## Uprawnienia (F-05)
Klasa z regułą z research/01 §7.3: role uprawnienia ∩ (role użytkownika ∪ role w subskrypcji), dane z `RcRestApi.permissions()`, odświeżane
po ponownym połączeniu; bez danych zakładaj brak uprawnień ponad podstawowe. Funkcje: czy wolno edytować i usunąć wiadomość (ustawienia
`Message_AllowEditing`, `Message_AllowEditing_BlockEditInMinutes`, `Message_AllowDeleting`, `Message_AllowDeleting_BlockDeleteInMinutes`,
uprawnienia `edit-message`, `delete-message`, `delete-own-message`, `force-delete-message`, `bypass-time-limit-edit-and-delete`), reagować i
pisać w pokoju. Reguły sprawdź z opisem w research/03; czas porównuj z zegarem wstrzykiwanym.

Zakończ testem, który składa `RoomCubit` i `ComposerCubit` z prawdziwym `SyncedAccount` na bazie w pamięci i atrapach sieci: otwarcie,
starsza strona, wysyłka, odpowiedź serwera, edycja, usunięcie, zerwanie połączenia. `tool/check.sh` przechodzi. Raport:
`docs/raporty/f2-rozmowa.md` z opisem publicznych klas dla autora ekranu.
