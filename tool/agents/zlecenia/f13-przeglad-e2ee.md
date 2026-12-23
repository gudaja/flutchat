# f13-przeglad-e2ee: niezależny przegląd szyfrowania end-to-end

Kod napisał inny agent (`docs/raporty/f10-ekrany-e2ee.md`; logika: raporty f6 i f8 o E2EE). Scalenie „Ekrany szyfrowania end-to-end” połączyło go z zespołami, przyciskami aplikacji
i jednym oknem dyskusji. Nie zakładaj, że raport ma rację: sprawdzaj kod, źródła Rocket.Chat 9.1.2 i żywy serwer.

Serwer E2EE: `http://localhost:3100`, dane w `~/flutchat-agents/serwer-e2e/.env` (czytaj zmienne, nie wypisuj). Zakładaj własne konta i pokoje, zmienione ustawienia przywracaj.
Kontenerów nie zatrzymuj ani nie usuwaj. Serwerów 3000 i 3200 nie ruszaj.

Autor sprawdził wiele rzeczy tylko testami. Sprawdź je w działającej aplikacji, z **oryginalnym klientem web w przeglądarce headless** jako drugą stroną:
- **W obie strony z klientem web:** wiadomość, edycja, cytat, wątek, reakcja, wzmianka, obraz, dźwięk, dowolny plik (pobrany plik identyczny co do bajtu). Oba kierunki.
- **Klucze:** hasło z web odblokowuje naszą aplikację i odwrotnie; zmiana hasła; reset w aplikacji i w web (druga strona musi to zauważyć); nowy członek dostaje klucz pokoju
  i czyta to, co powinien, a niczego więcej; rotacja klucza pokoju; prośba o klucz, gdy nikt nie jest online.
- **Bez sieci i restart:** klucze i odszyfrowane wiadomości po ponownym uruchomieniu, wysyłka z kolejki po powrocie sieci, start bez sieci, uszkodzony magazyn kluczy.
- **Nic jawnego nie wychodzi:** przechwyć ruch HTTP i WebSocket. Tekst, nazwa i typ pliku, opis, szkic ani cytat nie mogą wyjść jawnie z pokoju szyfrowanego, także przy błędzie,
  zmianie szyfrowania w trakcie wysyłki, w wątku i w dyskusji. Hasło szyfrowania ani klucze nie trafiają do logów i `toString()`.
- **Wylogowanie:** okno z ryzykami na żywo, „Wyloguj mimo to”, brak kluczy i odszyfrowanych plików na dysku po wylogowaniu.
- **Po scaleniu:** nagłówek kanału zespołu, który jest szyfrowany (nazwa zespołu i klucz razem, 320 px, tekst 200%), menu „więcej” z panelami, przyciskami aplikacji i szyfrowaniem,
  okno dyskusji z wybieranym pokojem nadrzędnym (zmiana z szyfrowanego na zwykły i z powrotem), wiadomości z blokami w pokoju szyfrowanym.
- Pozostawione przez autora: blokady wysyłki i edycja wiadomości nieczytelnej w panelu wątku, podpowiedź o wysyłaniu bez szyfrowania. Zrób je.
- Web: szyfrowanie w naszej aplikacji web, w tym zapis pliku i odtwarzanie dźwięku.

Zakres plików: `packages/rc_e2ee/**`, `lib/src/e2ee/**`, `lib/src/thread/**` (tylko szyfrowanie), ich testy, `lib/l10n/app_*.arb`; gdzie indziej tylko najmniejsze zmiany potrzebne do naprawy.
Równolegle inni pracują nad: polem wiadomości (`composer`), listą pokoi, osią rozmowy, załącznikami, profilem. Tam błędy opisz w raporcie zamiast poprawiać, chyba że coś wychodzi jawnie.
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f13-przeglad-e2ee.md`: znalezione, poprawione, odrzucone i dlaczego; osobna tabela E2E-01…E2E-05: co potwierdzono na żywo i z którą drugą stroną, czego nie.
