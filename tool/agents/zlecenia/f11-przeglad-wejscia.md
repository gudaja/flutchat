# f11-przeglad-wejscia: niezależny przegląd ekranów wejścia i linków systemowych

Kod napisał inny agent (opis: `docs/raporty/f9-ekrany-wejscia.md`; zmiany: commit scalający „Ekrany wejścia: logowanie zewnętrzne, rejestracja, reset, zaproszenia, linki,
wersja serwera”, jego `^1...^2`, oraz to, jak scalenie połączyło je z powiadomieniami, preferencjami i trasami `/channel/…?msg=`). Nie zakładaj, że raport ma rację: sprawdzaj
kod, źródła Rocket.Chat 9.1.2 i żywy serwer.

Masz własny, jednorazowy serwer: `http://localhost:3200`, poczta (mailpit) `http://localhost:8225`, dane w `~/flutchat-agents/serwer-f11/.env` (czytaj zmienne, nie wypisuj).
Na nim wolno zmieniać wszystkie ustawienia globalne. Kontenerów nie zatrzymuj ani nie usuwaj. Głównego serwera (port 3000) i serwera E2EE (3100) nie ruszaj.

Sprawdź to, czego autor nie mógł, i szukaj prawdziwych błędów, nie stylu:
- **Rejestracja (KS-07)** we wszystkich trybach: `Public`, `Disabled`, `Secret URL`, potwierdzenie e-mail, ręczne zatwierdzanie, pola własne (wymagane, lista, wzorzec, długość),
  zasady hasła, zajęty login i e-mail, zakazane domeny, powód rejestracji. **Reset hasła (KS-08)** z prawdziwym listem w mailpicie, do ustawienia nowego hasła i zalogowania.
- **Logowanie zewnętrzne (KS-10, KS-11):** postaw własnego, minimalnego dostawcę OAuth (Custom OAuth) i, jeśli się uda bez wielkiego nakładu, CAS jako skrypt na wolnym porcie;
  przejdź całe logowanie w aplikacji na Linuksie (WebKitGTK) i zewnętrzną przeglądarką: sukces, przerwanie w każdym momencie, błąd dostawcy, brak nazwy użytkownika, 2FA,
  zamknięcie okna, zmiana serwera w trakcie. `state`, jednorazowość i to, że cudza strona nie wstrzyknie swojego logowania.
- **Zaproszenia (KS-09):** nieważne, zużyte, wygasłe, pokój już dołączony, zbanowany, bez konta przez rejestrację z tokenem, link dla innego serwera.
- **Linki (SYS-04):** zimny start i druga kopia, kilka linków naraz, link w trakcie logowania, wylogowania, odtwarzania sesji i otwartego okna modalnego, linki złośliwe
  (znaki sterujące, bidi, bardzo długie, `javascript:`, `//host`, `@` w adresie, punycode), powrót `dalej=` poza aplikację. Link do wiadomości po scaleniu prowadzi do `?msg=`:
  sprawdź na osi, w wątku, dla wiadomości usuniętej i z niedostępnego pokoju. Okno zgody nie może zniknąć ani zostać potwierdzone bez działania użytkownika.
- **Podwójna logika po scaleniu:** `lib/src/rooms/room_links.dart` (adresy web) i `_findRoom` w `lib/src/links/system_links.dart` robią prawie to samo, są też dwa typy
  `RoomLinkKind`. Połącz w jedno miejsce bez zmiany zachowania poza naprawą różnic, które okażą się błędami.
- **Pierwsza synchronizacja:** wolny serwer, serwer padający w połowie, brak sieci od startu, odzyskanie połączenia, bardzo dużo pokoi (co najmniej 500).
- **Baner wersji (KS-12):** podpis listy, czas, tekst z serwera w kilku językach, link tylko http/https.
- Hasła, tokeny i sekrety nie trafiają do adresów, logów, `toString()` ani historii nawigacji (na web także do historii przeglądarki). Uruchom też aplikację **web** z tym serwerem.
- Goldeny i widoki przy 320 px, 200% tekstu, klawiaturze i czytniku; porównaj wygląd z oryginałem.

Zakres plików: `lib/src/{login,links,external_login,account_access,server_support,first_sync}/**`, `lib/src/rooms/room_links.dart`, `lib/src/app/routes.dart`, ich testy, `lib/l10n/app_*.arb`;
w `app.dart`, `router.dart`, `rooms_shell.dart` tylko najmniejsze zmiany. Bez nowych zależności. Skrypty dostawców testowych trzymaj w `test/` tylko, jeśli zostaną częścią testów.
Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f11-przeglad-wejscia.md`: znalezione, poprawione, odrzucone i dlaczego; osobna tabela KS-07…KS-12 i SYS-04: co potwierdzono na żywo, na jakiej platformie, czego nie.
