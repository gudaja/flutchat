# f3-watki: wątki, dyskusje i pozostałe operacje na wiadomościach (bez wyglądu)

Zakres plików: `packages/rc_core/**`, `packages/rc_rest/**`, `packages/rc_data/**`, `packages/rc_realtime/**`, nowe `lib/src/thread/**` i
`lib/src/message_lists/**`, `test/thread/**`, `test/message_lists/**`, atrapy w `test/helpers/**`; w `lib/src/room/composer_cubit.dart`,
`room_cubit.dart` i `timeline.dart` tylko zmiany potrzebne do ponownego użycia ich w wątku. Nie ruszaj ekranów (`*_page.dart`, `*_pane.dart`),
`lib/src/app/**`, `lib/l10n/**`, `packages/rc_ui/**`: robią je równolegle inni (napisy wypisz w raporcie). Równolegle zadanie f3-pliki dopisuje
do `RcRestApi` metody plików i emoji: dopisuj własne w osobnym, opisanym komentarzem bloku na końcu interfejsu i klasy. Bez nowych
zależności. Źródło: `docs/research/01-rest-i-logowanie.md` §6, `docs/research/02-realtime-ddp.md`, `docs/research/03-funkcje-i-parytet.md`.

## 1. Wątki (THR-01…04)
- Dane: strony `chat.getThreadMessages`, uzupełnianie po przerwie (`chat.syncThreadMessages`), na żywo z istniejącego strumienia pokoju,
  `chat.readThread`, obserwowanie, lista wątków pokoju (wszystkie, obserwowane, nieprzeczytane) ze stronami i wyszukiwaniem. Odpowiedź w wątku z
  opcją „wyślij też na kanał” (`tshow`), stan wysyłki i ponawianie jak na osi pokoju. Liczniki `tunread*` pokoju zgodne z serwerem.
- Odpowiedź, która przyszła na żywo, zanim wątek otwarto, nie może spowodować luki ani podwójnego wpisu; zmiana `tcount` rodzica
  aktualizuje oś. Test losowy synchronizacji w `rc_data` rozszerz o wątki.
- `ThreadCubit`: rodzic, oś odpowiedzi (grupowanie i separatory z `timeline.dart`), doczytywanie, oznaczanie jako przeczytany na tych samych
  zasadach co pokój, „pisze…” z `threadId`, obserwuj. Pole wiadomości z istniejącego `ComposerCubit` z osobnym szkicem na wątek.
  `ThreadListCubit` z filtrem.

## 2. Operacje na wiadomościach (MSG-10…14, SRCH-01, DSC-01)
- Przypnij, odepnij, gwiazdka, oznacz jako nieprzeczytane od wiadomości, zgłoś; listy przypiętych, z gwiazdką i wzmianek; szukanie w
  pokoju ze stronami. Uprawnienia i ustawienia (`Message_AllowPinning`, `pin-message`, `Message_AllowStarring`…) przez `RoomRules` w
  `lib/src/permissions/room_rules.dart` (wolno dopisać).
- Odnośnik do wiadomości w formacie oryginału (`?msg=`) i jego rozpoznanie; cytat przez wstawienie odnośnika jak w oryginale; przekazanie.
- Skok do wiadomości spoza wczytanej historii: `rooms.history` albo `chat.getMessage` plus okno wokół niej, bez psucia osi z luką
  (osobne okno danych albo znacznik luki; opisz wybór). To najtrudniejsza część: zacznij od testów opisujących oś z luką.
- Dyskusje: utworzenie z pokoju i z wiadomości, dane do kafelka `discussion-created`.

Zmiany kontraktu opisz w dokumentacji metod. Testy jednostkowe, losowe i tag `live` (dwie sesje, własne pokoje, sprzątane).
`tool/check.sh --live` przechodzi. Raport: `docs/raporty/f3-watki.md` z opisem klas dla autora ekranu.
