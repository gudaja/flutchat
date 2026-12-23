# Raport f5-powiadomienia-przeglad

Niezależny przegląd powiadomień, zasobnika, licznika i okna (commit scalający 3222b70, `^1...^2`).
Porównanie z Rocket.Chat 9.1.2 (tag 9.1.2: `useNotifyUser`, `useNewMessageNotification`,
`useDesktopNotification`, `openNotifications`, `useUnread`, `useDocumentTitle`, serwerowe
`sendNotificationsOnMessage`, `notifyDesktopUser`, `parseMessageTextPerUser`, parser wiadomości)
i sprawdzenie na żywo (serwer testowy, własny Xvfb, własna sesja D-Bus z atrapą usług pulpitu).

Wynik: **gotowe**. 16 commitów: 14 poprawek błędów, rozszerzenie zdarzenia i testy. Każda
poprawka zachowania ma test, który bez niej nie przechodzi. Wyjątek: wskaźnik okna w runnerze
Linuksa (niżej).

## Znalezione i poprawione

| # | Błąd | Skutek | Poprawka (commit) |
|---|---|---|---|
| 1 | `NotificationReceived` bez `tmid`, typu pokoju i treści; centrum przy **każdym** powiadomieniu pobierało wiadomość z REST (do 2 s opóźnienia) | opóźnione powiadomienia, zbędne zapytania | zdarzenie i parser mają `threadId`, `roomType`, `messageText`, `messageType`, `audioNotificationValue` (a249bf3). Centrum pyta REST tylko o `tshow`, gdy widać oś tego pokoju bez tego wątku, i o wzmiankę, gdy od niej zależy zwrócenie uwagi; wzmiankę rozpoznaje w treści po `ownUsername` (080675d) |
| 2 | rozmowa bezpośrednia spoza listy pokoi nie zwracała uwagi; dźwięk pokoju spoza listy był pomijany | brak mignięcia przy nowym DM | typ pokoju i dźwięk biorą się ze zdarzenia, jak w web (080675d) |
| 3 | wiadomość usunięta przed pokazaniem albo po pokazaniu | jej treść zostawała w powiadomieniu | gdy serwer odpowiada „nie ma”, powiadomienia nie ma; `MessageDeleted`/`MessagesDeleted` zdejmują powiadomienie z tą wiadomością (ddb05ce) |
| 4 | pokój przeczytany na innym urządzeniu w trakcie pobierania wiadomości albo pokazywania (wolny D-Bus), a także odczyt przed zmianą subskrypcji na „nieprzeczytane” | powiadomienie, którego nikt już nie zdejmie | odczyty liczone od chwili przyjścia zdarzenia: koniec nieprzeczytanych albo przesunięcie `ls`, jak `isSeenLater` w web (137a1c0) |
| 5 | wylogowanie (`close(clearNotifications: true)`) w trakcie pokazywania | powiadomienie z treścią zostawało po wylogowaniu | dokończone pokazanie jest od razu zdejmowane (99868c1) |
| 6 | spoilery `\|\|…\|\|` i bloki spoilera | treść ujawniona w powiadomieniu i banerze | zastępuje je znak `░░░` (84cacb0) |
| 7 | NUL w treści | **sprawdzone na żywo**: magistrala D-Bus zrywa połączenie wtyczki i każde kolejne powiadomienie zawodzi (`DBusClosedException`), więc jedna wiadomość wyłączała powiadomienia do restartu | tekst usuwa znaki sterujące C0/C1 i wymuszenia kierunku tekstu (te pozwalają podszyć się pod inny tekst) (519cab1) |
| 8 | Linux: demon z `body-markup` (GNOME, KDE, dunst) interpretuje treść jako znaczniki, a wtyczka ich nie zamienia na encje | tekst `&lt;a href=…&gt;` albo `&lt;img src=…&gt;` po dekodowaniu wstawiał link lub obrazek; samotne `&` psuło treść | platforma zapamiętuje możliwości demona i zamienia `<`, `>`, `&` na encje (e2588fe) |
| 9 | jeden nieudany `show` (np. restart demona) wyłączał powiadomienia systemowe na zawsze i zmieniał zgodę na „niedostępne” | po chwilowym zniknięciu demona już tylko banery | 30 s banerów, potem kolejna próba; zgoda bez zmian (ff5776d) |
| 10 | Zakończ: wyjątek albo zawieszenie `onQuit` | okno się nie zamykało, proces działał | `finally` i limit 5 s (30716c5) |
| 11 | zwykłe zamknięcie okna | koniec procesu przed zapisem położenia na dysk, bez zamknięcia kont | zamknięcie idzie przez `quit()` i czeka na zapis (30716c5) |
| 12 | zamykanie do zasobnika, gdy zasobnik zniknął po starcie (wyłączone AppIndicator) | okno chowało się bez możliwości przywrócenia | dostępność zasobnika sprawdzana przy zamknięciu; bez niego koniec aplikacji (30716c5) |
| 13 | każdy `DesktopChannel` ustawiał własną obsługę tego samego kanału | kanał utworzony później (licznik w doku) odcinał aktywacje od okna | obsługa i strumień aktywacji wspólne dla kanału (439325a) |
| 14 | `toString` `SystemNotification` i `InAppBanner` z tytułem i treścią | treść rozmowy w logach i raportach błędów | opis bez treści (e7d3687) |
| 15 | `NotificationHub.close()` w trakcie `initialize()` | „ValueNotifier used after being disposed”, `show` po zamknięciu | sprawdzenie `_closed` po każdym `await` (1f20b69) |
| 16 | Linux: surowy wskaźnik `self->window` w runnerze | aktywacja z drugiej kopii po zamknięciu okna sięgnęłaby do zwolnionej pamięci | słaby wskaźnik GObject (232b54d). **Bez testu automatycznego**: okna nie da się zamknąć bez końca procesu; sprawdzenie na żywo po zmianie przechodzi |

Punkty 10–12 dotyczą tej samej funkcji zamykania, więc są w jednym commicie (każdy ma osobny test).

### Ustalenia z serwera (na żywo i w źródłach 9.1.2)

- `payload` powiadomienia: `_id`, `rid`, `tmid` (tylko w wątku), `sender`, `type`, `message.msg`
  (surowe; dla `e2e` szyfrogram), `message.t`, `name`, `audioNotificationValue`. Pól `tshow` ani
  `mentions` **nie ma** (również przy odpowiedzi z `tshow: true`). `text` dla wiadomości szyfrowanej
  to „Encrypted message” w języku odbiorcy (`parseMessageTextPerUser`), więc szyfrogram nie trafia
  do powiadomienia. Omnichannel wysyła puste `_id`/`tmid`; parser zamienia je na null.
- Test na żywo: `packages/rc_realtime/test/live_test.dart` („powiadomienie: wątek, typ pokoju
  i treść z serwera”).

## Odrzucone lub tylko opisane (i dlaczego)

- **Licznik: `unreadAlert` subskrypcji** (`all`/`nothing`) — web go uwzględnia przy kropce, a model
  `Subscription` w `rc_core` tego pola nie ma. Model i baza leżą poza zakresem plików. Do osobnego
  zadania.
- **Tytuł karty** — web pokazuje „N unread messages – Site” tylko przy liczbie, a przy „999+” i „•”
  nie pokazuje nic (kropka jest w faviconie). Zostaje `(3) flutchat` / `(•) flutchat`: aplikacja
  nie ma favicony z kropką, więc tytuł ją zastępuje. To świadoma decyzja, a nie błąd.
- **`muteFocusedConversations` wyłączone** — web gra dźwięk, a `useDesktopNotification` i tak nie
  pokazuje powiadomienia dla otwartego pokoju przy fokusie. Obecne „tylko dźwięk” jest zgodne.
  Wątki: nasza decyzja jest dokładniejsza niż web (web patrzy tylko na pokój).
- **Okno na monitorze z ujemnymi współrzędnymi** (monitor po lewej od głównego na Windows/macOS) —
  położenie jest tam odrzucane i okno wyśrodkowane. Dokładne położenia ekranów ma tylko
  `nativeapi` (`DisplayManager`), którego `window_manager` nie eksportuje. Bezpośrednia zależność
  wymaga akceptacji. Obecne zachowanie nie zostawia okna poza ekranem, gubi tylko położenie.
- **Android, odpowiedź z tła** — przejrzane: odbiornik `exported="false"`, `PendingIntent` treści
  niezmienny, zmienny tylko dla akcji z polem odpowiedzi (jawny komponent), reguły R8 dla Gson
  przychodzą z Gson ≥ 2.11, ikona `@mipmap/ic_launcher` jest w manifeście, więc nie wypadnie przy
  zmniejszaniu zasobów. Podwójnego wysłania nie ma: zapis jest zdejmowany przy odczycie (nowy
  test). Odpowiedź starsza niż doba przepada (nowy test). Treść odpowiedzi leży jawnie
  w prywatnym `SharedPreferences` aplikacji do następnego startu; to akceptowalne, bo to własny
  tekst użytkownika w piaskownicy aplikacji. Wąski wyścig, w którym izolat główny ma już wczytane
  ustawienia, a port jeszcze nie jest zarejestrowany (`_takePending` bez `reload()`), opisuję, ale
  nie poprawiam: test wymagałby bezpośredniej zależności od
  `shared_preferences_platform_interface`, a ryzyko jest małe. Kliknięcia i odpowiedzi dla konta,
  które się nie zarejestruje, czekają w pamięci huba do końca procesu. Po ponownym zalogowaniu
  tego samego konta w tym samym procesie odpowiedź zostałaby wysłana.
- **Odpowiedź bez sieci** — `MessageRepository.send` nie rzuca (wiadomość czeka ze stanem
  `pending`/`failed`), więc nie ginie. Bez zmian.
- **Windows: aktywacja z drugiej kopii** pokazuje okno natywnie, ale nie powiadamia Dart (runner
  Windows nie ma kanału `flutchat/desktop`). Etykieta „Pokaż/Ukryj” w menu może być nieaktualna
  do następnej zmiany. Drobne; kodu Windows nie da się tu zbudować.
- **macOS, iOS, Windows** — przejrzane, bez znalezionych błędów kompilacji lub pamięci (delegat
  `UNUserNotificationCenter`, rejestracja wtyczek izolatu tła, `HWND_BROADCAST` z zarejestrowanym
  komunikatem dociera też do ukrytych okien, mutex `Local\…`). Nie kompilowane (brak narzędzi).

## Testy

- `tool/check.sh --live` (z `RC_URL`, `RC_TEST_PASSWORD`): **OK**. Format, analyze i testy
  wszystkich 6 pakietów przechodzą.
- `flutter test test/notifications test/desktop`: **179 testów OK** (wcześniej 149).
- `tool/build.sh all`: **OK** (linux, web, wasm, apk debug).
- Na żywo, Linux, Xvfb i własna sesja D-Bus z `test/helpers/fake_desktop_bus.py`:
  - `integration_test/linux_notifications_test.dart` (prawdziwe konto): **2/2 OK**;
  - `integration_test/linux_bez_uslug_test.dart` bez sesji D-Bus: **OK**;
  - nowe `test/helpers/linux_single_instance_check.sh` (aplikacja
    `integration_test/linux_single_instance_app.dart`, `FLUTCHAT_SINGLE_INSTANCE=1`): **8/8 OK**.
    Okno schowane do zasobnika wraca po uruchomieniu drugiej kopii, druga kopia kończy się kodem 0,
    a aktywacja dociera do Dart. Zamknięcie okna (WM_DELETE_WINDOW) przy ikonie w zasobniku kończy
    proces, woła `onQuit` i zapisuje położenie;
  - NUL w D-Bus: osobna próba z pakietem `dbus` (opisana wyżej).
- `packages/rc_realtime` na żywo: **2/2 OK**.
- **`flutter build apk --release` nie przechodzi** i nie ma to związku z tym przeglądem. Z JDK 25
  Gradle zgłasza brak kompilatora w toolchainie. Z JDK 21
  (`JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64`) wygenerowany `GeneratedPluginRegistrant.java`
  odwołuje się do `IntegrationTestPlugin`. `integration_test` jest zależnością deweloperską od
  commitu `init`, a release jej nie dołącza. Do etapu R8 build nie doszedł, więc R8 sprawdziłem
  tylko na podstawie konfiguracji (wyżej).

Uruchamianie sprawdzenia drugiej kopii:

```
flutter build linux --debug -t integration_test/linux_single_instance_app.dart
test/helpers/linux_single_instance_check.sh 97
```

## Decyzje

- Rozszerzenie zdarzenia w `rc_core` zachowuje zgodność: nowe pola są opcjonalne.
- `NotificationCenter` ma nowy opcjonalny parametr `ownUsername`. **Podłączenie w
  `lib/src/session` powinno go przekazać** (`session.me.username`). Bez niego wzmianka jest
  „nieznana”, a w tle, poza rozmowami bezpośrednimi, centrum dalej pyta REST.
- `IncomingNotification.showInChannel` jest teraz `bool?` (null znaczy „nie wiadomo”).
- Wiadomość, której serwer „nie ma” (odpowiedź bez błędu), traktuję jako usuniętą. Błąd sieci
  albo przekroczenie czasu dają decyzję bez tych danych, jak wcześniej.
- Znak spoilera `░░░` jest neutralny językowo, więc nie trzeba klucza l10n.
- Ponowna próba po błędzie pokazania co 30 s. Gdy połączenie wtyczki jest zerwane na stałe,
  koszt to jedna nieudana próba na 30 s.
- Limit zamykania aplikacji: 5 s na zapis położenia i `onQuit`.

## Czego nie zrobiono

- `unreadAlert` subskrypcji w liczniku (model poza zakresem).
- Dokładne położenia monitorów (wymaga akceptacji zależności `nativeapi`).
- Build release APK (problem narzędzi, opisany wyżej). Kompilacja runnerów macOS, iOS i Windows.
