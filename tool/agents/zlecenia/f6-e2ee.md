# f6-e2ee: szyfrowanie end-to-end, logika bez wyglądu

Funkcje: E2E-01, E2E-02, E2E-03, E2E-04, E2E-05. Zakres plików: nowy pakiet `packages/rc_e2ee/**` (Dart/Flutter, zależy od `rc_core`), dopisany do
workspace, `tool/check.sh` i CI tak jak pozostałe; w `packages/rc_core/**` i `packages/rc_rest/**` tylko nowe modele i metody `e2e.*` w osobnym, opisanym bloku
na końcu. Nie ruszaj `packages/rc_data`, `packages/rc_realtime`, `packages/rc_ui`, `lib/**` (robią je teraz inni; sposób podłączenia, potrzebne zdarzenia DDP,
zmiany w bazie i napisy pl/en opisz w raporcie). Dozwolona nowa zależność: `webcrypto` (zaakceptowana przez właściciela). Żadnych innych i żadnej własnej
implementacji prymitywów kryptograficznych. Sprawdź, że `webcrypto` buduje się i działa na VM w testach, na Linuksie i w przeglądarce (secure context:
`localhost`); dla pozostałych platform opisz, co wiadomo.

Źródło: `docs/research/05-e2ee-rozmowy-push-ci.md` rozdział 1 z załącznikami A i B (wektory i implementacja referencyjna), publiczne repo
RocketChat/Rocket.Chat (tag 9.1.2, `client/lib/e2ee`).

SERWER: tylko do tego zadania działa na tym komputerze osobna instancja z włączonym E2EE pod `http://localhost:3100`. Dane dostępowe: plik
`~/flutchat-agents/serwer-e2e/.env` (czytaj zmienne, nie wypisuj i nie kopiuj; `ROOT_URL`, `RC_ADMIN_USER`, `RC_ADMIN_PASSWORD`, `RC_TEST_PASSWORD`; konta
alice, bob, carol). To instancja jednorazowa: możesz na niej zmieniać ustawienia i resetować klucze kont. Kontenerów nie zatrzymuj i nie usuwaj, zrobi to
zlecający. Głównego serwera testowego (port 3000) nie zmieniaj, a zwykłe testy `live` puszczaj jak dotąd na nim. Testy E2EE oznacz `live-e2e`, z adresem
z `RC_E2E_URL`; bez tej zmiennej są pomijane.

1. **Klucze użytkownika (E2E-01):** generacja, zapis zaszyfrowany hasłem (v2, odczyt także v1), losowe hasło jak w oryginale, wejście hasłem na nowym
   urządzeniu, zmiana hasła, reset; stany jak w oryginale (wyłączone, wymaga hasła, zapisz hasło, gotowe, błąd). Klucz prywatny i hasło w pamięci
   bezpiecznej przez interfejs (implementację da aplikacja); nigdy w logach, wyjątkach i `toString`.
2. **Klucze pokoju (E2E-02, E2E-05):** utworzenie i wyścig dwóch osób, klucze dla członków, kolejka oczekujących, sugerowany klucz (przyjęcie i odrzucenie
   bez pętli), rotacja i `oldRoomKeys` do starej historii, włączanie i wyłączanie szyfrowania pokoju, wejście i wyjście członka.
3. **Wiadomości (E2E-03):** szyfrowanie i odszyfrowanie `rc.v2.aes-sha2`, odczyt v1; wysłanie, edycja, cytaty, wątki, wzmianki (`e2eMentions`), zdarzenie
   „nie można odszyfrować” z powodem i ponowienie po otrzymaniu klucza. Uszkodzone i podrobione dane nigdy nie kończą się wyjątkiem poza pakiet ani
   pokazaniem treści jako zaufanej. `msg` wysyłane na serwer puste: żadna treść jawna nie wychodzi z klienta (test przechwytujący ruch).
4. **Pliki (E2E-04):** szyfrowanie i odszyfrowanie strumieniowe, metadane, sprawdzenie skrótu, zgodność z klientem web.
5. **Zgodność:** wszystkie wektory z załącznika A w obie strony; na żywo dwóch użytkowników klientem Dart; na żywo klient Dart i ORYGINALNY klient web
   w headless Chrome na tej instancji (wiadomość, plik, wejście hasłem, w obie strony). Zrzutów i kluczy nie zapisuj w repo.

Zmiana w pakiecie nie może spowolnić zwykłych pokoi: pokazuj czasy odszyfrowania 1000 wiadomości. `tool/check.sh --live` przechodzi.
Raport: `docs/raporty/f6-e2ee.md` z opisem klas, planem podłączenia do synchronizacji i ekranów oraz listą tego, czego nie sprawdzono.
