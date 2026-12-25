# Raport f3-watki-przeglad

Gałąź `pc2/f3-watki-przeglad`. Niezależny przegląd zadania f3-watki: wątki, okno skoku do
wiadomości, operacje na wiadomościach (`rc_data`, `rc_rest`, `lib/src/thread`,
`lib/src/message_lists`, `lib/src/room`, `lib/src/permissions`). Ekranów, `lib/src/app`,
`session`, `media`, `emoji`, `l10n` i `rc_ui` nie ruszałem.

## Wyniki

- `tool/check.sh --live` przechodzi (format, analyze, testy 6 pakietów; rc_data z live
  55 s przy obciążonej maszynie, ok. 43 s bez obciążenia).
- Test losowy, ziarna 1–3000 (`RC_SEEDS=1-1000`, `1001-2000`, `2001-3000` równolegle):
  wszystkie przechodzą, także 1248 i 1378.
- Nowe testy regresji: 4 w `sync_test.dart`, 2 w `query_plan_test.dart`, 5 w testach
  list i pola wiadomości, 1 w `thread_cubit_test.dart`, 2 w `message_links_test.dart`.
  Każdy z nich sprawdza zachowanie zmienione przez swoją poprawkę, więc bez niej nie
  przechodzi. Dla testów silnika sprawdziłem to, cofając poprawkę.

## Znalezione i poprawione błędy (jeden commit na błąd)

### rc_data: test losowy

Ziarna 1–3000 uruchamiałem w 6 procesach po 500. Każde niepowodzenie zredukowałem do
osobnego, deterministycznego testu w `sync_test.dart`. Za każdym razem winny był silnik,
a nie atrapa: atrapa robi to samo co serwer (zbiorcze usunięcie, rodzic wątku zostaje
jako `rm`, nieudana wysyłka, która jednak doszła).

1. **afe6075: wysyłka „nieudana”, która jednak doszła do serwera, zostawała nieudana na
   zawsze** (ziarno 2074). Gdy pokój pobierano od nowa (zbyt duża luka) albo pokój nie
   miał stanu, nikt nie sprawdzał, czy wiadomość z błędem jest na serwerze. Teraz po
   najnowszej stronie `_recheckFailed` pyta `chat.getMessage` o każdą nieudaną wiadomość
   pokoju. Jeśli wiadomość jest na serwerze w tym samym pokoju i od tego samego autora,
   staje się wysłana i wchodzi na oś według swojej pozycji. Test: „zbyt duża luka:
   nieudana, która jednak doszła, staje się wysłana”.
2. **a28fc58: spóźniona edycja wskrzeszała wiadomość usuniętą w luce** (ziarna 1502,
   308, 618, 695). Po pobraniu pokoju od nowa płot wersji (`_fences`) dotyczył tylko
   wiadomości do chwili resetu. Zdarzenie edycji wiadomości, która zniknęła w luce (bez
   nagrobka, bo nie widzieliśmy usunięcia), wstawiało ją z powrotem. Dotyczyło to także
   odpowiedzi w wątkach, również otwartych i bez okna. Teraz silnik pamięta najnowszy
   `ts` widziany na serwerze (`_seen`). Nieznana wiadomość o `ts ≤ seen`, leżąca w
   zakresie osi albo okna wątku, jest sprawdzana przez `chat.getMessage` (`_Fenced.check`),
   zanim się ją zapisze. Testy: „spóźniona edycja wiadomości usuniętej za grupą…” i
   „spóźniona edycja odpowiedzi usuniętej za grupą… (wątek otwarty i bez okna)”.
3. **e3e586a: osierocone odpowiedzi w wątkach bez okna zostawały w bazie** (ziarna 695 i
   1657). Pokój bez znacznika (pusta oś, rodzic usunięty zbiorczo) nigdy ich nie
   uzgadniał, bo strona osi pomija odpowiedzi. Teraz najnowsza strona pokoju zapomina
   wysłane odpowiedzi (bez `tshow`) w wątkach, które nie mają okna
   (`forgetWindowlessReplies`). Przy otwarciu wątku zostaną pobrane na nowo. Test:
   „najnowsza strona zapomina odpowiedzi w wątkach bez okna…”.

### rc_data: wydajność przy 50 tys. wiadomości

4. **9ee6a8d: pełne skany przy granicach osi i wątku oraz czytanie całego pokoju przy
   starszej stronie.**
   - `sync_marks` było przeszukiwane przez `LIKE 'low:<rid>|%'`. To pełny skan, a do
     tego bez rozróżniania wielkości liter i z `_` jako dowolnym znakiem, więc `rid` z
     `_` mógł trafić w klucze innego pokoju. Teraz jest to zakres klucza głównego
     (`MarkKeys.roomPrefixes`, `_keyPrefix`).
   - `loadOlder` i `loadWindowOlder` czytały czasy wszystkich wysłanych wiadomości pokoju
     (267 wierszy w teście, 131 ms przy 50 tys.). Teraz czytają tylko te nie nowsze niż
     granica.
   - Nowy `query_plan_test.dart` zbiera SQL przez `QueryInterceptor` i sprawdza w
     `EXPLAIN QUERY PLAN`, że zapytania obserwowanej osi, wątku i okna nie mają `SCAN`.
     Sprawdza też, że jedna starsza strona czyta mniej niż 50 wierszy.

### Aplikacja

5. **0bf2674: kolejna strona list (przypięte, z gwiazdką, wzmianki, wyszukiwanie) liczona
   od długości listy.** Strona samych powtórek (serwer dubluje przy remisach `ts`)
   zatrzymywała stronicowanie, a wiadomość usunięta z listy przesuwała offset. Teraz
   cubit trzyma przesunięcie serwera (`_offset`).
6. **c011c70: `loadMore` w trakcie opóźnienia wyszukiwania** dopisywał stronę starego
   tekstu do wyników nowego. Teraz nic nie robi, póki opóźnienie trwa.
7. **d08eed4: „pokaż też na kanale” (`tshow`) zostawało włączone po wysyłce**, więc każda
   kolejna odpowiedź szła na kanał. Teraz wyłącza się po wysyłce i wraca po błędzie, jak w
   Rocket.Chat przy domyślnym `alsoSendThreadToChannel`.
8. **2977360: nawiasy w nazwie pokoju w permalinku.** Nie były kodowane, więc link w
   Markdown `[ ](…)` urywał się na `)`. Teraz `(`/`)` → `%28`/`%29`.
9. **34c3f38: długość wiadomości z cytatami.** Serwer liczy `MessageMaxAllowedSize` z
   linkami cytatów, a cubit liczył sam tekst. Poza tym przy edycji sam cytat pozwalał
   wysłać pustą edycję. Teraz długość liczy się z cytatami, a przy edycji wymagany jest
   tekst.
10. **fae5e84: link do wiadomości w pokoju omnichannel** budowany był z nazwy (gościa), a
    serwer otwiera go po id pokoju.
11. **519ea70: komentarz `RoomRules.canReplyInThread`** opisywał inną regułę niż kod.
    Zmienia się tylko komentarz.

## Szybkość testów rc_data

Pełny rc_data z live trwał ok. 83 s (2,5 min na obciążonej maszynie). Bez live testy
trwają ok. 10 s, z czego test losowy zajmuje 9 s. Prawie cały czas live (62 s) zabierał
scenariusz limitu subskrypcji: 16 pokoi i czekanie na okno limitu DDP (40 subskrypcji na
40 s na połączenie, 80 na użytkownika), a reszta live czekała na niego w tym samym pliku.

**6093def:** pomocnicze funkcje live przeniosłem do `test/support/live_support.dart`, a
scenariusz limitu do osobnego `live_limit_test.dart`, który `dart test` uruchamia
równolegle z resztą. Scenariusz synchronizuje konto drugiego użytkownika z `.env`
(`RC_USER2`), a pisze i usuwa pierwszy. Dzięki temu limit na użytkownika nie dzieli się z
drugim plikiem. Liczba przypadków jest taka sama, a czas spadł do ok. 43 s.

## EXPLAIN QUERY PLAN (50 tys. wiadomości)

- Oś pokoju: indeks `messages_timeline (rid=?)`. Zakresu `ts` nie da się użyć przez `OR`
  z wiadomościami niewysłanymi, więc czytane są wiersze pokoju powyżej granicy. Tak jest
  od f2; przy granicy osi to tyle, ile pokazuje ekran, więc tego nie zmieniałem.
- Wątek: MULTI-INDEX OR, bez skanu. Okno skoku: indeks, bez skanu.
- `sync_marks`: był `SCAN`, teraz `SEARCH` po kluczu (punkt 4).

## rc_rest: zgodność z serwerem 9.1.2

Sprawdziłem na żywo, we własnych pokojach, parametry i odpowiedzi wszystkich metod f3.
Nie znalazłem błędów w kodzie. Rozbieżności serwera, które warto znać (nie poprawiane):

- `chat.getPinnedMessages` ignoruje `sort` i zwraca od najstarszej, a dokumentacja
  kontraktu w `rc_core` (`rest_api.dart`, `pinnedMessages`) mówi „od najnowszej”. Kontraktu
  nie zmieniałem, bo `rc_core` jest poza zakresem przeglądu. Do poprawy w osobnym zadaniu:
  dokumentacja albo odwrócenie listy.
- `chat.search` przy remisach `ts` dubluje i pomija wiadomości między stronami, nawet na
  niezmiennych danych, i odrzuca `sort`. Cubit usuwa powtórki po id; pominiętych nie da
  się odzyskać po stronie klienta.
- `rooms.history` z `aroundId` wskazującym odpowiedź w wątku zwraca tę odpowiedź mimo
  `showThreadMessages=false`. Okno jej nie pokazuje (filtr osi), więc ekran powinien
  w takim przypadku otworzyć wątek.
- `subscriptions.unread` z nieznaną wiadomością daje ten sam błąd co dla własnej.
- Błędy `chat.reportMessage` nie mają kodu.
- `count=0` zwraca wszystko (komentarz „jak na serwerze” jest nieścisły, zachowanie
  poprawne).
- `chat.syncThreadMessages` porównuje ściśle (`$gt`) i nie stronicuje. Załatwia to zakładka
  znacznika.

## Odrzucone lub niepoprawione

- **Uprawnienia, których nic jeszcze nie używa** (żaden ekran ich nie wywołuje, więc
  zostawiam to zadaniu z ekranami):
  - `canMarkUnread` i `canReport` nie wykluczają omnichannel.
  - `canMarkUnread` pozwala na odpowiedzi w wątkach.
  - `canPin` wymaga `canPost`, więc w pokoju archiwalnym nie da się odpiąć.
  - `canStartDiscussion` daje `true` dla niewczytanego pokoju.
- **`ThreadCubit.close()` bez ochrony przed podwójnym zamknięciem.** Jeśli `openThread`
  zawiedzie, zanim licznik się zwiększy, `closeThread` może zmniejszyć licznik innego
  widza. Wymaga błędu w bardzo wąskim oknie, a poprawka dotyka kontraktu liczników, więc
  zostawiłem to (niski priorytet).
- **Pobranie pokoju od nowa przy otwartym oknie skoku** usuwa wiersze okna i okno staje
  się puste do ponownego otwarcia. Zdarza się rzadko (luka ponad `maxSyncPages` stron
  podczas oglądania okna), a poprawka wymagałaby przebudowy resetu. Nie poprawiałem.
- Zgłoszenia, których nie potwierdził kod ani serwer, odrzuciłem bez zmian.

## Decyzje

- `RC_SEEDS` (np. `RC_SEEDS=1-3000`, domyślnie `1-200`) wybiera zakres ziaren testu
  losowego (ff8e115).
- `_recheckFailed` kosztuje jedno `chat.getMessage` na każdą nieudaną wiadomość pokoju
  przy każdej najnowszej stronie. Takich wiadomości jest zwykle zero albo kilka, więc to
  akceptowalne. Błąd sieci zostawia wiadomość nieudaną.
- Nieznana wiadomość z `ts ≤ seen` w zakresie osi lub okna wątku jest sprawdzana na
  serwerze. Gdy sprawdzenie zawiedzie, wiadomość „podejrzana” jest pomijana (wróci przy
  synchronizacji), a remis z płotem wersji zachowuje wersję ze zdarzenia (jak wcześniej).
- Odpowiedzi w wątkach bez okna są zapominane na najnowszej stronie pokoju. Kosztuje to
  ponowne pobranie przy otwarciu wątku, ale w bazie nie zostają sieroty.
- Scenariusz limitu live synchronizuje konto `RC_USER2`.

## Czego nie zrobiono

- Punkty z „Odrzucone lub niepoprawione”.
- Nie uruchamiałem aplikacji na Xvfb. Zmiany dotyczą cubitów i danych, są pokryte testami,
  a ekranów nie ruszałem.
