# f15-wiele-serwerow: kilka kont i serwerów naraz (KS-06)

Teraz aplikacja otwiera jedno konto (`lib/src/session/**`, `lib/src/app/{app,account_services,router,routes}.dart`, `lib/src/rooms/rooms_shell.dart`). Ma obsługiwać kilka naraz,
także dwa konta na tym samym serwerze. Wzór wyglądu i zachowania: pasek serwerów klienta Rocket.Chat na komputer (publiczne repo `RocketChat/Rocket.Chat.Electron`) i przełącznik
w aplikacji mobilnej (`RocketChat/Rocket.Chat.ReactNative`).

1. **Konta:** każde ma własną bazę, tokeny, klucze E2EE, połączenie i kolejkę wysyłki; nic nie przechodzi między nimi. Dodanie, przełączenie, wylogowanie jednego (pozostałe działają dalej),
   wygaśnięcie tokenu jednego, niedostępny serwer jednego. Start: ostatnio używane konto od razu, reszta w tle. Istniejące, zapisane dziś konto nie może wymagać ponownego logowania.
2. **Interfejs:** na komputerze i w sieci pasek serwerów z logo albo literami, liczbą wzmianek i znakiem nieprzeczytanych, od drugiego konta w górę; na telefonie i wąskim oknie lista pod nazwą serwera.
   Kolejność przeciągana, skróty Ctrl+1…9, menu z wylogowaniem. Przełączenie wraca do ostatnio otwartego pokoju i zachowuje wpisany tekst. Bez „mignięcia” danych poprzedniego konta.
3. **Powiadomienia i pulpit:** wspólny licznik w zasobniku i na ikonie; powiadomienie mówi, z którego jest serwera, i otwiera właściwe konto i pokój; auto-away i status osobno dla każdego konta;
   wyciszenie serwera.
4. **Linki:** link systemowy i adres web trafiają do konta z właściwego serwera, a nieznany serwer proponuje dodanie konta zamiast zastępowania obecnego. Adresy web muszą wskazywać konto,
   ale dotychczasowe adresy przy jednym koncie działają bez zmian. Okno zgody (`lib/src/links/**`) zostaje obowiązkowe.
5. **THM-04:** motyw wybrany dla serwera (`docs/design/wyglad-i-motywy.md`, WYG-24).
6. **Reszta NAP-15:** miejsca, które czytają `session.me` (`NotificationCenter.ownUsername`, `message_meta`, `content_body.myUsername`, `room_page`, `composer_bar`), mają iść za `Account.me`,
   żeby zmiana własnej nazwy działała bez ponownego uruchomienia.
7. **Oszczędność:** konta w tle nie trzymają zbędnych obserwacji pokoi ani obrazów w pamięci; zmierz pamięć i ruch dla trzech kont.

Przed kodem napisz w raporcie krótki projekt (kto jest właścicielem kont, co jest wspólne, co zmienia się w trasach) i wybierz najprostszy, który to spełnia.
Sprawdź w działającej aplikacji (Linux i web) na trzech serwerach: `http://127.0.0.1:3000` (własne konta i pokoje, bez zmiany ustawień), `http://127.0.0.1:3100` (E2EE, dane
w `~/flutchat-agents/serwer-e2e/.env`), `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`; równolegle używa go zadanie o aplikacjach). Zmienne czytaj, nie wypisuj.
Szczególnie: wylogowanie i przełączanie w trakcie wysyłki pliku, nagrywania, rozmowy wideo i synchronizacji; dwa konta z tym samym pokojem; utrata sieci jednego serwera; restart; 320 px, tekst 200%, klawiatura.

Na serwerze 3200 sprawdź też **KS-16** (usunięcie własnego konta przy włączonym `Accounts_AllowDeleteOwnAccount`, przywróć potem ustawienie) i **NAP-04** w profilu (`Accounts_CustomFields` z `label`
i ograniczeniami, też przywróć).

Zakres plików: `lib/src/{session,app,server,links,notifications,desktop,profile,settings,storage}/**`, `lib/main.dart`, `lib/src/rooms/rooms_shell.dart`, ich testy, `lib/l10n/app_*.arb`, `packages/rc_ui` tylko
nowy komponent paska serwerów; gdzie indziej najmniejsze zmiany. Równolegle inni pracują nad: polem wiadomości i szkicami, listą pokoi, osią rozmowy i załącznikami, `uikit`, `video_conf`, zespołami.
Bez nowych zależności. Zmiana zachowania ma test, który bez niej nie przechodzi; goldeny paska w 5 motywach, komputer i dotyk. `tool/check.sh --live` i `--golden` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f15-wiele-serwerow.md`: projekt, co zrobione, tabela co potwierdzono na żywo i na jakiej platformie, czego nie; pomiary; KS-16 i NAP-04.
