# f39-filmy-pamiec: filmy w pokoju bez rosnącej pamięci i bez awarii (Linux i pozostałe platformy)

Serwer do prób: `http://127.0.0.1:3100` (jednorazowy z E2EE, `~/flutchat-agents/serwer-e2e/.env`). Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj ani nie usuwaj, ustawień globalnych nie zmieniaj. Konta i pokoje, które utworzysz, na koniec usuń. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer.

Przeczytaj `docs/raporty/f37-cala-aplikacja.md` (p. 3, 6.1, 6.2 i „Jak powtórzyć”) oraz `lib/src/room/content/{media_player,video_surface,isolated_playback,kit_playback_engine,playback,player_options_io}.dart` z testami. Znane: 40 wizyt w pokoju z filmami podnosi RSS z 459 do 1867 MB, sterta Darta stoi, sam libmpv bez wtyczki nie rośnie, a przy szybkim przełączaniu aplikacja potrafi się przerwać (`double free`, wątek `core` mpv). Tego, co raport wykluczył, nie sprawdzaj od nowa.

1. **Podgląd filmu na liście bez żywego odtwarzacza.** Dziś każdy widoczny kafelek tworzy odtwarzacz i teksturę. Docelowo: kafelek pokazuje nieruchomą klatkę (obraz) z czasem trwania i przyciskiem, a odtwarzacz z teksturą powstaje dopiero po naciśnięciu odtwarzania i jest najwyżej jeden naraz. Wygląd ma zostać taki jak teraz (goldeny).
   - Klatkę rób jednym wspólnym odtwarzaczem, po kolei, tylko dla widocznych kafelków, i zapamiętuj (pamięć i plik podręczny konta, z limitem i czyszczeniem przy wylogowaniu, jak inne kopie plików). Film z pokoju szyfrowanego: klatka nie może trafić na dysk jawnie, jeśli sam plik tam jawnie nie trafia.
   - Gdy klatki nie da się zrobić (brak libmpv, kodek, sieć), kafelek pokazuje spokojny stan zastępczy, a nie błąd. Najpierw sprawdź pomiarem, czy zrobienie klatki bez tekstury wtyczki naprawdę nie zostawia pamięci; jeśli zostawia, wybierz inne rozwiązanie i podaj liczby.
   - Web nie używa libmpv: sprawdź, czy zmiana jest tam potrzebna, i nie pogarszaj go.
2. **Odtwarzanie i zamykanie.** 40 uruchomień filmu i wyjść z pokoju w trakcie odtwarzania, także szybkich: bez awarii i bez wzrostu liniowego. Jeśli tekstura wtyczki nadal zostawia pamięć, użyj ponownie jednego odtwarzacza zamiast tworzyć nowy.
3. **Limit zawieszonych odtwarzaczy** (p. 6.2 raportu) ma liczyć też te, które właśnie powstają.
4. **Rejestr obecności** (`lib/src/room/presence_registry.dart`, poprawka z f37): sprawdź, czy da się dostać powiadamiacz, który rejestr już zapomniał (ktoś trzyma go między `removeListener` a ponownym `addListener`, dwa widżety w jednej klatce), i przestać dostawać zmiany. Jeśli tak, popraw prosto i z testem.

Dowód: ten sam pomiar co w f37 (`pair:20:0:2` cztery razy) przed i po, na wydaniu Linux; do tego krok `videos` w `linux_memory_probe.py` naprawiony, żeby trafiał w przycisk. Cel: po rozgrzaniu przyrost między drugą a czwartą serią poniżej 50 MB. Jeśli celu nie da się osiągnąć, podaj liczby i przyczynę, nie dopasowuj miary.

Zakres plików: `lib/src/room/content/**`, `lib/src/room/presence_registry.dart`, najmniejsze konieczne wstawki w `lib/src/media/**` i ich testy, `test/helpers/linux_memory_probe.py`. Równolegle inni zmieniają `lib/src/local_search`, `packages/rc_data/lib/src/archive*.dart`, `lib/src/thread` i drobiazgi interfejsu (f40).
Bez nowych zależności, bez zmian schematu bazy. Każda zmiana zachowania: test, który bez niej nie przechodzi. `tool/check.sh --golden` przechodzi. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów. Zrzutów ani katalogów `failures/` i `build/` nie zapisuj w repozytorium.
Raport: `docs/raporty/f39-filmy-pamiec.md`: rozwiązanie, tabela przed i po, czego nie sprawdzono.
