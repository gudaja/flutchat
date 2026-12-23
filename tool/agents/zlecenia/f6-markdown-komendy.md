# f6-markdown-komendy: parser markdown, komendy slash i bloki UiKit (bez wyglądu)

Funkcje: MSG-05, CMP-10, UIK-01, UIK-02, UIK-05. Zakres plików: `packages/rc_core/**`, `packages/rc_rest/**`, `packages/rc_realtime/**` (tylko w części
potrzebnej do tych funkcji), nowe `lib/src/commands/**`, `lib/src/uikit/**`, ich testy, nowe pliki w `test/helpers/`. Nie ruszaj `packages/rc_data`,
`packages/rc_ui`, `lib/l10n` ani pozostałych katalogów `lib/src` (robią je teraz inni; potrzebne napisy pl/en i sposób podłączenia opisz w raporcie).
Metody `RcRestApi` dopisz w osobnym, opisanym bloku na końcu. Bez nowych zależności. Źródła: `docs/research/*.md`, publiczne repo RocketChat/Rocket.Chat
(tag 9.1.2; `packages/message-parser` z gramatyką i testami, `packages/ui-kit`, `apps/meteor/client`); zachowanie potwierdzaj na serwerze testowym,
na WŁASNYCH pokojach, usuwanych także po błędzie.

1. **Parser markdown (MSG-05):** czysty Dart w `rc_core`, tekst → te same typy AST, które dziś powstają z pola `md` (drugiego modelu nie twórz).
   Zakres jak `@rocket.chat/message-parser` 9.1.2: akapity, pogrubienie, kursywa, przekreślenie, kod w linii i blok z językiem, cytaty, spoilery, nagłówki,
   listy, zadania, linki, obrazy, autolinki, e-mail, telefon, wzmianki, kanały, emoji (kody, Unicode, emotikony), duże emoji, znaczniki czasu, kolory,
   KaTeX według opcji, znak ucieczki. Opcje parsera z ustawień serwera. Zgodność: wyślij na serwer zestaw co najmniej 300 tekstów (przypadki z testów
   oryginału i trudne: zagnieżdżenia, niedomknięte znaczniki, polskie znaki, RTL, emoji ZWJ, bardzo długie linie), zapisz pary tekst/`md` jako
   dane testowe i porównuj AST w teście; każdą świadomą różnicę wypisz. Bezpieczeństwo: czas liniowy albo jawny limit, żadnego wykładniczego
   cofania i przepełnienia stosu (test na 100 kB złośliwego wejścia, w tym tysiące `*`, `[`, `>`), nigdy wyjątku. Jedna funkcja, która daje bloki
   wiadomości: `md` z serwera, a gdy go brak, wynik parsera (także dla załączników i wiadomości jeszcze niewysłanej).
2. **Komendy slash (CMP-10):** `commands.list`, `commands.run`, `commands.preview` (pobranie i wybór), uprawnienia i komendy tylko klienta, rozpoznanie
   komendy w tekście pola (także w wątku), nieznana komenda według ustawienia `Message_AllowUnrecognizedSlashCommand`, opis i parametry po kluczach i18n
   serwera, komunikat serwera widoczny tylko dla użytkownika (efemeryczna wiadomość z `notify-user/message`). `CommandsCubit` z podpowiedziami
   (spóźnione odpowiedzi, opóźnienie) i podglądem.
3. **UiKit (UIK-01, UIK-02, UIK-05):** model bloków `section`, `divider`, `context`, `actions`, `image`, `input`, `preview`, `video_conf` i elementów (button,
   static_select, multi_static_select, overflow, datepicker, pola tekstowe, przełączniki) z tolerancją na nieznane typy; tekst `mrkdwn` przez parser z p. 1;
   wysłanie interakcji (`/api/apps/ui.interaction/<appId>`, `triggerId`, odpowiedź, timeout, blokada podwójnego kliknięcia) i zdarzenia odpowiedzi;
   starsze `attachments[].actions` (link, wyślij wiadomość, w oknie albo w polu). Adresy tylko http i https. `UiKitCubit` na wiadomość.
   Jeśli serwer testowy nie ma aplikacji, nie instaluj jej: test na danych z repo Rocket.Chat i wyraźna uwaga w raporcie, czego nie sprawdzono na żywo.

Testy jednostkowe i `live`. `tool/check.sh --live` przechodzi. Raport: `docs/raporty/f6-markdown-komendy.md` z opisem klas dla autora ekranów.
