# f5-powiadomienia-przeglad: niezależny przegląd powiadomień, zasobnika i licznika

Kod napisał inny agent (opis: `docs/raporty/f5-powiadomienia.md`; zmiany: commit scalający „Powiadomienia systemowe, zasobnik, licznik i okno”,
jego `^1...^2`). Nie zakładaj, że raport ma rację: sprawdzaj kod i zachowanie klienta web 9.1.2 (publiczne repo, tag 9.1.2).

Szukaj prawdziwych błędów, nie stylu:
- decyzja: kolejność reguł, wątki i `tshow`, `muteFocusedConversations`, „zajęty”, powtórki po ponownym połączeniu, zdarzenie przed wczytaniem listy
  pokoi lub preferencji, pokój nieznany lokalnie, dwa konta naraz, wiadomość usunięta lub zmieniona, zanim powiadomienie się pokaże;
- `NotificationCenter` i `NotificationHub`: wyścig pokazania z przeczytaniem na innym urządzeniu (powiadomienie, którego nikt już nie zdejmie),
  zamknięcie konta i wylogowanie w trakcie, kliknięcie i odpowiedź przed rejestracją konta, odpowiedź bez sieci, stabilne id na pokój i
  konto, wycieki słuchaczy, treść ukryta także w odpowiedziach i podglądach, brak treści w logach;
- odpowiedź z tła na Androidzie zapisywana w `SharedPreferences`: prywatność (treść), podwójne wysłanie, wygaśnięcie, inne konto;
- tekst powiadomienia: znaczniki, linki, spoilery (nie mogą się ujawnić), szyfrowane wiadomości, bardzo długie i dziwne znaki;
- licznik zgodny z `useUnread` z web; tytuł karty; suma kont;
- okno i zasobnik: brak zasobnika, brak D-Bus, znikający demon, zmiana monitora, okno poza ekranem, zamykanie w trakcie zapisu, druga kopia pokazuje
  pierwszą (sprawdź na żywo na Xvfb), wyjście kończy proces zawsze;
- natywny kod w `windows`, `macos`, `ios`, `linux`, `android`: błędy kompilacji i pamięci, uprawnienia, eksportowane składniki Androida
  (`exported`, `PendingIntent` niezmienne poza polem odpowiedzi), R8.

Znane ograniczenie do usunięcia: `NotificationReceived` w `rc_core` nie ma `tmid`, `tshow` i wzmianek, więc centrum dociąga wiadomość z REST. Rozszerz
zdarzenie i parser w `rc_realtime` o pola, które serwer naprawdę przysyła (sprawdź na żywo i w źródłach), a zapytanie zostaw tylko tam, gdzie brakuje danych.

Zakres plików: `lib/src/notifications/**`, `lib/src/desktop/**`, ich testy, `integration_test/**`, pliki platform w części powiadomień i okna, zdarzenie
w `packages/rc_core` i parser w `packages/rc_realtime`. Nie ruszaj ekranów, `lib/src/session`, `lib/src/app`, `lib/main.dart`, `lib/l10n`, `packages/rc_ui`.
Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `tool/build.sh all` przechodzą.
Raport: `docs/raporty/f5-powiadomienia-przeglad.md`: co znaleziono, poprawiono, odrzucono i dlaczego.
