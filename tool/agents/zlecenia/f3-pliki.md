# f3-pliki: adresy plików i awatarów, wysyłanie plików, własne emoji serwera (bez wyglądu)

Zakres plików: `packages/rc_core/**`, `packages/rc_rest/**`, `packages/rc_data/**` (tylko to, czego wymaga ten zakres), nowe `lib/src/media/**` i
`lib/src/emoji/**`, `test/media/**`, `test/emoji/**`, atrapy w `test/helpers/**`. Nie ruszaj `lib/src/room/**`, `lib/src/rooms/**`,
`lib/src/app/**`, `lib/l10n/**`, `packages/rc_ui/**`: robią je równolegle inni (potrzebne napisy wypisz w raporcie). Równolegle zadanie
f3-watki dopisuje do `RcRestApi` metody wątków: dopisuj własne w osobnym, opisanym komentarzem bloku na końcu interfejsu i klasy. Bez
nowych zależności; na liście zaakceptowanych są m.in. `cached_network_image`, `file_picker`, `desktop_drop`, `pasteboard`, `flutter_svg`.
Źródło: `docs/research/01-rest-i-logowanie.md` §8 i §10, `docs/research/03-funkcje-i-parytet.md` (MED, CMP-03, RL-12).

## 1. Adresy i pobieranie (RL-12, MED-02, MED-06)
- Budowanie adresów awatara (użytkownik, pokój, `etag`, rozmiar w pikselach urządzenia, `format=png`) i pliku (`/file-upload/…`, adres
  względny i pełny, serwer w podkatalogu, `CDN_PREFIX`). Token wolno wysłać tylko do hosta tego serwera (i jego CDN); obcy adres nigdy go
  nie dostaje, także po przekierowaniu. Na web `rc_uid`/`rc_token` w zapytaniu, poza web nagłówki albo cookie, jeśli działa: sprawdź na
  serwerze, także przy `Accounts_AvatarBlockUnauthenticatedAccess` według opisu w research. Token nie trafia do logów, komunikatów błędów ani
  do klucza pamięci podręcznej.
- `ImageProvider` dla awatara i załącznika z pamięcią na dysku (klucz bez tokenu, z `etag`), osobną dla konta i czyszczoną przy wylogowaniu.
  Awatar bez zdjęcia przychodzi z serwera jako SVG z inicjałem: rozpoznaj go i zgłoś „brak zdjęcia”, wtedy `RcAvatar` rysuje własny inicjał.
- Dekodowanie `image_preview` i wymiary miejsca na obraz przed pobraniem. Pobranie pliku do wskazanego miejsca z postępem i anulowaniem.

## 2. Wysyłanie plików (MED-01), logika
`rooms.media` + `rooms.mediaConfirm`: postęp, anulowanie, opis, `tmid`, walidacja typu i rozmiaru przed wysłaniem (`FileUpload_Enabled`,
`FileUpload_MaxFileSize`, `FileUpload_MediaTypeWhiteList`, `FileUpload_MediaTypeBlackList`, `FileUpload_Enabled_Direct`). Plik podawany strumieniem i
rozmiarem, bez wczytywania całego do pamięci poza web. Ponowne `mediaConfirm` tworzy drugą wiadomość: po niepewnym wyniku sprawdź historię,
zanim ponowisz. `UploadsCubit` na pokój: kolejka, stany, ponów, anuluj; ponowne wejście do pokoju nie gubi trwających wysyłek. Źródło
pliku (wybór, upuszczenie, schowek) za własnym interfejsem, bez podłączania do ekranu.

## 3. Własne emoji serwera (CMP-03 część danych)
`emoji-custom.list` z przyrostowym odświeżaniem po połączeniu i zdarzeniami `updateEmojiCustom`/`deleteEmojiCustom`, jeśli
`rc_realtime` je już dostarcza (jeśli nie, opisz brak). Zapamiętane w bazie konta (kolejna wersja schematu tylko, jeśli tabela `server_cache` nie
wystarczy). Jeden `EmojiCatalog` dla aplikacji: kod → znak z `package:rc_core/emoji.dart` albo adres obrazu serwera, znak → kod, wyszukiwanie po
kodzie, ostatnio używane. Własne emoji serwera ma pierwszeństwo przy tym samym kodzie, jeśli tak robi oryginał: sprawdź.

Testy jednostkowe i tag `live` (własne pokoje, sprzątane; małe pliki wygenerowane w teście, w tym obraz z miniaturą i plik tekstowy, oraz
próba pobrania bez tokenu i z obcym hostem). `tool/check.sh --live` przechodzi. Raport: `docs/raporty/f3-pliki.md` z opisem klas dla autora ekranu.
