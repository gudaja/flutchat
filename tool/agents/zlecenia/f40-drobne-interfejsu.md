# f40-drobne-interfejsu: drobne usterki z próby całej aplikacji

Serwer do prób: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych). Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj. Konta i pokoje, które utworzysz, na koniec usuń. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer.

Źródło: `docs/raporty/f37-cala-aplikacja.md`, p. 6.3, 6.4 i 6.5. Każdą usterkę najpierw odtwórz testem. Wzorcem jest oryginalny klient 9.1.2 (kod `apps/meteor/client` w publicznym repo RocketChat/Rocket.Chat): gdy robi tak samo jak my i ma to sens, zostaw i napisz to w raporcie.

1. Panel wątku po otwarciu: fokus w polu pisania (na dotyku bez wysuwania klawiatury bez potrzeby).
2. Szybka reakcja serca w web rysuje się na czarno, na Linuksie na czerwono: ma być ten sam kolorowy znak (sprawdź znak wariantu U+FE0F i krój).
3. Okno usuwania wiadomości i inne okna z działaniem niszczącym: domyślny fokus na „Anuluj”.
4. Ctrl+K: tekst szukania znika po otwarciu pokoju Enterem.
5. Web: separator „Nieprzeczytane wiadomości” po własnej wiadomości, jak w oryginale.
6. Formularz dyskusji: przycisk czyszczenia pokoju nadrzędnego poza kolejnością Tab tylko wtedy, gdy klawiatura ma inną drogę; inaczej zostaje.
7. „Dodaj konto”: puste pole adresu serwera (poprzedni serwer może być podpowiedzią obok).
8. Wyjście z kanału prywatnego: słownictwo zgodne z resztą aplikacji (kanał, nie grupa) w pl i en, we wszystkich tekstach.
9. Okno wylogowania mówi, że kopia historii na tym urządzeniu też zniknie, ale tylko gdy taka kopia jest.
10. Ekran blokady w motywie urządzenia, a nie zawsze jasny.
11. Web: bez zapytania `video-conference.capabilities`, gdy ustawienia serwera nie mają dostawcy (o ile publiczne ustawienia to mówią), i bez powtarzania zapytań `/api/apps/*`, które CORS zawsze odrzuci. Opisz wymagania CORS w dokumentacji wdrożenia web, jeśli taka jest.

Zakres plików: właściwe miejsca w `lib/src/**` poza `lib/src/room/content`, `lib/src/room/presence_registry.dart`, `lib/src/media` (f39) oraz `lib/src/local_search`, `lib/src/thread/thread_{cubit,view}.dart` i `packages/rc_data/lib/src/archive*.dart` (ARC-12): tam tylko najmniejsze konieczne wstawki. Teksty w ARB pl i en, zachowaj układ pliku, potem `flutter gen-l10n`.
Bez nowych zależności, bez zmian schematu bazy. Każda zmiana zachowania: test, który bez niej nie przechodzi. `tool/check.sh --golden` przechodzi. Na koniec przejdź poprawione miejsca w działającej aplikacji (Linux i web). W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów. Zrzutów ani katalogów `failures/` i `build/` nie zapisuj w repozytorium.
Raport: `docs/raporty/f40-drobne-interfejsu.md`: tabela punktów (poprawione, zostawione z powodem), czego nie sprawdzono.
