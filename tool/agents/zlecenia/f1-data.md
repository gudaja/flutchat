# f1-data: baza, repozytoria i synchronizacja

Zakres plików: `packages/rc_data/**`. Kontraktów w `packages/rc_core` nie zmieniaj; problemy opisz w raporcie. Bez nowych
zależności. Pakiet zależy tylko od `rc_core` i `drift`: REST i połączenie na żywo dostaje jako `RcRestApi` i `RcRealtime`.

Zaimplementuj `AccountRepository`, `RoomRepository` i `MessageRepository`. Konstruktor `SyncedAccount` przyjmuje sesję, oba
interfejsy, publiczne ustawienia i `QueryExecutor` drift (otwiera go aplikacja, także na web). Jedna baza na konto.
Algorytm: `docs/research/02-realtime-ddp.md` §7 i §11, dane: `docs/research/01-rest-i-logowanie.md` §4–§6.

Schemat: pokoje, subskrypcje, wiadomości (kolumny do sortowania i filtrów plus cały JSON), znaczniki usunięcia, stan synchronizacji
i kursory historii. Wersja schematu i miejsce na migracje. Wygenerowane pliki `*.g.dart` dodaj do gita.

Reguły, każda z testem:
- wejście w `connected`: zdarzenia do bufora, potem uzupełnienie list i otwartych pokoi przez REST, potem zastosowanie bufora;
- zapis po `_id` tylko, gdy `_updatedAt` nie jest starszy; usunięta wiadomość nie wraca przez spóźnione zdarzenie;
- znaczniki synchronizacji tylko z czasu serwera, przesuwane po przejściu wszystkich stron; zakładka 2 s i usuwanie powtórek;
- zbyt duża luka (ponad 20 stron): wyczyść wiadomości pokoju i pobierz najnowszą stronę, zachowując niewysłane;
- `removedIds` subskrypcji to id subskrypcji; pokój znika razem z nią;
- sortowanie osi po czasie, a przy równym po `_id`; zdarzenie innego pokoju nie odświeża osi otwartego;
- wysyłka: od razu `pending`, potem wersja serwera; wynik REST i zdarzenie mogą przyjść w dowolnej kolejności; po restarcie
  aplikacji `pending` staje się `failed`; wysyłki w jednym pokoju idą po kolei;
- edycja, usunięcie i reakcja: bez zmian lokalnych, jeśli serwer odmówi;
- wiadomości oczekujące nie wpływają na znaczniki synchronizacji;
- `openRoom`/`closeRoom` liczą wywołania, `stop` zwalnia timery i subskrypcje, `wipe` usuwa wszystkie dane konta;
- błąd REST podczas synchronizacji nie zrywa połączenia, tylko jest ponawiany.

Testy na bazie w pamięci i ręcznie napisanych atrapach obu interfejsów. Dodaj test losowy ze stałym ziarnem: serwer w pamięci,
losowe wysyłki, edycje, usunięcia, zerwania, duplikaty i przestawione zdarzenia; po uzupełnieniu stan bazy ma być równy stanowi
serwera.
