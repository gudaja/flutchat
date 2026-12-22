# f2-synchronizacja: domknięcie luk i test całości na żywym serwerze

Zakres plików: `packages/rc_core/lib/src/contracts/realtime.dart` (tylko nowe zdarzenie opisane niżej), `packages/rc_realtime/**`,
`packages/rc_data/**`. `packages/rc_rest` tylko, gdy test na żywo wykaże w nim błąd (opisz go w raporcie). Zależności: do
`dev_dependencies` pakietu `rc_data` możesz dodać `rc_rest` i `rc_realtime` z tego repo, nic z zewnątrz.
Przeczytaj raporty `docs/raporty/f1-{rest,realtime,data}.md` oraz `docs/research/02-realtime-ddp.md` §7, §11 i część „Weryfikacja”.

## 1. Sygnał „pokój obserwowany”

Dziś `RcRealtime.watchRoom` nie mówi, kiedy subskrypcje pokoju działają. Zmiany między pobraniem REST a startem subskrypcji giną
do następnego połączenia. To samo dzieje się, gdy serwer odrzuci subskrypcję przez limit i zostanie ona ponowiona po czasie,
bo stan `connected` jest już wtedy ogłoszony.

- Dodaj zdarzenie `RoomWatchStarted(rid)` do `RealtimeEvent`. `DdpRealtime` wysyła je, gdy w stanie `connected` wszystkie
  subskrypcje obserwowanego pokoju stały się aktywne, a wcześniej nie były: po `watchRoom` w trakcie połączenia i po udanym
  ponowieniu po limicie. Nie wysyła go dla subskrypcji założonych przed `connected` (to obejmuje sam `connected`), dla pokoju już
  porzuconego ani dla starego gniazda.
- `rc_data`: `openRoom` w trakcie połączenia czeka na to zdarzenie krótko (parametr w `SyncConfig`), potem uzupełnia pokój, żeby
  zwykłe otwarcie kosztowało jedno uzupełnienie. Gdy zdarzenie przyjdzie później, pokój jest uzupełniany jeszcze raz. Dane lokalne
  są widoczne od razu, bez czekania.
- To samo dotyczy subskrypcji użytkownika (`subscriptions-changed`, `rooms-changed`) ponowionych po limicie: lista pokoi musi się wtedy
  uzupełnić. Wybierz najprostszy sygnał i opisz go w dokumentacji kontraktu.

## 2. Strony zmian według doprecyzowanego kontraktu

Komentarz `MessageChangesPage` w `rc_core` mówi teraz, że `rc_rest` sam robi zakładkę 1 ms, a `next` równe kursorowi żądania oznacza
brak postępu. Uprość `_pages`: bez własnego −1 i bez podwajania `count`; brak postępu to to samo co zbyt duża luka (pokój od nowa).
`FakeServer` ma zachowywać się jak `DioRestApi`, łącznie z limitem 100 na stronę. Dodaj do testu losowego usunięcia zbiorcze z jednym
`_deletedAt` dla liczby wiadomości większej niż strona i opóźniony start obserwacji pokoju.

## 3. Test całości na żywym serwerze

`packages/rc_data/test/live_test.dart`, tag `live`, zmienne jak w pozostałych testach live (`RC_URL`, `RC_TEST_PASSWORD`). Prawdziwe
`DioRestApi` + `DdpRealtime` + `SyncedAccount` na bazie w pamięci dla alice; bob działa przez REST. Własne grupy prywatne, usuwane na
końcu także po błędzie. Czekaj na warunek z limitem czasu, nie na stałe opóźnienia. Po każdym scenariuszu oś w bazie ma być równa
pełnej historii z REST:
- wysyłka, odbiór, edycja, usunięcie i reakcja na żywo;
- wiadomość wysłana natychmiast po `openRoom` (powtórz kilkanaście razy na różnych pokojach);
- przerwa w połączeniu, a w niej wiele wysyłek, edycji i usunięć, w tym więcej niż jedna strona;
- wyrzucenie alice z grupy w trakcie przerwy: pokój znika z listy;
- usunięcie w przerwie rodzica wątku (`t: "rm"`);
- `rooms.cleanHistory` w przerwie dla ponad 100 wiadomości (jeśli bob jako właściciel ma do tego prawo; jeśli nie, zapisz to);
- liczniki nieprzeczytanych i wzmianek po wiadomości boba oraz po `markRead`;
- `watchRoom` ponad limit subskrypcji serwera: po upływie limitu pokoje są uzupełnione bez ponownego połączenia. Ten scenariusz trwa
  około minuty, więc daj mu osobny test z własnym limitem czasu.

Sprawdź, że każdy nowy test pada bez poprawki, której dotyczy. Błędy znalezione przez test na żywo popraw i dopisz test jednostkowy.
Na końcu: `tool/check.sh` i `tool/check.sh --live` przechodzą. Raport: `docs/raporty/f2-synchronizacja.md`.
