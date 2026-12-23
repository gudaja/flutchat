# Raport f3-pliki: adresy plików i awatarów, wysyłanie plików, własne emoji serwera (bez wyglądu)

Gałąź `pc2/f3-pliki`. Zmiany tylko w `packages/rc_core`, `packages/rc_rest`, `packages/rc_data`, nowych `lib/src/media/**`,
`lib/src/emoji/**`, `test/media/**`, `test/emoji/**` i nowych plikach w `test/helpers/` (`media_fakes.dart`, `png.dart`). Bez zmian
w `lib/src/room`, `lib/src/rooms`, `lib/src/app`, `lib/l10n`, `packages/rc_ui`, `packages/rc_realtime`. Bez nowych zależności
(także bez `cached_network_image`, `file_picker` i reszty listy: niczego z nich nie potrzeba do logiki).

## Sprawdzone na serwerze (9.1.2, własna grupa, usunięta)

| Co | Wynik |
|---|---|
| `/file-upload/…` bez danych logowania | 403 |
| … z nagłówkami `X-User-Id`/`X-Auth-Token`, z cookie `rc_uid`/`rc_token`, z zapytaniem | 200 (wszystkie trzy) |
| `/avatar/…` przy `Accounts_AvatarBlockUnauthenticatedAccess=true` (tak jest na serwerze testowym) | zdjęcie tylko z cookie albo zapytaniem; z samymi nagłówkami SVG z inicjałem |
| awatar bez zdjęcia bez `format` | `image/svg+xml` z inicjałem (także dla nieistniejącego użytkownika) |
| awatar bez zdjęcia **z `format=png`** | PNG z inicjałem, nie do odróżnienia od zdjęcia, dlatego klient **nie wysyła `format=png`** |
| awatar pokoju z `size`/`format` | serwer zwraca zapisany obraz (200×200 JPEG) bez zmian; `size` działa tylko dla obrazu zastępczego |
| `rooms.media` | `{file:{_id,url}}`, nagłówek `Date` (czas serwera); nazwa UTF-8 w `filename` zachowana |
| obraz 1200×900 | miniatura 480×360 pod `image_url`, `image_dimensions` = wymiary miniatury, `image_preview` JPEG 32×24 |
| obraz 64×48 | bez miniatury, `image_url` = oryginał |
| `rooms.mediaConfirm` z `tmid` | odpowiedź w wątku; `description` przy obrazie trafia do `image_alt`, przy pliku do `description` |
| `chat.syncMessages type=UPDATED` | zawiera też odpowiedzi w wątkach (z `file._id`), więc nadaje się do sprawdzania niepewnego potwierdzenia |
| SVG z czarnej listy, także wysłany jako `application/octet-stream` | 400 `error-invalid-file-type` (serwer bierze typ z rozszerzenia, gdy podany to octet-stream) |
| `emoji-custom.list?updatedSince=` | `update` z `$gt`, `remove` to pełne dokumenty kosza z `_deletedAt`; na serwerze brak emoji |
| `/emoji-custom/<nieistniejące>.png` | 200 z obrazem zastępczym SVG |

Z kodu serwera i klientów (9.1.2, mobile `develop`): ścieżki plików w wiadomościach są zapisywane **bez** podkatalogu serwera
(`FileUpload.getPath` → `/file-upload/…`), klient web dokleja podkatalog, a przy `CDN_PREFIX` także host CDN; `CDN_PREFIX_ALL`
dotyczy tylko JS/CSS. `rooms.mediaConfirm` przyjmuje `msg`, `description`, `tmid`, `fileName` (i kilka innych), **nie przyjmuje
`tshow`**. Własne emoji serwera **wygrywa** z Unicode przy tym samym kodzie w obu oryginalnych klientach (web nadpisuje wpis
`emoji.list`, mobile najpierw pyta o własne), a serwer pozwala nadać nazwę równą kodowi Unicode. Obrazek emoji:
`/emoji-custom/<encodeURIComponent(nazwa)>.<rozszerzenie>?etag=…`, alias używa nazwy emoji docelowego. Walidacja w kliencie web:
pusty plik odrzucany, limit `> -1` (czyli `-1` bez limitu, `0` odrzuca wszystko), lista typów po przecinkach z `typ/*`,
pusta albo `*` bez ograniczeń, czarna lista pierwsza.

## Co zrobione

### `rc_core` (kontrakty i modele)
- `RcCancelToken` (`src/cancellation.dart`) i `RcCancelledException extends RcNetworkException` (podtyp istniejącego, więc
  wyczerpujące `switch` po `RcException`, np. w `lib/src/app/failures.dart`, dalej się kompilują).
- `src/models/media.dart`: `UploadedFile` (z `serverTime`), `CustomEmoji` (JSON w obie strony), `CustomEmojiChanges`,
  `FileUploadRules.fromSettings(...).check(...)` → `UploadRejection?` (`disabled`, `disabledInDirect`, `empty`, `tooLarge`,
  `typeNotAllowed`), `effectiveMimeType` i `mimeTypeForFileName` (typ jak na serwerze).
- `src/contracts/media.dart`: `RcMediaClient` (pobieranie z zaufanych hostów) i `MediaResponse`; `EmojiRepository` (własne
  emoji i ostatnio używane; osobny kontrakt, bo `AccountRepository` implementuje atrapa w `test/room/`, której nie wolno mi ruszać).
- `RcRestApi`, osobny blok na końcu: `uploadMedia`, `confirmMedia`, `customEmojis`.
- Zdarzenia `CustomEmojiChanged(CustomEmoji?)` i `CustomEmojiDeleted(id, name)` na końcu `realtime.dart`.

### `rc_rest`
- `RcHttp.send` przyjmuje ciało nie-JSON (`data`, wywoływane przy każdej próbie) i `onSendProgress`; przerwanie przez
  `CancelToken` w trakcie wymiany to `RcCancelledException`; nowe `RcHttp.checked` (sprawdzenie odpowiedzi jak w `call`);
  `parseHttpDate` jest publiczne.
- `DioRestApi`, blok na końcu: `uploadMedia` (multipart strumieniem z `MultipartFile.fromStream`, bez wczytywania pliku do
  pamięci; po 429 czyta plik od nowa), `confirmMedia` (bez ponawiania po błędzie sieci; po 429 tak, bo serwer niczego nie
  wykonał), `customEmojis`. Ścieżki `rooms.media/<rid>` i `rooms.mediaConfirm/<rid>/<fileId>` jako osobne segmenty.
- `src/media.dart`:
  - `ServerMediaUrls`: adresy **bez tokenu** (`userAvatar`, `roomAvatar` z rozmiarem zaokrąglonym w górę do progów i `etag`,
    `file` z podkatalogiem, bez dublowania go i przez CDN, `customEmoji`), `isTrusted` (schemat, host i port serwera albo CDN),
    `withCredentials` (adres z tokenem dla przeglądarki), `cacheKey` (adres bez `rc_uid`/`rc_token`).
  - `DioMediaClient implements RcMediaClient`: poza web cookie `rc_uid`/`rc_token`, na web token w zapytaniu; tylko dla zaufanych
    hostów; przekierowania (do 5) obsługuje sam i dla każdego celu decyduje od nowa; błędy bez adresu z zapytaniem.
  - `contentDispositionFileName` (z `filename*` UTF-8, bez ścieżek).
- Stare funkcje `userAvatarUrl`/`roomAvatarUrl`/`protectedFileUrl` zostały (nikt ich nie używa w aplikacji; nowy kod ich nie
  potrzebuje). Można je usunąć przy scalaniu.

### `rc_data`
- Własne emoji w tabeli `server_cache` (bez nowej wersji schematu): `kind = emoji` (klucz `_id`), `emoji-sync` (czas serwera),
  `emoji-recent` (lista kodów). Rozszerzenie `CustomEmojiStore` na `LocalStore` w osobnym pliku (`LocalStore` dostał tylko
  getter `isWiped`).
- `CustomEmojiSync`: wczytanie z bazy, po każdym `connected` pobranie zmian od zapamiętanego czasu minus 1 ms (pierwsze pobranie
  zastępuje listę), zdarzenia nakładane od razu i potem i tak uzupełniane z serwera, odświeżenia po kolei (wywołania w trakcie
  czekają na jedno kolejne).
- `SyncedAccount implements EmojiRepository`: start/stop/wipe/close obejmują emoji; `wipe` czyści także ostatnio używane.

### `lib/src/media` i `lib/src/emoji`
Opis klas dla autora ekranu w następnym rozdziale.

## Klasy dla autora ekranu

**Złożenie (do zrobienia w `lib/src/session`, poza moim zakresem):** obok `Account` utworzyć
`AccountMedia(session:, api: account.api, settings: () => data.settings)`, zamykać `close()` razem z kontem, po wylogowaniu
wywołać `wipe()` (a dla konta, które nie jest otwarte, `wipeMediaCache(accountKey)`). `EmojiCatalogCubit(data as EmojiRepository,
imageUrl: media.urls.customEmoji)`: `SyncedAccount` implementuje `EmojiRepository`. Do `Account` warto dodać pola `media` i `emoji`.

- **`AccountMedia`** (`account_media.dart`): `userAvatar(username, size:, devicePixelRatio:, etag:)` i `roomAvatar(rid, …)` dają
  `ImageProvider` do `RcAvatar.image`; `attachmentImage(link)` dla `image_url`; `customEmoji(emoji)`; pola `urls`
  (`ServerMediaUrls`), `client` (`RcMediaClient`, do pobierania), `loader`, `uploads` (`UploadManager`).
- **`ServerImage`** (`server_image.dart`): `ImageProvider` z kluczem „konto + adres bez tokenu”. Awatar bez zdjęcia kończy się
  błędem **`AvatarPhotoMissing`**, który `RcAvatar` już obsługuje (`errorBuilder` rysuje inicjał), więc w `rc_ui` nic nie trzeba
  zmieniać. SVG w załączniku → `UnsupportedImageFormat` (do narysowania np. przez `flutter_svg`, jeśli zechcemy).
- **`MediaLoader`** (`media_loader.dart`): `load(url, kind:, onProgress:, cancel:)` z pamięcią podręczną; jednoczesne żądania
  dzielą jedno pobranie; limit 64 MB (`MediaTooLarge`).
- **`MediaCache`** (`media_cache.dart`): `openMediaCache(accountKey)` → na dysku osobny katalog konta (Linux `$XDG_CACHE_HOME`
  albo `~/.cache/flutchat/media`, Windows `%LOCALAPPDATA%`, Android/iOS/macOS katalog tymczasowy aplikacji), limit 200 MB,
  usuwanie najdawniej używanych; na web `MemoryMediaCache` (resztę robi pamięć przeglądarki). Plik zawiera klucz, więc
  kolizja skrótu nie podmieni obrazu. „Brak zdjęcia” też jest zapamiętany (po zmianie zdjęcia zmienia się `etag`, czyli klucz).
- **`AttachmentImage.of(attachment)`** (`image_preview.dart`): `link`, `size` (wymiary obrazka pod `image_url`), `preview`
  i `previewImage` (`MemoryImage` z `image_preview` do rozmycia), `placeholderSize(maxWidth:, maxHeight:)` (miejsce przed
  pobraniem, bez powiększania); `fitImageSize`, `decodeImagePreview`.
- **Pobieranie** (`download.dart`): `downloadToFile(client, url, path, onProgress:, cancel:)` (przez `<path>.part`, przerwanie
  i błąd nie zostawiają plików), `downloadTo(client, url, sink, …)`. Na web: link z `media.urls.withCredentials(url, session)`
  (tak robi oryginał; token trafia wtedy do historii przeglądarki).
- **`UploadManager`** (`upload_manager.dart`, jeden na konto) i **`UploadsCubit(manager, rid, threadId:, direct:)`**
  (`uploads_cubit.dart`, na ekran pokoju albo wątku). Stan cubitu to lista `UploadTask` (`fileName`, `size`, `mimeType`,
  `phase`, `sent`/`total`, `progress` (0–1 albo `null`), `error`, `rejection`, `message`, `canRetry`, `canCancel`). Metody: `add(sources, text:, description:)`
  (tekst i opis dostaje pierwszy plik), `retry`, `cancel`, `dismiss`, `dismissFinished`. Etapy `UploadPhase`: `queued`,
  `uploading`, `confirming`, `uncertain`, `failed`, `cancelled`, `done`, `rejected`. Zamknięcie cubitu nie przerywa wysyłek;
  w pokoju pliki idą po kolei, różne pokoje równolegle. Gotowa wiadomość przychodzi na oś zwykłą drogą (zdarzenie albo
  synchronizacja).
- **`MediaSource`**, `BytesMediaSource`, `fileMediaSource(path)` (poza web) i interfejs **`MediaPicker`** (`pick`, `paste`)
  w `media_source.dart`/`file_media_source.dart`. Implementacji wyboru, schowka i upuszczania nie ma (zlecenie: bez podłączania
  do ekranu; wymagałaby `file_picker`/`pasteboard`/`desktop_drop`).
- **`EmojiCatalog`** (`emoji_catalog.dart`): `resolve(code)` → `UnicodeEmojiGlyph(char)` albo `CustomEmojiGlyph(emoji, url)`
  (własne emoji ma pierwszeństwo; alias działa), `charOf`, `codeOf(char)`, `search(query, limit:)` (dokładny → początek →
  słowo po `_` → środek; w grupie najpierw ostatnio używane, potem własne, potem Unicode), `recent`, `customGlyphs`,
  `withUsed(code)` (najwyżej 30). **`EmojiCatalogCubit`**: stan to `EmojiCatalog`, `markUsed(code)` zapisuje ostatnio używane
  w bazie konta, `refresh()`.

### Napisy potrzebne w `lib/l10n` (pl / en)
- `uploadRejectedDisabled`: „Wysyłanie plików jest wyłączone na serwerze.” / „File uploads are disabled on this server.”
- `uploadRejectedDirect`: „W rozmowach bezpośrednich nie można wysyłać plików.” / „Files can't be sent in direct messages.”
- `uploadRejectedEmpty`: „Plik {name} jest pusty.” / „{name} is empty.”
- `uploadRejectedTooLarge(name, max)`: „Plik {name} jest większy niż {max}.” / „{name} is larger than {max}.”
- `uploadRejectedType(name)`: „Serwer nie przyjmuje plików tego typu ({name}).” / „The server doesn't accept this file type ({name}).”
- `uploadQueued` „Czeka…” / „Waiting…”; `uploadProgress(percent)` „Wysyłanie… {percent}%” / „Uploading… {percent}%”;
  `uploadConfirming` „Tworzenie wiadomości…” / „Creating message…”; `uploadUncertain` „Nie wiadomo, czy plik został wysłany.
  Ponów, aby sprawdzić.” / „Not sure the file was sent. Retry to check.”; `uploadFailed` „Nie udało się wysłać pliku.” /
  „Couldn't send the file.”; `uploadCancelled` „Wysyłanie przerwane” / „Upload cancelled”.
- Akcje: `uploadRetry` „Ponów” / „Retry”, `uploadCancel` „Przerwij” / „Cancel”, `uploadDismiss` „Usuń z listy” / „Dismiss”.
- Pobieranie: `downloadProgress(percent)` „Pobieranie… {percent}%” / „Downloading… {percent}%”, `downloadDone(name)` „Zapisano
  {name}” / „Saved {name}”, `downloadFailed` „Nie udało się pobrać pliku.” / „Couldn't download the file.”
- Dostępność: `a11yImageAttachment(alt)` „Obraz: {alt}” / „Image: {alt}”, `a11yCustomEmoji(code)` „Emoji {code}” / „Emoji {code}”.
- Wybór emoji: `emojiRecent` „Ostatnio używane” / „Recently used”, `emojiCustom` „Własne serwera” / „Custom”,
  `emojiSearchEmpty` „Brak pasujących emoji” / „No matching emoji”.

## Testy

| Plik | Testów | Co sprawdza |
|---|---|---|
| `packages/rc_core/test/media_test.dart` | 6 | zasady wysyłki (kolejność odmów, `image/*`, octet-stream, `-1`/`0`, `*`), typy MIME, `CustomEmoji` JSON, token przerwania |
| `packages/rc_rest/test/media_test.dart` | 23 | adresy awatarów (bez `format=png`, progi rozmiaru), plików (podkatalog, bez dublowania, CDN), emoji; zaufane hosty; klucz bez tokenu; cookie poza web, zapytanie na web, obcy host bez tokenu, przekierowanie do obcego i z powrotem, pętla przekierowań, 403/404/503 bez tokenu w komunikacie, przerwanie; `Content-Disposition`; multipart, postęp, czas serwera, ponowienie po 429 z ponownym odczytem, odmowa typu, przerwanie wysyłki; pola `mediaConfirm` i brak ponawiania po błędzie sieci; `emoji-custom.list` |
| `packages/rc_data/test/custom_emoji_test.dart` | 6 | pełne, potem przyrostowe pobranie (kursor −1 ms), zapamiętane bez sieci, zdarzenia (także bez `_id`), łączenie odświeżeń, błąd, wylogowanie, ostatnio używane po ponownym otwarciu |
| `test/media/upload_manager_test.dart` | 15 | odmowy przed wysłaniem, postęp i etapy, kolejka w pokoju i równoległość pokoi, przerwanie i ponowienie, niepewne potwierdzenie (wiadomość jest → bez drugiego potwierdzenia; nie ma → sprawdzenie i drugie potwierdzenie), web bez czasu serwera, odmowa potwierdzenia, `UploadsCubit` (ponowne wejście do pokoju, wątek, DM) |
| `test/media/media_cache_test.dart` | 6 | zapis/odczyt, brak zdjęcia, osobne konta i czyszczenie, kolizja skrótu i uszkodzony plik, limit z usuwaniem najdawniej używanych, katalog XDG |
| `test/media/media_loader_test.dart` | 11 | SVG awatara → `AvatarPhotoMissing` (zapamiętane), pamięć i `etag`, błędy niezapamiętane, wspólne pobranie, limit i postęp, równość `ServerImage`, rysowanie i `errorBuilder` w widżecie, `AccountMedia`, pobieranie do strumienia i pliku z przerwaniem |
| `test/media/image_preview_test.dart` | 4 | podgląd z fixture `att-image`, base64 w różnych postaciach, miejsce na obraz |
| `test/emoji/emoji_catalog_test.dart` | 8 | kod ↔ znak, pierwszeństwo własnych, alias, wyszukiwanie, ostatnio używane, cubit (zmiany na żywo, zapis, użycie przed wczytaniem) |
| `packages/rc_rest/test/media_live_test.dart` | 6 (live) | obraz 1200×900 z miniaturą 480×360 i opisem, oryginał z cookie i z zapytaniem, zmiany pokoju od czasu serwera; mały obraz w wątku i plik tekstowy; odmowa SVG; bez tokenu 403, obcy serwer HTTP (też przez przekierowanie) nie dostaje cookie ani tokenu; zdjęcie awatara pokoju tylko z danymi logowania, brak zdjęcia jako SVG; `emoji-custom.list` |
| `test/media/live_test.dart` | 1 (live) | `UploadManager` na prawdziwym serwerze: zerwane potwierdzenie daje dokładnie jedną wiadomość; miniatura przez `AccountMedia` drugi raz z dysku, pliki pamięci bez tokenu; awatar bez zdjęcia; `wipe` czyści katalog |

Testy, które bez zmiany nie przechodziły, złapały dwa moje błędy po drodze: `/` w id zakodowany jako `%2F` w ścieżce
`rooms.media` oraz `cacheKey` zostawiający token, gdy w adresie nie było innych parametrów; i jeden w pamięci dyskowej
(podwójne liczenie rozmiaru przy pierwszym zapisie).

Zmienione istniejące pliki testów (bez osłabiania): `rc_rest/test/support/fake_adapter.dart` dekoduje JSON tylko dla ciała
JSON (multipart zapisuje jako bajty); `rc_data/test/support/fake_server.dart` i `rc_data/test/live_test.dart` dostały nowe
metody kontraktu. Zapytania o emoji w atrapie serwera mają własny dziennik (`emojiCalls`) i nie wywołują `during`, bo inaczej
zmieniałyby przebieg istniejących testów synchronizacji wiadomości (dokładna lista wywołań, ziarna testu losowego).

Wyniki: `tool/check.sh` **OK**; `tool/check.sh --live` (z `RC_URL=http://127.0.0.1:3000` i `RC_TEST_PASSWORD`) **OK**.

## Decyzje

1. **Bez `format=png` w adresie awatara.** Tylko wtedy brak zdjęcia da się rozpoznać (SVG). Flutter dekoduje PNG/JPEG/GIF/WebP
   zdjęć bez konwersji. Rozmiar zapytania zaokrąglam w górę do progów (32…512), żeby nie mnożyć wpisów pamięci.
2. **Cookie zamiast nagłówków poza web**, dla plików i awatarów: jedna droga, działa też przy
   `Accounts_AvatarBlockUnauthenticatedAccess`. Na web zapytanie (jak oryginał), bo nagłówki wymuszają preflight odrzucany 403.
3. **Przekierowania obsługuję sam** (dart:io `HttpClient` przenosi nagłówki na nowy adres). Na web robi to przeglądarka; nasz
   token jest w zapytaniu pierwotnego adresu i nie przechodzi do celu.
4. **Pamięć podręczna własna (pliki), nie `cached_network_image`:** potrzebna kontrola przekierowań, rozpoznanie SVG awatara
   i katalog osobny dla konta z czyszczeniem; bez nowych zależności i bez `path_provider` (katalog według zmiennych systemu,
   na urządzeniach mobilnych katalog tymczasowy aplikacji; `cacheRoot` pozwala podać inny).
5. **Niepewne potwierdzenie:** szukam wiadomości z plikiem w `chat.syncMessages` od czasu serwera z odpowiedzi `rooms.media`
   (nagłówek `Date`, minus 2 s); gdy go nie ma (web), od najstarszej z ostatnich 50 wiadomości pokoju. Brak wiadomości zostawia
   stan niepewny do decyzji użytkownika (serwer mógł jeszcze przetwarzać), a ponowienie najpierw sprawdza jeszcze raz.
   Odmowa potwierdzenia (4xx) i ponowienie nieudanej wysyłki wysyłają plik od nowa (nowy plik tymczasowy).
6. **Potwierdzenia nie da się przerwać**; przerwanie przesyłania zostawia na serwerze plik tymczasowy, który serwer sam usuwa
   po 24 h.
7. **Własne emoji w `server_cache`** (bez wersji 3 schematu, żeby nie kolidować z f3-watki). Kursor to największy
   `_updatedAt`/`_deletedAt` z odpowiedzi, zapytanie o 1 ms wcześniej (serwer porównuje ostro).
8. **Ostatnio używane emoji w bazie konta** (czyszczone przy wylogowaniu), najwyżej 30.
9. `tshow` przy wysyłce pliku w wątku nie jest możliwy w 9.1 (`rooms.mediaConfirm` go odrzuca), więc go nie ma.
10. `ServerMediaUrls` bierze `CDN_PREFIX` z chwili utworzenia `AccountMedia`; zmiana wchodzi przy kolejnym otwarciu konta.

## Czego nie zrobiono

- ~~Zdarzenia emoji na żywo~~: zrobione po przeglądzie (niżej).
- Złożenie w `lib/src/session` (`AccountMedia`, `EmojiCatalogCubit`, czyszczenie po wylogowaniu) i ekrany: poza zakresem,
  opis wyżej.
- Implementacje `MediaPicker` (wybór, schowek, upuszczanie) i rysowanie SVG: wymagają zależności z listy, poza zakresem logiki.
- Serwera w podkatalogu i z `CDN_PREFIX` nie da się sprawdzić na serwerze testowym (zmiana ustawień globalnych zabroniona);
  zachowanie według kodu serwera i klienta web, sprawdzone testami jednostkowymi.
- Na urządzeniach z Androidem/iOS/macOS nie sprawdzałem, czy `Directory.systemTemp` to katalog aplikacji (według dokumentacji
  Fluttera tak); w razie wątpliwości złożenie może podać `cacheRoot` z `path_provider`.
- **Istniejący błąd synchronizacji (nie mój, nie poprawiałem):** test losowy `rc_data/test/random_sync_test.dart` uruchomiony
  na kodzie sprzed moich zmian dla ziaren 201–1400 nie przechodzi dla ziaren **1248 i 1378** („po uzupełnieniu baza równa
  serwerowi”: lokalnie zostają wiadomości usunięte na serwerze). Ziarna 1–200 (te w repozytorium) przechodzą. Wiadomości i
  `sync_engine.dart` należą do f3-watki i fali 2, więc tylko to zgłaszam.

## Poprawki po przeglądzie

- `rc_realtime` subskrybuje `updateEmojiCustom` i `deleteEmojiCustom` (`stream-notify-logged`) i zamienia je na
  `CustomEmojiChanged` (pierwsze zdarzenie dodania bez `_id` daje `null`) i `CustomEmojiDeleted`; testy na ramkach z
  `test/fixtures/ddp/stream-notify-logged.json`.
- `ServerMediaUrls`: `CDN_PREFIX` po `http` przy serwerze po `https` jest pomijany (dane logowania nie idą otwartym tekstem).
- `contentDispositionFileName` nigdy nie rzuca (`filename*` w `ISO-8859-1`, złe UTF-8) i daje nazwę bezpieczną na każdym
  systemie (`safeFileName`: bez znaków sterujących i kierunku tekstu, `<>:"/\|?*` → `_`, bez końcowych kropek i spacji,
  nazwy zarezerwowane Windows z `_`).
- `effectiveMimeType` traktuje typ bez podtypu albo ze spacją jak brak typu (wcześniej `MediaType.parse` rzucał
  `FormatException` i zadanie wisiało w `uploading`).
- `DiskMediaCache`: `wipe` czeka na zapisy w toku; katalog konta ma prawa 0700, nie może być dowiązaniem, a katalog
  dostępny dla innych jest tworzony od nowa. Format pliku `FCM2` z czasem pobrania (stare pliki to brak w pamięci).
- `MediaLoader`: awatar i emoji bez `etag` w adresie są ważne godzinę (`unversionedMaxAge`), potem pobierane od nowa
  (bez sieci zostaje stara wersja); za duży plik jest porzucany bez doczytywania; `close()` przerywa pobrania.
  `AccountMedia.close/wipe` zamyka loader i klienta (`force`), a `ServerImage` usuwa z `ImageCache` obraz zakończony błędem.
- `saveStreamToFile` otwiera plik przed czytaniem strumienia: zła ścieżka to od razu `FileSystemException`.
- `UploadManager`: stan „niepewny” przetrwa przerwanie ponowienia (bez drugiego przesłania pliku); niepewne jest każde
  potwierdzenie bez wyraźnej odmowy 4xx (także 5xx i nieczytelna odpowiedź 2xx); bez czasu serwera początek szukania jest
  liczony przed potwierdzeniem; przekroczenie `maxSearchPages` zostawia stan niepewny; postęp po wysyłaniu od nowa
  (429) się nie zatrzymuje; zakończone i odrzucone zadania nie trzymają `MediaSource`.
- `UploadsCubit.add`: tekst i opis dostaje pierwszy plik przyjęty przez zasady serwera.
- `CustomEmojiSync`: wylogowanie w trakcie wczytywania nie przywraca emoji; po `forget`/`close` bez nowych zapytań i bez
  zapisów; anulowany `watch` nie zostawia słuchacza; po przerwie dłuższej niż 25 dni (kosz serwera trzyma usunięcia
  30 dni) pełne pobranie listy; czas ostatniego pobrania w `server_cache` (`emoji-sync`/`checked`).
- `EmojiCatalog`: znak, którego pierwszy kod zajmuje własne emoji, ma kod kolejny (`resolve(glyph.code) == glyph`,
  `codeOf`); wyszukiwanie buduje adresy tylko dla pasujących, `recent` i `customGlyphs` liczone raz.
