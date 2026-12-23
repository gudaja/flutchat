# f6-e2ee-przeglad: niezależny przegląd szyfrowania end-to-end

Kod napisał inny agent (opis: `docs/raporty/f6-e2ee.md`; zmiany: commit scalający „Szyfrowanie end-to-end (logika): pakiet rc_e2ee”, jego `^1...^2`).
Nie zakładaj, że raport ma rację: sprawdzaj kod, źródła Rocket.Chat 9.1.2 (publiczne repo, tag 9.1.2, `client/lib/e2ee` i serwer) i żywy serwer z E2EE
(`http://localhost:3100`, dane w `~/flutchat-agents/serwer-e2e/.env`: czytaj zmienne, nie wypisuj; instancja jednorazowa, kontenerów nie zatrzymuj).

Szukaj prawdziwych błędów, nie stylu. Myśl jak atakujący i jak złośliwy serwer:
- **Wyciek:** hasło E2E, klucz prywatny, klucze pokoi albo treść w logach, wyjątkach, `toString`, stanie, żądaniach (także błędnych, ponawianych, przy edycji,
  cytatach, wątkach, wzmiankach, nazwach plików, `alt`, podglądach linków, komendach `/` i komendach klienta); pokój, którego stan szyfrowania jest nieznany
  albo zmienia się w trakcie wysyłki; serwer, który kłamie `encrypted: false` w pokoju dotąd szyfrowanym (czy klient po cichu przechodzi na tekst jawny?).
- **Podstawienie klucza:** serwer albo członek podsuwa inny klucz publiczny, sugerowany klucz lub `oldRoomKeys`; czy możliwe jest szyfrowanie kluczem znanym
  atakującemu bez śladu; co robi oryginał i czy użytkownik da się ostrzec (odcisk klucza, zmiana klucza). Różnice wobec oryginału opisz jako decyzję.
- **Kryptografia:** jednorazowość IV i licznika (także ponowienia, pliki, wiele wiadomości naraz), źródło losowości, sprawdzanie znaczników i długości,
  porównania, dane skrócone i zamienione między wiadomościami i pokojami, v1 bez uwierzytelnienia (co pokazujemy), siła losowego hasła, liczba iteracji
  sterowana przez serwer (za mała, ogromna: zawieszenie).
- **Stan i wyścigi:** reset na innym urządzeniu, wylogowanie w trakcie operacji, dwa konta naraz, zamknięcie w trakcie, wejście i wyjście członka w czasie
  rotacji, dwie osoby tworzące klucz, pętla sugestii, usunięcie kluczy lokalnych (utrata historii bez ostrzeżenia).
- **Pliki:** podmiana, skrót, bajty oddane przed sprawdzeniem, duże pliki (pamięć), przerwanie i ponowienie, nazwa i typ z niezaufanych metadanych.
- **Odporność:** 20 000 losowo uszkodzonych wiadomości, kluczy i subskrypcji: nigdy wyjątku poza pakiet ani treści pokazanej jako zaufana.
- **Testy:** czy atrapa serwera zachowuje się jak prawdziwy; powtórz testy `live-e2e` i dopisz brakujące scenariusze.

Zakres plików: `packages/rc_e2ee/**`, bloki i pliki E2EE w `packages/rc_core` i `packages/rc_rest`, ich testy. Nic poza tym (`rc_data`, `rc_realtime`, `rc_ui`,
`lib` robią inni). Bez nowych zależności i bez własnych prymitywów kryptograficznych. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza
poprawka, osobny commit. `tool/check.sh --live` z `RC_E2E_*` przechodzi. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f6-e2ee-przeglad.md`: znalezione, poprawione, odrzucone i dlaczego, oraz lista ryzyk, o których ma wiedzieć użytkownik aplikacji.
