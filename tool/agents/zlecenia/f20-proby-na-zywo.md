# f20-proby-na-zywo: brakujące próby w działającej aplikacji (szyfrowanie, bloki aplikacji, przeglądarka)

`docs/raporty/f17-przeglad-dokonczen.md` w punkcie 7 wymienia próby, których nie zrobiono. To jest całe zadanie: **najpierw próby na żywo, potem poprawki**. Sam przegląd kodu i testy jednostkowe nie wystarczą.
Serwery: `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`), `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`). Zmienne czytaj, nie wypisuj. Zmienione uprawnienia i ustawienia od razu
przywracaj. Kontenerów nie zatrzymuj ani nie usuwaj. Serwera 3000 nie ruszaj poza `tool/check.sh --live`. Konta i pokoje, które utworzysz, na koniec usuń, a tokeny REST wyloguj.
Klient do porównania: oryginalny web w headless Chrome. Równolegle inny agent uruchamia aplikację przy zadaniu f18, więc używaj własnych ekranów Xvfb, portów i kont z przedrostkiem `f20-`.

1. **Szyfrowanie bez sieci** (NAP-24), aplikacja Linux przez własny pośrednik TCP, który zrywa połączenia: start bez sieci, czytanie odszyfrowanych, pisanie do kolejki, powrót sieci i wysłanie dokładnie raz, web odczytuje.
   Hasło E2EE zmienione w web i klucze zresetowane w web w czasie, gdy aplikacja była bez sieci: co widzi użytkownik po powrocie.
2. **Reset klucza pokoju** (NAP-25) z aplikacji i z web, przy trzeciej osobie w pokoju; stare i nowe wiadomości u wszystkich trojga; komunikat na ekranie logowania po resecie własnych kluczy, także z drugim kontem w aplikacji.
3. **Bloki aplikacji** (NAP-31, UIK-01, UIK-02) obok web na emulatorze z `docs/raporty/f14-aplikacje/emu/`: `time_picker`, `linear_scale`, `callout`, `conditional`, data po polsku i angielsku, rozmiar obrazka, „Pokaż więcej”, przypięty nagłówek
   okna; w wiadomości, oknie i panelu bocznym; wysyłane wartości porównaj z web pole po polu.
4. **NAP-34 w prawdziwej przeglądarce:** prawy przycisk na wiadomości, pokoju, polu tekstowym, linku i obrazku; menu przeglądarki tylko tam, gdzie ma być.
5. **Uprawnienia na żywo** obok web: panele, pole wiadomości (wyciszenie, pokój tylko do odczytu) i nagłówek przy zabraniu i oddaniu roli.
6. **Praca w tle:** aplikacja otwarta godzinę z drugim klientem piszącym co minutę. Pamięć na początku i końcu, liczba połączeń, brak opóźnionych albo zgubionych wiadomości. Puść to na początku, równolegle z resztą.

Zakres plików: `lib/src/{permissions,e2ee,uikit}/**`, `packages/rc_e2ee/**`, `packages/rc_data/lib/src/e2ee/**`, `packages/rc_ui/lib/src/uikit/**`, ich testy, `lib/l10n/app_*.arb`; gdzie indziej tylko najmniejsze zmiany.
Równolegle inni pracują nad: wieloma kontami i zamrożeniem na Linuksie (`session`, `app`, `notifications`, `desktop`, `links`) oraz lokalnym archiwum i szukaniem (`packages/rc_data` poza `e2ee`, `message_lists`, `rooms`, `preferences`).
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f20-proby-na-zywo.md`: tabela wszystkich prób z wynikiem i dowodem, znalezione i poprawione błędy, które z NAP-24, NAP-25, NAP-31, NAP-34, UIK-01, UIK-02 można odhaczyć, czego nie sprawdzono.
