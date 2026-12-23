# f13-przeglad-zespoly: niezależny przegląd zespołów, zaproszeń i ostatnich napraw

Kod napisali inni agenci (`docs/raporty/f11-zespoly.md`, `docs/raporty/f12-naprawy.md`). Nie zakładaj, że raporty mają rację: sprawdzaj kod, źródła Rocket.Chat 9.1.2 i żywy serwer.

Jednorazowy serwer: `http://localhost:3200`, poczta (mailpit) `http://localhost:8225`, dane w `~/flutchat-agents/serwer-f11/.env` (czytaj zmienne, nie wypisuj).
Zmienione ustawienia przywracaj. Kontenerów nie zatrzymuj ani nie usuwaj. Serwerów 3000 i 3100 nie ruszaj.

Autor zespołów sprawdził w aplikacji tylko konto właścicielki, bez końcowych kliknięć. Zrób w działającej aplikacji, porównując z oryginalnym klientem web:
- **Cztery role:** właściciel, moderator, członek, osoba spoza zespołu; zespół publiczny i prywatny, kanały publiczne i prywatne w środku. Co widać, co wolno, co mówi odmowa serwera.
- **Operacje do końca:** usunięcie członka, opuszczenie (także ostatni właściciel), usunięcie zespołu z wybranymi kanałami, zamiana w obie strony, przeniesienie kanału do zespołu, wyjęcie
  i usunięcie kanału, autoJoin z nowym członkiem. Po każdej stan w aplikacji (lista, nagłówek, otwarty panel) i na serwerze jest zgodny, też gdy tę samą rzecz robi w tej chwili ktoś inny
  albo sieć znika w połowie.
- **Zaproszenia do pokoi (RL-15):** stan `INVITED` powstaje tylko przez federację. Wpisz go wprost do bazy jednorazowego serwera dla własnego konta i sprawdź listę, ekran, brak historii,
  powiadomienia i przejście w zwykły pokój po zmianie z serwera.
- **„Moje zespoły” (TEAM-06):** porównaj z oryginałem i uzupełnij, jeśli czegoś brakuje.
- **NAP-01…NAP-06:** krótki, sceptyczny przegląd. Zwłaszcza: czy pobieranie całej grupy zmian naraz nie blokuje aplikacji przy kilku tysiącach wiadomości, czy `NAP-03` nie odrzuca poprawnych
  logowań (scalone konta, LDAP, 2FA, usługa własna), czy `RcModal` z tytułem w przewijanej treści działa we wszystkich oknach aplikacji (formularze z klawiaturą ekranową, listy w oknie).
- 320 px, tekst 200%, klawiatura i czytnik ekranu w panelu kanałów i kreatorach.

Zakres plików: `lib/src/teams/**`, `lib/src/room_create/**`, `lib/src/{external_login,links}/**`, `packages/{rc_rest,rc_realtime}/**`, `RcModal` w `rc_ui`, ich testy, `lib/l10n/app_*.arb`;
gdzie indziej tylko najmniejsze zmiany potrzebne do naprawy. Równolegle inni pracują nad: szyfrowaniem, polem wiadomości, listą pokoi, osią rozmowy, załącznikami, profilem.
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f13-przeglad-zespoly.md`: znalezione, poprawione, odrzucone i dlaczego; osobna tabela TEAM-01…TEAM-06, RL-15, NAP-01…NAP-06: co potwierdzono na żywo i jakim kontem, czego nie.
