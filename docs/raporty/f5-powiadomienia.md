# Raport f5-powiadomienia

Zlecenie: NOT-01, NOT-02, NOT-03, SYS-01, SYS-02, SYS-03, SYS-10. Gałąź `pc2/f5-powiadomienia`.
Wynik: **gotowe** w zakresie plików zlecenia. Podłączenie do aplikacji (ekrany, `lib/src/app`,
`lib/src/session`, `main.dart`, l10n) leży poza moim zakresem i opisuję je niżej („Podłączenie”).

## Co zrobione

### Logika (`lib/src/notifications`)

- `notification_decision.dart`: czysta decyzja `decideNotification(NotificationContext)` →
  `NotificationDecision` (brak / baner w aplikacji / systemowe, dźwięk, głośność, zwrócenie
  uwagi, powód pominięcia). Kolejność jak w kliencie webowym 9.1.2 (`useNotifyUser`,
  `useNewMessageNotification`) i serwerowym `shouldNotifyDesktop`: powtórka (to samo
  zdarzenie po ponownym połączeniu) → własna wiadomość → status „zajęty” →
  `disableNotifications` pokoju → poziom pulpitu `nothing` (pokój, potem preferencje) → rozmowa
  widoczna przy aktywnej aplikacji (bez niczego przy `muteFocusedConversations`, inaczej tylko
  dźwięk) → aktywna aplikacja: baner; nieaktywna albo schowana: systemowe (gdy działa
  i jest włączone), inaczej baner. Wątki: rozmowa „widzi” wiadomość, gdy otwarty jest ten
  wątek albo pokój i wiadomość jest też w kanale (`tshow`). Zwracanie uwagi przy wzmiance
  i w rozmowie bezpośredniej, gdy okno nie jest aktywne.
  Dźwięk: `audioNotificationValue` pokoju (`none` wycisza), potem `newMessageNotification`
  z preferencji, domyślnie `chime`; głośność `notificationsSoundVolume × masterVolume`.
- `notification_text.dart`: treść jako czysty tekst (bez markdown, linków RC `<url|tekst>`,
  HTML, kodu; `:shortcode:` → emoji; encje HTML; skrócenie do 300 znaków).
- `notification_center.dart`: `NotificationCenter` dla jednego konta. Słucha
  `NotificationReceived`, pokoi, preferencji i statusu; kolejkuje zdarzenia; pomija
  powtórki (LRU 500); w razie potrzeby uzupełnia wiadomość z REST (`threadId`,
  `showInChannel`, wzmianki; limit 2 s); pokazuje baner (`banners`) albo powiadomienie
  systemowe; jedno powiadomienie na pokój, kolejne je zastępuje (z licznikiem); usuwa je, gdy
  pokój przestaje być nieprzeczytany (także po przeczytaniu na innym urządzeniu), gdy
  znika (wyjście z pokoju) i gdy pokój jest otwarty w aktywnej aplikacji; kliknięcie →
  `openRequests` (pokój / wątek / wiadomość), także po uruchomieniu aplikacji z powiadomienia;
  szybka odpowiedź → `sendReply`; opcje lokalne: powiadomienia systemowe, ukrywanie treści,
  dźwięk; `unread` dla licznika.
- `notification_hub.dart`: jeden na proces. Inicjuje platformę (błąd = brak usługi, bez
  wywrotki), trzyma stan zgody, prosi o nią (w przeglądarce tylko po geście), rozdziela
  kliknięcia i odpowiedzi do kont, przechowuje te, które przyszły przed rejestracją konta.
- `unread_badge.dart`: `UnreadSummary.of(pokoje, preferencje)` jak `useUnread` w webie
  (suma `unread` otwartych, nieukrytych, niearchiwalnych; kropka przy `alert` z
  `unreadAlert`; „999+”), `unreadTitle` („(3) flutchat”), `UnreadBadges` (suma kont).
- `notification_texts.dart`: teksty (polskie domyślne; lista kluczy l10n niżej).

### Adaptery platform (jeden interfejs `NotificationPlatform`, atrapa w testach)

- `local_notifications_platform.dart` (`flutter_local_notifications` 23.2): Linux (D-Bus,
  kategoria `im.received`, dźwięk motywu `message-new-instant`, sprawdzenie demona przy
  starcie; bez demona albo bez sesji D-Bus: „brak usługi” i banery), Windows (AUMID + GUID
  aktywatora, pole odpowiedzi), macOS i iOS (kategoria z polem odpowiedzi, wątek per konto,
  zgoda dopiero na prośbę), Android (kanał „Wiadomości” o wysokiej ważności, grupa per konto,
  akcja odpowiedzi z polem tekstowym; odpowiedzi z tła przez `IsolateNameServer`, a gdy
  aplikacji nie ma — zapis w `SharedPreferences` odbierany przy starcie, ważny 24 h; zgoda
  Android 13+).
- `web_notification_platform.dart`: Notification API przez `dart:js_interop`; `tag` = id
  (zastąpienie), kliknięcie skupia okno; zgoda tylko po geście użytkownika.
- `unavailable_platform.dart`, `notification_platforms.dart` (wybór io / web / stub
  importem warunkowym, żeby kod `dart:isolate` nie trafiał do weba).
- `app_badge*.dart`: licznik na ikonie — Android/iOS (`app_badge_plus`, liczba), macOS
  (dok przez własny kanał, liczba albo „•”), Linux (Unity LauncherEntry przez kanał),
  Windows (nakładka na pasku zadań z `assets/badge/*.ico`, `windows_taskbar`), web (tytuł
  karty).

### Pulpit (`lib/src/desktop`)

- `desktop_shell.dart`: przywracanie położenia i rozmiaru okna (z kontrolą, czy okno jest
  na którymś ekranie), zapis z opóźnieniem, zachowanie rozmiaru sprzed maksymalizacji;
  ikona w zasobniku z liczbą nieprzeczytanych (rysowana z kolorów motywu), podpowiedź,
  menu: Pokaż/Ukryj, Status (Dostępny / Zaraz wracam / Zajęty / Niewidoczny), Zakończ;
  kliknięcie ikony przełącza okno; zamykanie do zasobnika (opcja, domyślnie wyłączona;
  bez zasobnika okno zamyka się zawsze normalnie); zwracanie uwagi.
- `native_ports.dart`: okno i zasobnik przez natywne API `window_manager`/`tray_manager`
  0.7/0.9 (nativeapi; stare API jest przestarzałe), mruganie paska Windows.
- `desktop_channel.dart` + runnery: kanał `flutchat/desktop` (czy jest zasobnik, zwrócenie
  uwagi, licznik Linux/macOS, aktywacja z drugiej kopii).
- `window_placement.dart`, `desktop_settings.dart` (opcje lokalne w `SharedPreferences`),
  `tray_icon_painter.dart`, `desktop_integration*.dart` (`startDesktopShell`).
- Pojedyncza instancja bez nowej biblioteki: Linux przez `GApplication` (druga kopia
  aktywuje pierwszą i kończy się), Windows przez nazwany mutex i komunikat do okna.

### Pliki platform

- `linux/runner/my_application.cc`: kanał pulpitu, wyróżnienie okna (urgency) kasowane przy
  fokusie, LauncherEntry, pojedyncza instancja.
- `windows/runner/{main.cpp,flutter_window.cpp,flutter_window.h}`: pojedyncza instancja.
- `macos/Runner/{MainFlutterWindow.swift,AppDelegate.swift}`: kanał (uwaga, licznik w doku),
  przywrócenie okna po kliknięciu w dok.
- `ios/Runner/AppDelegate.swift`: delegat `UNUserNotificationCenter`, rejestracja wtyczek
  dla izolatu tła.
- `android/app/build.gradle.kts`: `compileSdk = 37`, desugaring (wymóg wtyczki);
  `AndroidManifest.xml`: `POST_NOTIFICATIONS`, odbiornik akcji.
- `pubspec.yaml`: `flutter_local_notifications`, `window_manager`, `tray_manager`,
  `app_badge_plus`, `windows_taskbar` (tylko dozwolone) i zasoby `assets/badge/`.

## Testy

- `flutter test test/notifications test/desktop`: **149 testów, wszystkie przechodzą**
  (tabele decyzji, tekst, centrum z atrapą platformy, licznik, szczegóły per platforma,
  okno i zasobnik z atrapami, rysowanie ikony, kanał, ustawienia).
- `tool/check.sh`: **OK** (format, analyze z `--fatal-infos`, testy wszystkich pakietów).
- `tool/build.sh all`: **linux, web, wasm, apk — OK**.
- Na żywo, Linux, własny Xvfb i własna sesja D-Bus z atrapą usług pulpitu
  (`test/helpers/fake_desktop_bus.py`: demon powiadomień, obserwator zasobnika SNI,
  odbiornik LauncherEntry), prawdziwe konto `carol` na serwerze testowym, `bob` pisze do
  własnej grupy prywatnej (tworzonej i usuwanej przez test):
  - `integration_test/linux_notifications_test.dart` — **2/2 OK**: powiadomienie (czysty
    tekst `bob: pierwsza pogrubiona 👍️`, akcja domyślna), zastąpienie (`replaces_id`),
    kliknięcie (`ActionInvoked` → przejście do pokoju, pokazanie okna), usunięcie po
    przeczytaniu na drugiej sesji carol (`CloseNotification`); okno w zapisanym położeniu,
    ikona zarejestrowana (`RegisterStatusNotifierItem`), podpowiedź „Nieprzeczytane: 3”,
    ikona z pikselami, menu (dbusmenu), licznik LauncherEntry, kliknięcie ikony
    chowa i przywraca okno, zamknięcie z opcją chowa do zasobnika, wyróżnienie okna
    (WM_HINTS urgency).
  - `integration_test/linux_bez_uslug_test.dart` — **OK** zarówno z atrapą bez demona
    i bez zasobnika, jak i w ogóle bez sesji D-Bus: brak wywrotki, „brak usługi”, okno bez
    zasobnika.
  - Pojedyncza instancja (zbudowana aplikacja, tymczasowy HOME): z
    `FLUTCHAT_SINGLE_INSTANCE=1` druga kopia kończy się kodem 0, a pierwsza działa; bez
    zmiennej (build debug) obie działają.
- Web, headless Chrome przez CDP (`integration_test/web_notifications_app.dart` +
  `test/helpers/web_notifications_check.py`) — **10/10 OK**: bez gestu brak prośby
  o zgodę, prośba po kliknięciu, zgoda, dwa powiadomienia z tym samym `tag`, treść i tytuł,
  „(3) flutchat” w tytule karty, kliknięcie otwiera pokój i wątek i aktywuje okno,
  usunięcie zamyka powiadomienie.

Uruchamianie testów na żywo (Linux):

```
Xvfb :93 -screen 0 1600x1000x24 -nolisten tcp &
dbus-run-session -- bash -c '
  python3 test/helpers/fake_desktop_bus.py /tmp/bus.jsonl & sleep 1
  F5_BUS_LOG=/tmp/bus.jsonl RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… \
  env -u WAYLAND_DISPLAY GDK_BACKEND=x11 DISPLAY=:93 \
  flutter test integration_test/linux_notifications_test.dart -d linux'
# bez usług: atrapa z --no-notifications --no-tray albo
# DBUS_SESSION_BUS_ADDRESS=unix:path=/nie/ma, oba z F5_NO_SERVICES=1,
# test integration_test/linux_bez_uslug_test.dart
```

Web: `flutter build web -t integration_test/web_notifications_app.dart -o /tmp/f5-web` i
`python3 test/helpers/web_notifications_check.py /tmp/f5-web`.

### Błędy znalezione na żywo i poprawione (z testami)

- Ikona zasobnika reagowała tylko na pojedyncze kliknięcie, a nativeapi zgłasza drugie
  `Activate` w czasie podwójnego kliknięcia jako podwójne, na GNOME (AppIndicator) zaś
  każde. Na GNOME kliknięcie nic by nie robiło. Teraz oba przełączają okno.
- Okno GTK pokazuje się po pierwszej klatce; położenie ustawione wcześniej mogło przepaść,
  a zdarzenie przesunięcia od systemu zapisałoby (0, 0). `DesktopShell` ponawia przywrócenie
  po pokazaniu okna i do tego czasu nie zapisuje położenia.
- Bez sesji D-Bus wtyczka powiadomień zgłaszała nieobsłużony błąd z tła (subskrypcja
  sygnałów). Na Linuksie start wtyczki działa w strefie z obsługą błędów.
- `getNotificationAppLaunchDetails` nie istnieje w wtyczce na Linuksie — pomijane.
- Wyróżnienie okna: natywny warunek pytał tylko `gtk_window_is_active`, które dla
  schowanego okna może zostać prawdą. Teraz wyróżnia, chyba że okno jest widoczne i aktywne.

## Decyzje

- **`rc_core` bez zmian.** `NotificationReceived` nie ma `tmid`/`tshow`/wzmianek; centrum
  dociąga wiadomość z REST (`RcRestApi.message`) tylko wtedy, gdy może to zmienić decyzję
  (otwarta rozmowa w aktywnej aplikacji, zwrócenie uwagi), z limitem 2 s. Rozszerzenie
  kontraktu o pola z payloadu to osobne zadanie (szybsze i bez zapytania).
- Poziom „tylko wzmianki” nie jest sprawdzany ponownie w kliencie: serwer wysyła zdarzenie
  tylko wtedy, gdy trzeba (zna też podświetlane słowa).
- Otwarta rozmowa w aktywnej aplikacji bez `muteFocusedConversations`: tylko dźwięk, bez
  banera (jak web).
- Powiadomienia systemowe zastępują się **per pokój** (web: per wiadomość) — mniej szumu,
  a usuwanie po przeczytaniu jest jednoznaczne. Banery w aplikacji nie znikają same po
  przeczytaniu, usuwane są tylko systemowe.
- Brak szybkiej odpowiedzi na Linuksie (wtyczka nie obsługuje pola tekstowego).
- Własne dźwięki RC nie są odtwarzane (brak dozwolonej biblioteki audio): w aplikacji
  `SystemSound.alert`, w powiadomieniach dźwięk systemu / motywu; wybór „bez dźwięku”
  i opcja dźwięku są respektowane.
- Licznik na telefonie tylko jako liczba (kropka = 0); Linux LauncherEntry bez kropki;
  dok macOS przez własny kanał (obsługuje „•”); Windows: statyczne nakładki `.ico`.
- Web: tytuł karty przez `SystemChrome.setApplicationSwitcherDescription`; `MaterialApp`
  nadpisuje go przy przebudowie, więc aplikacja powinna podawać `title: unreadTitle(...)`.
- Pojedyncza instancja włączona domyślnie tylko w buildach release (w debug wyłączona, żeby
  uruchomienia deweloperskie i agentów na wspólnej magistrali nie kolidowały);
  `FLUTCHAT_SINGLE_INSTANCE=1/0` wymusza.
- Kontrola położenia okna jest przybliżona: Flutter podaje tylko rozmiary ekranów, nie ich
  położenie (ekrany traktowane jako ułożone poziomo).
- Wylogowanie z `clearNotifications` usuwa tylko powiadomienia pokazane w tej sesji
  aplikacji. Zmiana języka nazwy kanału/kategorii działa od następnego startu.
- Ikony nakładek Windows wygenerowane skryptem (PIL, DejaVu Sans Bold):

```python
# Nakładki paska zadań Windows: czerwone kółko z liczbą 1–9, „9+” i kropka.
import sys
from PIL import Image, ImageDraw, ImageFont
out = sys.argv[1]
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
RED, WHITE = (236, 13, 42, 255), (255, 255, 255, 255)
S = 256
def badge(label):
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if label is None:
        m = S * 0.22
        d.ellipse([m, m, S - m, S - m], fill=RED)
    else:
        d.ellipse([4, 4, S - 4, S - 4], fill=RED)
        size = int(S * (0.62 if len(label) == 1 else 0.48))
        font = ImageFont.truetype(FONT, size)
        d.text((S / 2, S / 2 + S * 0.02), label, font=font, fill=WHITE, anchor='mm')
    return img
for name, label in [('dot', None)] + [(str(i), str(i)) for i in range(1, 10)] + [('9plus', '9+')]:
    badge(label).save(f'{out}/{name}.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48)])
```

## Podłączenie (dla autorów `lib/src/app`, `lib/src/session`, ekranów)

1. `main.dart`, przed `runApp`:
   ```dart
   final hub = NotificationHub(createNotificationPlatform(),
       texts: texts, onActivate: () => shell?.showWindow());
   unawaited(hub.initialize());
   final localSettings = LocalNotificationSettings(prefs);
   final badges = UnreadBadges();
   bindBadge(badges, createBadgePresenter());
   final activity = AppActivityMonitor();
   ```
   Po pierwszej klatce (gdy znany jest motyw): `shell = await startDesktopShell(prefs:,
   settings: localSettings, unread: badges, style: TrayIconStyle(foreground:
   colors.primary, badgeBackground: colors.danger, badgeForeground: colors.onDanger,
   label: typography.caption), texts:, presence:, onStatusSelected: (p) =>
   account.setStatus(p), onQuit: () async { /* zamknięcie kont */ },
   minimumSize: …)`. Zmiana motywu/języka: `shell.update(texts:, style:)`.
2. Po otwarciu konta (sesja):
   ```dart
   final prefs = (account.data as SyncedAccount).preferences;
   final center = NotificationCenter(
     hub: hub, accountKey: session.accountKey, ownUserId: session.userId,
     events: account.realtime.events,
     rooms: account.data.rooms.watchRooms(),
     preferences: prefs.watchPreferences(), status: prefs.watchStatus(),
     sendReply: (rid, text, {threadId}) async =>
         account.data.messages.send(rid, text, threadId: threadId),
     lookupMessage: account.api.message,
     options: localSettings.options, activity: activity,
     drawAttention: () => shell?.drawAttention(), texts: texts);
   center.unread.addListener(() => badges.set(key, center.unread.value));
   ```
   Wylogowanie: `center.close(clearNotifications: true)`, `badges.remove(key)`.
   Po zalogowaniu: `hub.askPermissionIfNeeded()` (Android 13+, iOS, macOS).
3. Ekran rozmowy: `center.setVisibleConversation(VisibleConversation(rid, threadId:,
   timelineVisible:))`, przy wyjściu `null`.
4. Router: słuchać `center.openRequests` (przejście do pokoju / wątku / wiadomości).
5. Banery: `center.banners` → widżet banera (kolory z motywu); dotknięcie
   `center.openBanner(banner)`.
6. Web: przycisk „Włącz powiadomienia” w ustawieniach woła
   `hub.requestPermission(userInitiated: true)` (widoczny, gdy `hub.permission.value ==
   notDetermined`); `MaterialApp(title: unreadTitle(appName, badges.value))`.
7. Ustawienia lokalne (ekran ustawień): `localSettings.setCloseToTray`, `setOptions`
   (systemowe, ukryj treść, dźwięk). „Zamykaj do zasobnika” pokazywać tylko gdy
   `shell?.hasTray == true`.

### Teksty potrzebne w l10n (pl / en)

| klucz (propozycja) | pl | en |
|---|---|---|
| notificationHiddenContent | Nowa wiadomość | New message |
| notificationReply | Odpowiedz | Reply |
| notificationReplyPlaceholder | Napisz odpowiedź… | Write a reply… |
| notificationOpen | Otwórz | Open |
| notificationChannelName | Wiadomości | Messages |
| notificationChannelDescription | Nowe wiadomości i wzmianki | New messages and mentions |
| trayShow | Pokaż | Show |
| trayHide | Ukryj | Hide |
| trayQuit | Zakończ | Quit |
| trayStatus | Status | Status |
| statusOnline / Away / Busy / Offline | Dostępny / Zaraz wracam / Zajęty / Niewidoczny | Online / Away / Busy / Invisible |
| trayUnread(label) | Nieprzeczytane: {label} | Unread: {label} |
| settingsCloseToTray | Zamykaj do zasobnika | Close to tray |
| settingsSystemNotifications | Powiadomienia systemowe | System notifications |
| settingsHideNotificationContent | Ukrywaj treść powiadomień | Hide notification content |
| settingsNotificationSound | Dźwięk powiadomień | Notification sound |
| settingsEnableNotifications | Włącz powiadomienia | Enable notifications |
| notificationsUnavailable | Powiadomienia systemowe niedostępne | System notifications unavailable |

Teksty trafiają do `NotificationTexts(...)` (z `AppLocalizations`).

## Czego nie zrobiono / do sprawdzenia na innych platformach

- **Autostart** (część SYS-10) — nie zrobiony: `launch_at_startup` nie jest na liście
  dozwolonych, a `LaunchAtLogin` z nativeapi nie jest eksportowane przez `window_manager`.
- Podłączenie w aplikacji (ekrany, sesja, l10n) — poza zakresem plików, opis wyżej.
- Kod runnerów **Windows, macOS, iOS** nie był kompilowany (brak narzędzi). Do sprawdzenia:
  Windows — build, powiadomienie z polem odpowiedzi, kliknięcie przy zamkniętej aplikacji
  (aktywator COM, GUID), nakładka na pasku, mruganie, pojedyncza instancja; macOS — build,
  zgoda, odpowiedź, licznik w doku, zasobnik w pasku menu, przywrócenie okna z doku;
  iOS — zgoda, odpowiedź z powiadomienia przy zamkniętej aplikacji (izolat tła), licznik;
  Android — zgoda 13+, odpowiedź z tła (izolat i zapis oczekujących), grupowanie.
- Linux na prawdziwym pulpicie: GNOME wymaga rozszerzenia AppIndicator dla zasobnika (bez
  niego `hasTray == false` i okno zamyka się normalnie); sprawdzone tylko z atrapą.
- Aktywacja pierwszej kopii przez drugą (Linux) sprawdzona tylko pośrednio (druga kopia
  kończy się); pokazanie okna pierwszej kopii nie było weryfikowane osobno.
