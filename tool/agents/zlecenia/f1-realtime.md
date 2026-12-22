# f1-realtime: połączenie na żywo (DDP)

Zakres plików: `packages/rc_realtime/**`. Kontraktów w `packages/rc_core` nie zmieniaj; problemy opisz w raporcie. Bez nowych
zależności.

Zaimplementuj `RcRealtime` z `rc_core` na `web_socket_channel`: klasa `DdpRealtime(session, …)` z wstrzykiwaną fabryką kanału,
zegarem i losowością, żeby testy nie czekały naprawdę. Szczegóły: `docs/research/02-realtime-ddp.md`, przede wszystkim §0,
§1, §2, §4, §8, automat stanów §10 i podział RT-1…RT-5, RT-7, RT-8. Synchronizacja przez REST (§11) należy do `rc_data`.

Na co uważać:
- `connect` musi być pierwszą ramką; na `ping` odpowiadaj dopiero po `connected`;
- kolejność: `connect`, logowanie tokenem, subskrypcje; stan `connected` dopiero, gdy wszystkie są `ready` albo odrzucone;
- limit 40 subskrypcji na 40 s na nazwę strumienia i odpowiedź `too-many-requests`: ponów po podanym czasie;
- po rozłączeniu odtwórz subskrypcje z listy pożądanych; ramki i timery ze starego połączenia ignoruj;
- ponawianie z rosnącym, losowo rozrzuconym opóźnieniem do 30 s; `reconnectNow` skraca czekanie, a przy pozornie żywym gnieździe
  najpierw sprawdza je pingiem;
- odrzucony token to stan `unauthorized` bez dalszych prób; chwilowy błąd nim nie jest;
- `watchRoom` liczy wywołania: dwa razy obserwowany pokój znika dopiero po dwóch `unwatchRoom`;
- „pisze…”: tylko `user-activity`; odświeżanie, wygaszanie i pomijanie własnego użytkownika według §6;
- niezrozumiała ramka nie może przerwać strumienia zdarzeń.

Testy: na nagranych ramkach z `test/fixtures/ddp` i na lokalnym fałszywym serwerze WebSocket (każde przejście stanu, ping przed
`connected`, zerwanie i odtworzenie, limit, zły token, brak wycieku timerów po `stop`). Do tego `test/live_test.dart` z tagiem
`live` (zmienne `RC_URL`, `RC_TEST_PASSWORD`, bez nich się pomija): dwie sesje, wiadomość, edycja, usunięcie, „pisze…”, obecność,
zerwanie i powrót. Token do testu live pobierz prostym żądaniem HTTP z `dart:io` tylko w teście. Uruchom je i podaj wynik.
