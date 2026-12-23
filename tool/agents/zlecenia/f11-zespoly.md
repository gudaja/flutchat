# f11-zespoly: zespoły i zaproszenia do pokoi

Pozycje z `docs/BACKLOG.md`: TEAM-02 (kanały zespołu: lista, dołączanie, autoJoin), TEAM-05 (konwersja kanał↔zespół, usunięcie zespołu), RL-15 (zaproszenia do pokoju,
status `invited`: przyjmij, odrzuć), oraz dokończenie TEAM-01, TEAM-03, TEAM-04, TEAM-06, jeśli czegoś w nich brakuje. Rozpoznanie, tworzenie zespołu i panel członków są już w kodzie.
Najpierw przeczytaj `docs/raporty/f4-pokoje.md`, `docs/raporty/f4-pokoje-przeglad.md`, `docs/design/ekrany.md` oraz kod: `lib/src/room/panels/**` (rejestr paneli `room_panels.dart`,
panele `room/`), `lib/src/room_info/**`, `lib/src/room_create/**`, `lib/src/permissions/**`, `lib/src/rooms/**`. Wygląd i zachowanie jak w Rocket.Chat 9.1.2 (publiczne repo, `apps/meteor/client`,
`apps/meteor/server` dla punktów API i zdarzeń).

Do zrobienia:
1. **Panel „Kanały zespołu”** w pokoju głównym zespołu: lista ze stronicowaniem, szukanie, filtr (wszystkie, autoJoin), wejście do kanału albo podgląd i dołączenie, dodanie istniejących
   kanałów, utworzenie nowego w zespole, przełącznik autoJoin, usunięcie kanału z zespołu; każda akcja tylko z właściwym uprawnieniem. Zmiany innych widać na żywo.
2. **Nagłówek:** kanał należący do zespołu pokazuje zespół i pozwala do niego przejść (publiczny lub gdy jestem członkiem), zespół ma swoją ikonę.
3. **Zarządzanie:** zamiana kanału w zespół i zespołu w kanał, przeniesienie kanału do zespołu, opuszczenie i usunięcie zespołu z wyborem, co z kanałami (jak kreator oryginału,
   w tym ostrzeżenie o kanałach, których jestem jedynym właścicielem), usunięcie członka z zespołu z wyborem jego kanałów.
4. **RL-15:** pokoje ze statusem `invited` na liście (osobna grupa lub znak jak w oryginale), ekran zaproszenia z „Przyjmij” i „Odrzuć”, licznik, brak ładowania historii przed przyjęciem.
   Najpierw sprawdź w kodzie serwera 9.1.2, kiedy ten status w ogóle powstaje (federacja, zwykłe zaproszenia); jeśli serwer testowy nie potrafi go wytworzyć, zrób to na podstawie
   ładunków z kodu serwera i napisz wprost, że na żywo nie sprawdzono.

Masz własny, jednorazowy serwer: `http://localhost:3200` (dane w `~/flutchat-agents/serwer-f11/.env`, czytaj zmienne, nie wypisuj). Równolegle ktoś zmienia na nim ustawienia logowania i rejestracji,
więc konta zakładaj kontem administratora, a ustawień logowania nie ruszaj. Kontenerów nie zatrzymuj ani nie usuwaj. Serwerów na portach 3000 i 3100 nie ruszaj.

Zasady: teksty tylko przez l10n (pl i en, grupy kluczy oddzielone pustą linią, metadane w jednej linii, po zmianie `flutter gen-l10n`); kolory, rozmiary i ikony tylko z motywu;
klawiatura, etykiety dla czytników, tekst 200%, szerokości od 320 px. Testy widżetów i goldeny jak w sąsiednich katalogach (5 motywów, komputer i dotyk).
Sprawdź na żywo na Xvfb kontami o różnych rolach (właściciel, moderator, członek, spoza zespołu). Zrzutów nie zapisuj w repo.

Zakres plików: nowy katalog `lib/src/teams/**`, `lib/src/room/panels/room/**`, `lib/src/room_info/**`, `lib/src/room_create/**`, `lib/src/permissions/**`, blok zespołów w `packages/rc_rest` i `rc_core`,
status zaproszenia w `packages/rc_data`, ich testy, `lib/l10n/app_*.arb`. We wspólnych plikach (`room_page.dart`, `room_header.dart`, `rooms/**`, `app/**`) tylko najmniejsze wstawki,
bo równolegle zmieniają je inni. Nie ruszaj `lib/src/{login,links,e2ee,profile,uikit}/**` ani pola pisania. Bez nowych zależności.
Commituj po każdym punkcie. `tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f11-zespoly.md`: przy każdej pozycji, co potwierdzono na żywo, a co tylko testem; wstawki we wspólnych plikach; czego nie zrobiono.
