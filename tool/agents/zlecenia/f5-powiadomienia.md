# f5-powiadomienia: powiadomienia, zasobnik i licznik na ikonie (NOT-01, NOT-02, NOT-03, SYS-01, SYS-02, SYS-03, SYS-10)

Zakres plików: nowe `lib/src/notifications/**`, `lib/src/desktop/**`, ich testy i nowe pliki w `test/helpers/`; pliki platform
(`android`, `ios`, `macos`, `linux`, `windows`, `web`) i `pubspec.yaml` tylko w części potrzebnej do tych funkcji. Nie ruszaj ekranów, `lib/src/rooms`,
`lib/src/room`, `lib/src/session`, `lib/src/app`, `lib/main.dart`, `lib/l10n`, `packages/rc_ui` (robią je inni; potrzebne napisy pl/en i sposób
podłączenia opisz w raporcie). Zaakceptowane biblioteki, wolno dodać: `flutter_local_notifications`, `window_manager`, `tray_manager`,
`app_badge_plus`, `windows_taskbar`. Żadnych innych. Źródła: `docs/research/02-realtime-ddp.md`, `03-funkcje-i-parytet.md` §3.10,
`04-stos-flutter.md` §2.11, `05-e2ee-rozmowy-push-ci.md`.

1. **Decyzja, czy powiadomić** (czysta logika z testami tabelarycznymi): zdarzenie `NotificationReceived`, otwarty i widoczny pokój, aktywność
   aplikacji, `disableNotifications`, ustawienia pokoju i globalne (`UserPreferences`, `RoomNotificationSettings`), status „zajęty”, własne
   wiadomości, wątki, powtórzone zdarzenie po ponownym połączeniu. Zachowanie jak w kliencie web 9.1.2.
2. **`NotificationCenter`**, jeden na konto: baner w aplikacji (strumień danych dla ekranu) albo powiadomienie systemowe, grupowanie i zastępowanie na
   pokój, usuwanie po przeczytaniu (także na innym urządzeniu), kliknięcie → pokój, wątek i wiadomość (także gdy aplikacja była zamknięta),
   szybka odpowiedź tam, gdzie platforma ją ma, dźwięk z preferencji. Treść wiadomości w powiadomieniu to czysty tekst; opcja ukrycia treści.
3. **Adaptery platform** za jednym interfejsem z atrapą w testach: Linux, Windows, macOS, Android, iOS, web (`Notification` API, prośba o zgodę dopiero
   po działaniu użytkownika). Brak usługi powiadomień (np. Linux bez demona) nie wywraca aplikacji. Zapytanie o zgodę Android 13+, iOS i macOS.
4. **Okno i zasobnik (Linux, Windows, macOS):** ikona ze stanem nieprzeczytanych i menu (status, pokaż/ukryj, wyjdź), zamknięcie do zasobnika
   jako opcja (domyślnie wyłączone; gdy zasobnika nie ma, okno zamyka się normalnie), przywracanie położenia i rozmiaru okna, zwrócenie
   uwagi przy wzmiance, jedna uruchomiona kopia, jeśli da się bez nowej biblioteki.
5. **Licznik:** suma nieprzeczytanych jak w oryginale (wzmianki i rozmowy bezpośrednie liczbą, reszta kropką) → ikona aplikacji, pasek zadań Windows, dock,
   tytuł karty w przeglądarce.

Sprawdź na żywo na Linuksie we własnym Xvfb i własnej sesji D-Bus z prostym demonem powiadomień testowym (np. `dbus-monitor` albo mała atrapa
`org.freedesktop.Notifications`): powiadomienie, zastąpienie, usunięcie i kliknięcie. Web w headless Chrome. `flutter build linux` i `flutter build web`
przechodzą, `flutter build apk --debug`, jeśli jest Android SDK; pozostałych platform nie da się tu zbudować, więc napisz, co wymaga sprawdzenia.
`tool/check.sh` przechodzi. Raport: `docs/raporty/f5-powiadomienia.md` z opisem podłączenia.
