# f6-markdown-przeglad: niezależny przegląd parsera markdown, komend slash i UiKit

Kod napisał inny agent (opis: `docs/raporty/f6-markdown-komendy.md`; zmiany: commit scalający „Parser markdown, komendy slash i bloki UiKit (logika)”,
jego `^1...^2`). Nie zakładaj, że raport ma rację: sprawdzaj kod, źródła Rocket.Chat 9.1.2 (publiczne repo, tag 9.1.2) i serwer testowy.

Szukaj prawdziwych błędów, nie stylu:
- **Parser, zgodność:** nagraj na serwerze NOWY zestaw co najmniej 1000 tekstów, których autor nie widział (generator losowo składający znaczniki, wzmianki,
  adresy, emoji, polskie znaki, RTL, listy, cytaty, kod, znaczniki czasu, KaTeX i niedomknięte konstrukcje, ze stałym ziarnem), porównaj AST. Każda
  różnica to błąd albo opisany wyjątek. Do danych testowych dodaj tylko przypadki, które wykryły błąd.
- **Parser, odporność i czas:** wyjątki i przepełnienie stosu na losowych bajtach i głębokich zagnieżdżeniach także po kompilacji do JavaScriptu (Chrome ma
  mniejszy stos); czas typowej wiadomości (mediana i 99 percentyl) i 1000 wiadomości, bo parser działa przy przewijaniu; czy wynik da się bezpiecznie
  zapamiętać dla tej samej wiadomości i opcji.
- **Linki:** `javascript:`, `data:`, znaki sterujące, homografy, tekst linku udający inny adres; jak wygląda to dalej w `MdLink` i otwieraniu.
- **Komendy:** tekst zaczynający się od `/`, który nie jest komendą (ścieżka, `//`, komenda w środku), wysyłka w trakcie wykonywania, zmiana pokoju i zamknięcie,
  uprawnienia zmienione w trakcie, komenda w wątku, w pokoju tylko do odczytu i zaszyfrowanym (parametry nie mogą wyjść jawnie wbrew ustawieniu),
  podwójne wykonanie po błędzie sieci (komenda nie jest idempotentna: czy użytkownik wie, że wynik jest niepewny), utrata wpisanego tekstu.
- **Wiadomości efemeryczne:** nie mogą trafić do bazy, liczników ani powiadomień; inny pokój; duplikaty; wylogowanie.
- **UiKit:** porównaj model i ciała żądań pole po polu z `packages/ui-kit` i `ActionManager` 9.1.2; nieznane i uszkodzone bloki; `appId` w adresie; triggerId
  (powtórzenie, spóźniona odpowiedź, zamknięcie); adresy przycisków i obrazów; wielkie dane.

Zakres plików: pliki dodane albo zmienione w tym zadaniu i ich testy. Nie ruszaj `packages/rc_ui`, `packages/rc_data`, `lib/l10n`, `lib/src/room*`, `lib/src/app`,
`lib/src/session`, `packages/rc_e2ee`. Pokoje testowe tylko własne, usuwane także po błędzie. Ustawień serwera nie zmieniaj i niczego na nim nie instaluj.
Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` przechodzi.
W kodzie i raporcie nie używaj nazw naszych komputerów ani ścieżek domowych (przykładowy host: `chat.example.com`).
Raport: `docs/raporty/f6-markdown-przeglad.md`: co znaleziono, poprawiono, odrzucono i dlaczego.
