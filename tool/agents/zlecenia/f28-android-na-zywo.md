# f28-android-na-zywo: pierwsza próba aplikacji na Androidzie (emulator)

Aplikacja na Androida dotąd tylko się budowała (`tool/build.sh apk apk-release`), nikt jej nie uruchomił. Cel: wersja release działa na emulatorze tak samo jak na Linuksie, a błędy są poprawione.

Serwery: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych), `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`), `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`, korzysta z niego też inny agent). Z emulatora: `10.0.2.2` albo `adb reverse`.
Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj ani nie usuwaj. Konta i pokoje, które utworzysz, na koniec usuń.
Emulator: istniejący AVD w `~/.android/avd` należy do użytkownika, nie uruchamiaj go i nie zmieniaj. Załóż własny (`avdmanager create avd`, obraz `system-images;android-34;google_apis`, który już jest) z własnym `ANDROID_AVD_HOME` w swoim katalogu tymczasowym, uruchom bez okna (`-no-window -no-audio -no-boot-anim -gpu swiftshader_indirect`, własny port, własny port serwera adb: `ANDROID_ADB_SERVER_PORT`).
Nie instaluj pakietów SDK i nie akceptuj licencji. Na koniec zamknij swój emulator po PID i usuń swój AVD. Komputer bywa mocno obciążony: czekaj na stan ekranu, nie na zegar.

1. **Narzędzie** `test/helpers/android_live_session.sh`: AVD, start, instalacja APK (release x86_64), zrzut ekranu, drzewo (`uiautomator dump`), dotyk, tekst, przycisk wstecz, obrót, log aplikacji, sprzątanie. Krótki opis użycia w nagłówku.
2. **Ścieżka podstawowa w release (R8)**: adres serwera (także `http://`: jeśli Android go blokuje, zrób jak oryginalny klient mobilny i opisz), logowanie, dwa konta, lista pokoi, rozmowa, wysłanie i odebranie, edycja, reakcja, wątek, cytat, szukanie, preferencje, motyw, wylogowanie. Sesja zostaje po zabiciu procesu (`flutter_secure_storage`).
3. **Natywne**: przycisk i gest wstecz (szuflada, panel, wątek, okno, dopiero potem wyjście), klawiatura ekranowa nie zasłania pola, obrót i podział ekranu bez utraty szkicu, wycięcia i pasek systemowy (edge-to-edge), duży tekst systemowy, ciemny motyw systemu, język systemu, wybór pliku, nagranie głosu z prośbą o zgodę i z odmową, obraz, dźwięk i wideo, zapis i otwarcie pliku,
   powiadomienie lokalne ze zgodą (Android 13+) i kliknięciem do pokoju, link `rocketchat://` przy zimnym starcie i z tła, E2EE (`webcrypto`), lokalne archiwum i szukanie (SQLite z FTS5 na Androidzie).
4. **Tło**: przejście w tło i powrót po minucie i po dłuższym uśpieniu (`dumpsys deviceidle`), zerwana sieć (`svc wifi`/`svc data` na emulatorze), powrót z odświeżeniem wiadomości i statusu, brak podwójnych powiadomień.
5. **Rozmiar i start**: rozmiar APK według części (co zajmuje najwięcej), czas zimnego startu, pamięć po otwarciu kilku pokoi. Bez poprawek na siłę: wnioski do raportu.
6. **Manifest**: tylko potrzebne uprawnienia (przy każdym powód), kopia zapasowa systemu (`allowBackup`) nie może wynosić sesji, kluczy E2EE ani bazy, eksportowane komponenty, nazwa i ikona.

Zakres plików: `android/**`, `test/helpers/android_live_session.sh`, a poprawki błędów Androida w `lib/src/**` i `packages/**` jako małe, miejscowe zmiany. Równolegle inni pracują nad archiwum (`packages/rc_data/lib/src/archive*.dart`, `device_history_*`, `lib/src/media`) oraz motywami, szukaniem i dostępnością (`packages/rc_ui`, `lib/src/local_search`): tam zmiany tylko konieczne i opisane.
Bez nowych zależności: jeśli bez biblioteki się nie da (`image_picker`, `open_filex`, push), opisz to. Każdy błąd: test, który bez poprawki nie przechodzi (jeśli da się go napisać bez emulatora), najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` oraz `tool/build.sh apk apk-release` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów. Zrzutów ani katalogów `failures/` nie zapisuj w repozytorium.
Raport: `docs/raporty/f28-android-na-zywo.md`: tabela funkcji z wynikiem na emulatorze, poprawione błędy, rozmiar, start i pamięć, co można odhaczyć, czego nie da się sprawdzić bez telefonu.
