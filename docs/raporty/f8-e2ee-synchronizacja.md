# f8-e2ee-synchronizacja: szyfrowanie w synchronizacji, bazie i koncie

Pakiet `rc_e2ee` (f6) jest podłączony tak, że pokój szyfrowany działa w `rc_data` jak zwykły:
wiadomości są odszyfrowywane przed zapisem, szyfrogram zostaje w bazie do ponowienia, wysyłka
i edycja idą tylko zaszyfrowane, pliki przechodzą przez istniejącą kolejkę wysyłek i ładowanie
mediów, a konto aplikacji składa klienta E2EE z kluczami w systemowym magazynie haseł. Ekranów
nie ruszałem; ten raport opisuje, jak je podłączyć.

## Wyniki

| Sprawdzenie | Wynik |
|---|---|
| `tool/check.sh` (format, analyze z infami, testy 7 pakietów) | OK |
| `tool/check.sh --live` z serwerem testowym (`RC_URL`…) i serwerem E2EE (`RC_E2E_*`, `RC_E2E_NODE`) | OK, w tym `rc_e2ee` web interop |
| flutchat (bez live) | 1373 OK |
| rc_data (bez live) | 397 OK (w tym 200 ziaren losowych) |
| rc_core / rc_rest / rc_realtime | 151 / 265 / 84 OK |
| rc_data `live_e2e_test.dart` (5 scenariuszy) | OK |
| flutchat `test/e2ee/live_e2e_test.dart` | OK |
| `RC_SEEDS=1-3000` testów losowych | 2999 OK, ziarno 2908 pada **tak samo na kodzie sprzed zmian** (sprawdzone na `rc_data` z `a9f7c9e`): lokalna wiadomość, której serwer nie ma. Nie ma związku z E2EE, zostawiam bez zmian |

Pomiar zwykłych pokoi (`packages/rc_data/test/plain_perf_test.dart`, 3 przebiegi przed
zmianami i po nich):

| | przed | po |
|---|---|---|
| polecenia bazy: historia 1000 wiadomości (strony po 100) | 109 | 109 (test pilnuje tej liczby) |
| polecenia bazy: 1000 zdarzeń na żywo | 8000 | 8000 (test pilnuje tej liczby) |
| zapis 1000 wiadomości przez `LocalStore` (mediana) | 13–14 ms | 13 ms |
| odczyt i rozkodowanie osi 1000 wiadomości (mediana) | 5–6 ms | 6 ms |

Lista bez wiadomości szyfrowanych przechodzi przez `E2eMessages.process` bez pracy: wraca ta
sama lista, bez kopiowania i bez zapytań.

## Co zrobione

### rc_core, rc_realtime, rc_rest
- `Message`: `e2eContent` (szyfrogram `content`), `e2e` (`E2eMessageState`, stan po
  odszyfrowaniu), `sendBlock` (`E2eSendBlockReason`). `e2e` i `sendBlock` są tylko lokalne:
  nie da się ich wczytać z JSON-a serwera. Do tego `needsDecryption` i `isUndecryptable`.
  `Attachment`: `e2eContent`, `encryption`, `hashes`.
- `Room.e2eKeyId`, `Room.usersWaitingForE2eKeys`; `Subscription.e2eKey`, `e2eSuggestedKey`,
  `oldRoomKeys`, `suggestedOldRoomKeys`, w postaci z serwera.
- `RoomFile.e2eContent`, `encryption`, `hashes`, `isEncrypted`, `decrypted(metadata)`.
- `RcE2eBlockedException(reason)` (kod `e2e-send-blocked`).
- `E2eKeyRequested(rid, keyId)` z DDP (`<uid>/e2ekeyRequest`), `RcE2eRealtime.requestE2eKey`
  (`stream-notify-room-users` `<rid>/e2ekeyRequest`), które bez połączenia nic nie robi.
- `DioRestApi.messageTransform` przetwarza każdą wiadomość zwracaną przez klienta: historię,
  zmiany, wątki, przypięte, z gwiazdką, wzmianki, wyszukiwanie, pojedynczą wiadomość i wyniki
  wysyłki. `DioRestApi.fileTransform` robi to samo z plikami pokoju.

### rc_data
- `MessageCipher` to szew do klienta E2EE. `E2eClientCipher` opakowuje `E2eClient`.
  `NoMessageCipher` jest domyślny, gdy konto nie ma E2EE: szyfrowane zostają nieodszyfrowane
  (`notReady`) i nie wychodzi z nich żadna jawna treść.
- `E2eMessages`: odszyfrowanie przed zapisem, pamięć ostatnich 2000 odszyfrowanych treści
  (klucz to id i szyfrogram, więc reakcja nie odszyfrowuje drugi raz), cytaty
  (`attachQuotes`) tylko przy linku `?msg=`, czyszczenie `urls`/`md`/`blocks`, `lastMessage`
  listy pokoi bez cytatów.
- `E2eSync`: po starcie przekazuje klientowi pola E2EE pokoi i subskrypcji zapisane w bazie.
  Prośby o klucz z połączenia przekazuje do klienta. Po kluczu, po starcie E2EE i po zmianie
  szyfrowania pokoju odszyfrowuje ponownie wiersze `waitingForKey`/`notReady`/`unknownKey`,
  także `lastMessage`. Ponowienie zmienia tylko treść i stan E2EE wiersza (warunek na
  `json`+`delivery`), więc wiadomość nie zmienia miejsca na osi. Potem budzi kolejkę wysyłki.
- Baza w wersji 3: kolumny `messages.e2e`, `messages.send_block`, `rooms.last_message_e2e`
  i częściowy indeks `messages_e2e (e2e, rid) WHERE e2e IS NOT NULL`. Migracja zachowuje
  dane, usuwa znaczniki `subscriptions`/`rooms` (pełne pobranie uzupełni pola E2EE)
  i oznacza szyfrogramy zapisane przez starszą wersję jako `notReady`, żeby ponowienie po
  starcie je odszyfrowało. Test `z 2 do 3` sprawdza to na bazie z danymi.
- Wysyłka (`SyncedMessageRepository`): zamiar szyfrowania jest zapisywany przy dodaniu do
  kolejki. Decyzję podejmuje się w chwili wysłania, także po restarcie. Wynik `Blocked` daje
  stan `waiting` + `sendBlock` (przejściowe: `unknownRoom`, `notReady`, `waitingForKey`) albo
  `failed` + `sendBlock` (`encryptionDisabled`, `filesDisabled`). `Plain` przy zamiarze
  szyfrowania bez zgody daje `failed` + `encryptionDisabled`. Gdy czekają starsze wiadomości,
  nowa przejmuje ich blokadę, więc kolejność zostaje. Wątek i „wyślij też na kanał” idą
  w szyfrowanej wysyłce. Ponowienie po błędzie sieci i kolejka bez sieci (F-08) działają
  jak dotąd.
- Edycja: szyfrowana z plikami oryginału, bez cytatów. Wiadomości nieodszyfrowanej,
  zablokowanej albo w pokoju, który porzucił szyfrowanie bez zgody, nie da się edytować:
  rzuca `RcE2eBlockedException`.
- `SyncedAccount(e2ee:)`, `messageTransform`, `allowPlaintext(rid)`, `whenDecrypted()`.
  `wipe()` usuwa klucze (`forgetKeys`) i pamięć odszyfrowanych treści.

### Aplikacja (`lib/`)
- `lib/src/e2ee/secure_e2e_key_store.dart`: klucze konta w `flutter_secure_storage` pod
  `flutchat.e2e.<accountKey>`. Bez Secret Service są tylko w pamięci (jak sesje).
- `lib/src/e2ee/e2ee_cubit.dart`: `E2eeCubit` / `E2eeStatus` / `E2eeFailure` dla ekranów.
- `lib/src/e2ee/e2ee_files.dart`: `UploadEncryption` + `E2eUploadEncryption`,
  `attachmentSecret`, `roomFileSecret`, `e2eRoomFiles`.
- `lib/src/session/open_account.dart`: składa `E2eClient` (magazyn konta, ustawienia,
  `requestE2eKey` z DDP), `E2eClientCipher` → `SyncedAccount(e2ee:)` i ustawia
  `messageTransform`/`fileTransform`. E2EE startuje po odczycie ustawień z bazy (restart bez
  sieci) i po każdym pobraniu ustawień, tylko z `E2E_Enable`. Odrzucony token wywołuje
  `client.stop()`, który usuwa klucze. Spóźnione 401 po zamknięciu konta niczego nie usuwa.
  Zamknięcie konta wywołuje `dispose`.
- `Account.e2ee` (leniwie, null bez E2EE), zamykane razem z kontem.
- Media (najmniejsze zmiany): `UploadManager(encryption:)`, `MediaLoader.loadDecrypted`,
  `ServerImage(encrypted:)`, `AccountMedia.encryptedAttachmentImage`,
  `downloadDecryptedToFile`.
- `NotificationCenter`: wiadomość `e2e` pokazuje treść odszyfrowaną przez istniejące
  `lookupMessage` (klient REST z transformacją), tylko gdy podgląd treści jest włączony.

## Klasy i stany dla autora ekranów

### Wiadomość (`Message`)

| `e2e` | znaczenie | co pokazać |
|---|---|---|
| `null` | wiadomość zwykła | jak dotąd |
| `encrypted` | odszyfrowana (`text`, `attachments`, `files` jawne) | treść; opcjonalnie kłódka |
| `waitingForKey` | pokój ma klucz, ja go jeszcze nie dostałem | „Czekam na klucz…”; zmieni się samo |
| `notReady` | E2EE nie wystartowało (hasło, brak sieci) | „Szyfrowanie nie jest gotowe”; zmieni się samo |
| `unknownKey` | klucz, którego nie mam (np. sprzed rotacji) | „Wiadomość zaszyfrowana nieznanym kluczem” |
| `corrupted` | uszkodzona albo zła treść | „Nie udało się odszyfrować” |
| `unsupported` | nieznany algorytm | „Nieobsługiwany sposób szyfrowania” |

`isUndecryptable` jest prawdziwe dla stanów od `waitingForKey` do `unsupported`: `text` jest
wtedy pusty, a szyfrogram zostaje w `e2eContent`. Stany od `waitingForKey` do `unknownKey`
(`E2eMessageState.retryable`) odświeżają się same, bez skoku osi.

### Wysyłka (`Message.delivery` + `Message.sendBlock`)

| delivery | sendBlock | znaczenie | akcja |
|---|---|---|---|
| `waiting` | `notReady` / `waitingForKey` / `unknownRoom` | czeka na klucze, wyjdzie sama | brak; opis powodu |
| `failed` | `encryptionDisabled` | pokój przestał być szyfrowany, a wiadomość była pisana jako szyfrowana | „Wyślij bez szyfrowania” → `account.e2ee!.allowPlaintext(rid)` (wysyła czekające wiadomości pokoju i pozwala na jawną edycję); „Usuń” jak dla błędu |
| `failed` | `filesDisabled` | serwer nie pozwala szyfrować plików | tylko „Usuń” |
| `failed` / `waiting` | `null` | jak dotąd (sieć, serwer) | jak dotąd |

`retry(id)` dalej działa. Przy blokadzie decyzję podejmuje się od nowa, więc bez zgody
wiadomość nie wyjdzie jawnie. `edit` może rzucić `RcE2eBlockedException` z `reason`
(ten sam zestaw powodów).

### Konto (`account.e2ee` → `E2eeCubit`, stan `E2eeStatus`)

| `state` (`E2eState`) | ekran |
|---|---|
| `notStarted`, `loadingKeys` | nic albo wskaźnik w ustawieniach |
| `disabled` | serwer bez E2EE albo przeglądarka bez secure context: ukryć opcje E2EE |
| `savePassword` | baner „Zapisz hasło E2E”: pokaż `passwordToSave`, potem `confirmPasswordSaved()`; szyfrowanie już działa |
| `enterPassword` | baner/okno „Podaj hasło E2E” → `enterPassword(p)`; `failure == wrongPassword` → „Złe hasło” |
| `ready` | w ustawieniach: „Zmień hasło E2E” (`changePassword`) i „Resetuj klucze E2E” (`resetKeys`) |
| `error` | „Nie udało się uruchomić szyfrowania” + „Spróbuj ponownie” (`retry()`) |

`busy` oznacza trwającą operację. `failure`: `wrongPassword`, `invalidPassword` (pusta albo
z „ą”), `twoFactorRequired` (+ `twoFactor` z wyzwaniem: zapytaj o kod i wywołaj
`resetKeys(twoFactor: …)`), `network`, `notAllowed`. `watchRoom(rid)` daje stan klucza
pokoju (`E2eRoomState`): `waitingKeys` → „Czekam na klucz od innych członków”.

### Pliki
- Wysyłka: bez zmian w ekranie (`UploadsCubit.add`). W pokoju szyfrowanym na serwer idzie
  szyfrogram, nazwa jest skrótem, a tekst i opis są tylko w szyfrogramie. Pokój bez klucza:
  `UploadPhase.failed` z `error` `RcE2eBlockedException` (powód jak wyżej), a „Ponów” po
  otrzymaniu klucza wysyła zaszyfrowany plik.
- Obraz w wiadomości: gdy `attachment.encryption != null`, użyj
  `account.media.encryptedAttachmentImage(attachment)` zamiast `attachmentImage(link)`.
  Błąd `E2eFileIntegrityException` trafia do `errorBuilder` i oznacza „plik uszkodzony
  albo podmieniony”.
- Pobranie: `downloadDecryptedToFile(media.client, url, path, secret)` z
  `secret = await attachmentSecret(attachment)` (albo `roomFileSecret(file)` z listy plików)
  i `path` z `safeFileName(nazwa)` z `rc_rest`. Plik pojawia się dopiero po sprawdzeniu
  skrótu, strumieniowo, bez trzymania całości w pamięci. Na web pobieranie przez
  przeglądarkę nie odszyfruje pliku: trzeba pobrać bajty (`loadDecrypted`) i zapisać je
  z pamięci (limit `MediaLoader.maxBytes`).
- Lista plików pokoju (`api.roomFiles`): w pokoju szyfrowanym `name` i `type` pochodzą
  z odszyfrowanych metadanych, a `isEncrypted` jest prawdziwe. Bez klucza zostaje skrót
  nazwy.
- Audio i wideo z pokoju szyfrowanego: odtwarzacz musi dostać odszyfrowany plik
  (`downloadDecryptedToFile` do pliku tymczasowego), bo adres na serwerze to szyfrogram.

### Powiadomienia
Przy składaniu `NotificationCenter` podaj `lookupMessage: account.api.message`. Klient REST
konta odszyfrowuje, więc powiadomienie o wiadomości `e2e` pokaże treść, gdy
`NotificationOptions.hideContent` jest wyłączone. Bez klucza zostaje tekst serwera
(„Encrypted message”).

## Napisy do dodania (pl / en)

| klucz (propozycja) | pl | en |
|---|---|---|
| e2eWaitingForKey | Czekam na klucz szyfrowania… | Waiting for the encryption key… |
| e2eNotReady | Szyfrowanie end-to-end nie jest gotowe | End-to-end encryption is not ready |
| e2eUnknownKey | Wiadomość zaszyfrowana kluczem, którego nie masz | Message encrypted with a key you don't have |
| e2eCorrupted | Nie udało się odszyfrować wiadomości | Couldn't decrypt the message |
| e2eUnsupported | Nieobsługiwany sposób szyfrowania | Unsupported encryption |
| e2eBlockedWaiting | Wyślę po otrzymaniu klucza szyfrowania | Will send once the encryption key arrives |
| e2eBlockedDisabled | Pokój nie jest już szyfrowany. Wysłać bez szyfrowania? | This room is no longer encrypted. Send unencrypted? |
| e2eSendUnencrypted | Wyślij bez szyfrowania | Send unencrypted |
| e2eFilesDisabled | Serwer nie pozwala wysyłać plików w pokojach szyfrowanych | The server doesn't allow files in encrypted rooms |
| e2eSavePasswordTitle | Zapisz hasło szyfrowania | Save your encryption password |
| e2eSavePasswordBody | To hasło będzie potrzebne na innych urządzeniach. Zapisz je w bezpiecznym miejscu. | You'll need this password on other devices. Keep it somewhere safe. |
| e2eSavedPassword | Zapisałem hasło | I saved my password |
| e2eEnterPasswordTitle | Podaj hasło szyfrowania | Enter your encryption password |
| e2eEnterPasswordBody | Wiadomości szyfrowane będą czytelne po podaniu hasła E2E. | Enter your E2E password to read encrypted messages. |
| e2eWrongPassword | Złe hasło | Wrong password |
| e2eInvalidPassword | Hasło nie może być puste ani zawierać polskich znaków | Password can't be empty or contain non-Latin characters |
| e2eChangePassword | Zmień hasło szyfrowania | Change encryption password |
| e2eResetKeys | Resetuj klucze szyfrowania | Reset encryption keys |
| e2eResetKeysWarning | Wiadomości zaszyfrowane starymi kluczami staną się nieczytelne. | Messages encrypted with your old keys will become unreadable. |
| e2eStartFailed | Nie udało się uruchomić szyfrowania | Couldn't start encryption |
| e2eRoomWaitingKeys | Czekam na klucz pokoju od innych członków | Waiting for the room key from other members |
| e2eFileCorrupted | Plik jest uszkodzony albo został podmieniony | The file is corrupted or was tampered with |
| e2eEncryptedRoom | Pokój szyfrowany end-to-end | End-to-end encrypted room |

## Decyzje

- **rc_data zależy od rc_e2ee.** To pakiet z workspace, nie nowa zależność zewnętrzna.
  Typy E2EE z rc_e2ee przechodzą przez szew `MessageCipher` w `lib/src/e2ee/cipher.dart`
  pakietu rc_data, a rc_core zna tylko modele i kontrakty (`RcE2eRealtime`,
  `MessagesTransform`, `RoomFilesTransform`). Aplikacja zależy od rc_e2ee bezpośrednio
  (`pubspec.yaml`).
- **Blokada wysyłki to `waiting`/`failed` + `sendBlock`, bez nowego `DeliveryStatus`.**
  Nowa wartość psuła wyczerpujący `switch` w `lib/src/room/text/message_texts.dart`
  (zakazany plik). Ekrany bez zmian pokazują blokadę jak czekanie albo błąd, a z `sendBlock`
  pokażą powód.
- **Transformacja w `DioRestApi`** zamiast dekorowania każdej listy w repozytoriach: jedno
  miejsce obejmuje też listy, których synchronizacja nie zapisuje.
- **Decyzja „szyfrować czy nie” zapada w chwili wysłania**, a zamiar z chwili napisania
  blokuje wysyłkę jawną. Dzięki temu po restarcie i po zmianie szyfrowania pokoju jawna treść
  nie wyjdzie bez `allowPlaintext`. Zmiana `encrypted` pokoju budzi kolejkę
  (`E2eMessages.encryptionChanges`).
- **Migracja czyści znaczniki `rooms`/`subscriptions`**, bo zapisane wcześniej pokoje nie
  mają pól E2EE, i oznacza stare szyfrogramy jako `notReady`.
- **Częściowy indeks `messages_e2e`** obejmuje tylko wiersze szyfrowane, więc zwykłe pokoje
  nie płacą za jego utrzymanie.
- **Pamięć odszyfrowanych treści w RAM.** Podgląd bez cytatów (`lastMessage`) nie trafia do
  pamięci podręcznej, inaczej zastąpiłby pełną wiadomość (wykryte testem).
- **`FakeServer` w testach rc_data** ustawia teraz `room.lastMessage`, jak prawdziwy
  serwer, żeby dało się testować podgląd na liście pokoi.
- **Pliki w aplikacji.** Załącznik szyfrowany buduje `encryptedFileAttachment`, kopia
  `fileAttachment` z rc_e2ee, który nie jest eksportowany, a rc_e2ee jest poza zakresem
  zadania. Bez tego kolejka nie mogłaby rozdzielić przesłania i potwierdzenia, a stan
  niepewnego potwierdzenia musi zostać.
- **Serwer z E2EE wyłączonym w trakcie pracy:** klient działa do końca sesji, bo `start`
  nie zatrzymuje już działającego. W pokoju szyfrowanym, gdy klient jest wyłączony, wysyłka
  jest blokowana (`notReady`), a nie wysyłana jawnie.
- **Odrzucony token usuwa klucze E2EE, ale nie bazę.** Tak jak dotąd sesja po odrzuceniu
  tokenu zostawia dane konta. Klucze znikają, żeby ktoś z dostępem do urządzenia nie
  odszyfrował nowych wiadomości.
- **Logi:** `E2eClient` loguje tylko w trybie debug i tylko komunikaty techniczne pakietu.
  Wyjątki są logowane typem (`runtimeType`), bez treści.

## Ryzyko F-09: jawna treść w lokalnej bazie

Odszyfrowany tekst, załączniki i nazwy plików trafiają do bazy konta (SQLite, na web
IndexedDB/OPFS) jako zwykły JSON. Dzięki temu oś, wyszukiwanie lokalne i podgląd działają
bez ponownego odszyfrowania, ale:
- kto ma dostęp do plików aplikacji (kopia zapasowa, zrootowany telefon, wspólne konto na
  komputerze), czyta historię pokoi szyfrowanych bez klucza i bez hasła E2E;
- po odrzuceniu tokenu baza zostaje (klucze nie). Treść znika dopiero po wylogowaniu
  (`wipe`);
- w bazie nie ma klucza prywatnego, hasła E2E ani kluczy pokoi. Są tylko w systemowym
  magazynie haseł albo w pamięci.

Możliwe złagodzenia na później: szyfrowanie bazy (SQLCipher, nowa zależność), trzymanie
w bazie tylko szyfrogramu i pamięć odszyfrowanych treści wyłącznie w RAM (kosztem czasu
otwarcia pokoju) albo czyszczenie bazy przy odrzuceniu tokenu.

## Testy dodane

- rc_core `test/e2e_fields_test.dart`; rc_realtime `test/e2e_events_test.dart`; rc_rest
  `test/message_transform_test.dart` (wiadomości i pliki pokoju).
- rc_data `test/e2ee_sync_test.dart` (atrapa szyfrowania `FakeCipher`): historia, brak klucza,
  potem klucz bez skoku osi, restart z kolejką i ponowienie po starcie, wątek, kanał, okno
  skoku, edycja i usunięcie, reakcja przy `notReady`, nowy klucz po edycji, `lastMessage`,
  przypięta, cytaty, listy przez transformację, prośba o klucz, kolejność pokój/subskrypcja,
  wysyłka bez jawnej treści w żadnym wywołaniu serwera, blokada i odblokowanie, zmiana
  szyfrowania w kolejce, `allowPlaintext`, błąd sieci przy wysyłce, edycja zaszyfrowana
  i blokowana, wylogowanie, konto bez klienta E2EE.
- rc_data `test/plain_perf_test.dart`: liczba poleceń bazy i pomiar 1000 wiadomości.
- rc_data `test/drift/rc_data/migration_test.dart`: `z 2 do 3` z danymi.
- rc_data `test/live_e2e_test.dart` (`live-e2e`): dwa konta przez całe `SyncedAccount`
  w obie strony (wątek, kanał, edycja, listy REST), nowy członek, rotacja, zerwanie sieci
  z wiadomością w kolejce, restart z bazą na dysku (kolejka czeka na E2EE), wylogowanie.
  Pośrednik TCP (`LiveProxy` + `Traffic`) zapisuje cały ruch REST i DDP (HTTP bez
  kompresji, ramki WebSocket bez maski). Żaden zapis nie zawiera jawnej treści, a wiadomość
  kontrolna w zwykłym pokoju potwierdza, że zapis widzi treść.
- flutchat `test/e2ee/*`: magazyn kluczy; składanie konta (bez `E2E_Enable` żadnych zapytań
  `e2e.*`, start po ustawieniach i po restarcie bez sieci, wylogowanie i odrzucony token
  usuwają klucze, spóźnione 401 nie usuwa); kolejka plików szyfrowanych; obraz i pobranie
  po sprawdzeniu skrótu (na dysku podręcznym szyfrogram); `live_e2e_test.dart` (konto
  z `openAccount`, plik przez kolejkę, odczyt, lista plików, REST). `notification_center_test`:
  treść szyfrowana zgodnie z podglądem.

Uruchomienie testów na żywo (wartości z plików serwerów, nie wypisywać):
```sh
set -a; . <plik .env serwera E2EE>; set +a
RC_E2E_URL=$ROOT_URL RC_E2E_ADMIN_USER=$RC_ADMIN_USER RC_E2E_ADMIN_PASSWORD=$RC_ADMIN_PASSWORD \
  dart test --tags live-e2e              # w packages/rc_data
  flutter test --tags live-e2e test/e2ee  # w katalogu głównym
```

## Czego nie zrobiono

- Ekranów, napisów w `lib/l10n` i podłączenia `NotificationCenter` w `lib/src/app` (zakres
  innych zadań). Wyżej jest opis i lista napisów.
- `image_dimensions` przy wysyłce obrazu szyfrowanego: kolejka nie zna wymiarów, a pakiet
  nie dekoduje obrazów, więc ekran pokazuje obraz bez rozmiaru do czasu wczytania.
- Wyszukiwanie po serwerze w pokoju szyfrowanym nic nie znajdzie (serwer ma szyfrogram).
  Wyszukiwanie lokalne po bazie jest poza tym zadaniem.
- Na web `downloadDecryptedToFile` nie działa (brak `dart:io`). Trzeba pobrać przez
  `loadDecrypted` i zapisać z pamięci.
- Push z treścią E2EE (natywny handler): poza zakresem, jak w f6.
- Wzmianka w powiadomieniu o wiadomości szyfrowanej: decyzję podejmuje się po pobraniu
  wiadomości (istniejący mechanizm), więc przy ukrytej treści wiadomość jest pobierana
  i odszyfrowywana w pamięci, choć jej treść się nie pokazuje.
- Ziarno 2908 testów losowych (poza domyślnym zakresem) pada tak samo przed zmianami. Nie
  badałem przyczyny.
