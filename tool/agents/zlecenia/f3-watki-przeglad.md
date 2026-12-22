# f3-watki-przeglad: niezależny przegląd wątków, okna skoku i operacji na wiadomościach

Kod napisał inny agent (opis: `docs/raporty/f3-watki.md`; zmiany: `git log --oneline 3d033bc..HEAD --grep f3-watki` i commity
gałęzi scalonej ostatnim commitem scalającym, czyli `git diff HEAD^1...HEAD^2`). Nie zakładaj, że raport ma rację: sprawdzaj kod.

Szukaj prawdziwych błędów, nie stylu:
- `packages/rc_data`: ciągłość osi i granice (`low:`, `thread:`, `tsync:`), wyścigi zdarzeń z pobraniami, zamknięcie konta i
  `wipe` w trakcie, przerwa w połączeniu podczas każdego kroku, usunięcia, remisy czasów, wydajność zapytań przy 50 tys.
  wiadomości (EXPLAIN QUERY PLAN, brak pełnych skanów w `watch`), okno skoku łączące się z osią, wycofanie lokalnych zmian po błędzie.
- `packages/rc_rest`: parametry i odpowiedzi zgodne z serwerem 9.1.2 (sprawdź na żywo w swoich pokojach), stronicowanie.
- `lib/src/thread`, `lib/src/message_lists`, `lib/src/room`, `lib/src/permissions`: wycieki subskrypcji i liczników, emisja po `close`,
  spóźnione odpowiedzi po zmianie filtra lub tekstu, zgodność `RoomRules` z serwerem, szkice, `tshow`, cytaty (kodowanie linków).

Test losowy: uruchom `random_sync_test.dart` dla ziaren 1–3000 podzielonych na równoległe procesy (zmień zakres przez zmienną
środowiskową, domyślnie 1–200). Ziarna 1248 i 1378 nie przechodziły przed tą zmianą (po uzupełnieniu zostawały wiadomości usunięte na
serwerze). Każdy błąd sprowadź do minimalnego testu i popraw w silniku, a nie w teście; jeśli wina leży po stronie atrapy, udowodnij to
zachowaniem prawdziwego serwera.

Pełny test `rc_data` trwa teraz około 2,5 minuty na obciążonym komputerze: znajdź, co jest wolne, i przyspiesz bez zmniejszania liczby
sprawdzanych przypadków.

Znalezione błędy popraw (najmniejsza zmiana, test regresji, osobny commit na błąd). Zakres plików jak wyżej wraz z testami; nie ruszaj
ekranów (`*_page.dart`, `*_pane.dart`), `lib/src/app`, `lib/src/session`, `lib/src/media`, `lib/src/emoji`, `lib/l10n`, `packages/rc_ui`.
`tool/check.sh --live` przechodzi. Raport: `docs/raporty/f3-watki-przeglad.md`: co znaleziono, co poprawiono, co odrzucono i dlaczego.
