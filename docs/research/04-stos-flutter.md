# 04. Stos Flutter dla klienta Rocket.Chat na 6 platform (Android, iOS, web, Windows, Linux, macOS)

Stan na 2026-12-22. Serwer testowy: Rocket.Chat 9.1.2 (`docker/rocketchat`). Wersje i metadane pakietów pobrane z
`https://pub.dev/api/packages/<nazwa>` i `/score` tego dnia. Oznaczenia podstaw:
**[serwer]** sprawdzone na żywym serwerze, **[dowód]** sprawdzone buildem/testem w projekcie dowodowym (rozdz. 3),
**[pub]** metadane pub.dev (tagi platform, licencja, data), **[kod: ścieżka]** źródła (S: = server 9.1.2, M: = Rocket.Chat.ReactNative,
P: = pub-cache pakietu), **[dok: url]**, **[niepotwierdzone]**.

Powiązane dokumenty: 01 (REST i logowanie), 02 (DDP), 03 (funkcje i backlog), 05 (E2EE, push, rozmowy, CI). Ten dokument
odpowiada na pytanie „jakimi pakietami i w jakiej strukturze kodu”, nie powtarza protokołu.

---

## 0. TL;DR dla implementującego

1. **Flutter 3.50.x (Dart 3.14), nie 3.47.4.** Aktualny stable to 3.50.4 (2026-12-21) [dok: storage.googleapis.com/flutter_infra_release/releases/releases_linux.json].
   Na 3.47.4 rozwiązywanie zależności jest kruche: `launch_at_startup` spada do **0.0.1**, `window_manager` do 0.6.0, `flutter_bloc`
   do 9.1.2, `build_runner` ≥2.16.2 koliduje z `bloc_test` przez `analyzer` (13 vs 14) [dowód]. Na 3.50.3 wszystkie wybrane pakiety
   rozwiązują się w najnowszych wersjach poza `desktop_drop` [dowód]. Przypiąć wersję przez FVM (`.fvmrc`), na pc-test jest 3.50.3
   w `~/fvm/versions/3.50.3`. Szablon `flutter create` 3.50 ma AGP 9.3.1 / Gradle 9.5.0 (3.47: AGP 9.1.0 / Gradle 9.3.1) [dowód].
2. **Wybrany zestaw buduje się na Linuksie (debug), web (JS), web (`--wasm`) i Android (APK debug) na obu wersjach Flutter**, testy VM
   przechodzą, aplikacja Linux startuje pod Xvfb, druga instancja kończy się od razu [dowód]. Build `--wasm` też startuje w headless
   Chrome (Skwasm jednowątkowo, zrzut ekranu z UI, l10n PL, `Math.tex` i avatarem SVG z serwera) [weryfikacja: dowód]. iOS, macOS i Windows
   nie były budowane (ocena z metadanych, rozdz. 4).
3. **Stan: `flutter_bloc` (Bloc/Cubit)**, nie Riverpod: użytkownik ma `flutter_bloc` w 26 projektach, Riverpod w 3.
4. **Baza: `drift` 2.36 + `drift_flutter` 0.3.1 + `sqlite3` 3.9.3.** `sqlite3_flutter_libs` i `sqlcipher_flutter_libs` są **EOL**
   (`0.6.0+eol`, `0.7.0+eol`) [pub]: SQLite dociąga teraz `sqlite3` przez build hooks. **Szyfrowanie** przez
   `hooks: user_defines: sqlite3: source: sqlite3mc` w `pubspec.yaml`: test potwierdził szyfr `chacha20`, zaszyfrowany nagłówek pliku
   i błąd przy złym kluczu [dowód].
5. **Bezpieczne przechowywanie: `flutter_secure_storage` 11.2.0.** Linux **wymaga `libsecret-1-dev` przy budowaniu** (bez niego CMake
   przerywa: `libsecret-1>=0.18.4 not found`) i usługi Secret Service w czasie działania [dowód]. Web: WebCrypto + localStorage, tylko https/localhost [kod: P:flutter_secure_storage-11.2.0/README.md].
6. **Android: `compileSdk = 37` i core library desugaring są obowiązkowe** przez `flutter_local_notifications` 23 i `androidx.core` 1.19
   (domyślne `flutter.compileSdkVersion` = 36 → `checkDebugAarMetadata` pada) [dowód]. minSdk 24, iOS 15.0, macOS 12.0 (szablon).
7. **Web: obrazy z `/file-upload/...` pobieraj z parametrami `?rc_uid=&rc_token=`, nie z nagłówkami.** Preflight `OPTIONS` na
   `/file-upload/...` zwraca **403**, więc żądanie z `X-User-Id`/`X-Auth-Token` z innego originu nie przejdzie; `GET` z parametrami
   zwraca 200 i `Access-Control-Allow-Origin: *` [serwer]. REST `/api/*` ma CORS, bo compose ustawia `API_Enable_CORS=true`
   (domyślnie w RC jest `false`!) [kod: S:apps/meteor/server/settings/general.ts:24, docker/rocketchat/compose.yml:49].
8. **Treść wiadomości renderujemy z pola `md` (AST), nie z markdownu.** Serwer wysyła `md` [serwer]. Pakiety markdown są zbędne;
   `flutter_markdown` jest discontinued [pub].
9. **`window_manager` 0.7 / `tray_manager` 0.9 / `launch_at_startup` 0.6 to przepisane API na `nativeapi` (C++)**. Stare API jest tylko
   w `package:window_manager/legacy.dart` (deprecated). Nie kopiować przykładów z internetu dla 0.5.x [kod: P:window_manager-0.6.0/README.md].
10. **Monorepo: pub workspaces** (jeden `pubspec.lock`, `dart run build_runner build --workspace` generuje kod we wszystkich pakietach
    w ~21 s) [dowód]. Melos niepotrzebny na start.
11. **(Weryfikacja) Material poza SDK:** we Flutter 3.50 `package:flutter/material.dart` jest **deprecated** („Use package:material_ui/material_ui.dart
    instead… deprecated after v3.47.0-0.0.pre”), tak samo `GlobalMaterialLocalizations` (→ `material_ui`) i `GlobalCupertinoLocalizations`
    (→ `package:cupertino_ui`). Lint `migrate_design_widgets`. Nowy kod importuje `material_ui` 1.14.0 (i ewentualnie `cupertino_ui` 1.1.8)
    [dowód: `flutter analyze` na proof350; pub]. Repo już używa `material_ui: ^1.14.0`.
12. **(Weryfikacja) `hooks.user_defines` działa tylko w pubspecu korzenia workspace.** Ten sam wpis `sqlite3: source: sqlite3mc` w pubspecu
    pakietu-członka jest **po cichu ignorowany**: `PRAGMA cipher` → `[]` (zwykły SQLite), w korzeniu → `[{chacha20: chacha20}]`; `dart test`
    w czystym pakiecie Dart też używa sqlite3mc, gdy wpis jest w korzeniu [dowód: dwa warianty `ws/` na pc-test]. Dotyczy też `cnativeapi`.
13. **(Weryfikacja) `window_manager`/`tray_manager`/`launch_at_startup` ciągną `cnativeapi`, którego build hook kompiluje C++ na KAŻDY cel**,
    także Android i iOS (w APK dowodu jest `lib/<abi>/libcnativeapi.so`, ~1,1–1,5 MB na ABI) [dowód: `unzip -l` APK]. W pubspecu korzenia
    dodać `hooks: user_defines: cnativeapi: skip_platforms: [android, ios]` i wołać nativeapi tylko za sprawdzeniem platformy
    (na pominiętej platformie wywołanie rzuca `ArgumentError`) [kod: P:cnativeapi-0.6.3/README.md]. Build Windows/macOS wymaga toolchainu C++17
    (Visual Studio / Xcode) już na etapie hooka.

---

## 1. Środowisko i wersje

| Element | Wartość | Podstawa |
|---|---|---|
| Flutter lokalnie (laptop) | 3.47.4 (`/usr/bin/flutter`), Dart 3.13.3 | [dowód] |
| Flutter na pc-test (FVM) | 3.24.x, 3.27.4, 3.47.4, 3.47.5, 3.50.0, 3.50.2, **3.50.3**, master | [dowód] |
| Aktualny stable | 3.50.4 / Dart 3.14.4 (2026-12-21); beta 3.52.0-0.2.pre / Dart 3.15 | [dok: releases_linux.json] |
| Domyślne Android (Flutter 3.47 i 3.50) | `compileSdk 36`, `minSdk 24`, `targetSdk 36`, NDK `28.2.13676358` | [kod: flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt] |
| Domyślne iOS / macOS w szablonie | `IPHONEOS_DEPLOYMENT_TARGET = 15.0`, `MACOSX_DEPLOYMENT_TARGET = 12.0` | [kod: flutter_tools/templates/app/*/project.pbxproj.tmpl] |
| JDK | potrzebny **pełny JDK 17–21 z `javac`**. Na pc-test `java` wskazuje JDK 25 (25.0.5.1) bez kompilatora (brak `bin/javac`, sprawdzone)  → `Toolchain installation '/usr/lib/jvm/java-25-openjdk-amd64' does not provide the required capabilities: [JAVA_COMPILER]`. Działa `JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64` | [dowód] |

**Decyzja:** projekt przenieść na Flutter 3.50.x i przypiąć FVM (`fvm use 3.50.3` lub 3.50.4 po instalacji). `environment.sdk: ^3.14.0`.
Dopóki projekt zostaje na 3.47.4: patrz tabela różnic w 3.4.

---

## 2. Wybór pakietów (obszar po obszarze)

Kolumny: wersja (najnowsza na pub.dev), data wydania, licencja, platformy z tagów pub.dev, „wasm” = tag `is:wasm-ready`.
„Wybór” = to, co weszło do projektu dowodowego.

### 2.1 Stan, DI, nawigacja

| Pakiet | Wersja / data | Licencja | Platformy [pub] | Uwagi |
|---|---|---|---|---|
| **`flutter_bloc`** (wybór) | 9.1.4 / 2026-12-16 | MIT | 6, wasm | wymaga Dart **^3.14.0**; na 3.13 max 9.1.2 [pub] |
| `bloc` | 9.2.3 / 2026-12-07 | MIT | 6, wasm | |
| **`bloc_concurrency`** (wybór) | 0.3.2 | MIT | 6, wasm | `sequential()`, `droppable()`, `restartable()` dla zdarzeń |
| **`equatable`** (wybór) | 3.0.0 / 2026-09-15 | MIT | 6, wasm | stany Bloc (użytkownik ma w 22 projektach) |
| `hydrated_bloc` | 11.0.2 | MIT | 6, wasm | **nie używać**: stan trwały idzie do drift |
| `flutter_riverpod` / `riverpod` | 3.5.0 / 2026-11-06 | MIT | `flutter_riverpod` bez tagu web (140/160 pkt), `riverpod` 6 | odrzucony (preferencja zespołu), nie z powodów technicznych |
| `get_it` / `injectable` | 9.3.0 / 3.0.0 | MIT | 6 | odrzucone: DI przez `RepositoryProvider` w korzeniu aplikacji wystarcza |
| **`go_router`** (wybór) | 18.2.1 / 2026-12-14 | BSD-3 | 6, wasm | wymaga Flutter ≥3.44. `StatefulShellRoute` do układu master-detail |
| `auto_route` | 11.2.0 | MIT | 6 | odrzucony (codegen, mniejsza baza) |

**Użytkownik:** `flutter_bloc` w 26 pubspecach w innych projektach, `riverpod*` w 3, `equatable` 22, `freezed` 7, `json_serializable` 8, `dio` 11, `get_it` 7, `go_router` 2.
Jeden z nich używa `flutter_bloc ^9.1.0`, `dio`, `web_socket_channel`, `flutter_webrtc`, `file_selector`, `shared_preferences` [kod: */pubspec.yaml].

Zasady Bloc w projekcie:
- Cubit dla prostych ekranów (formularz serwera, ustawienia), Bloc + `bloc_concurrency` tam, gdzie liczy się kolejność lub odrzucanie
  zdarzeń (kompozytor: `sequential`; „pisze…”: `droppable`; wyszukiwanie: `restartable`) [dowód: `on<E>(…, transformer: sequential())` kompiluje się].
- Bloki nie wołają REST/DDP bezpośrednio: tylko interfejsy repozytoriów (rozdz. 5.3).
- Strumienie z drift (`watch…()`) są źródłem prawdy dla list; Bloc subskrybuje i mapuje na stan.

### 2.2 HTTP i WebSocket

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`dio`** (wybór) | 5.11.1 / 2026-09-04 | MIT | 6, wasm | interceptory (nagłówki auth, 401, 429), `CancelToken`, postęp wysyłania pliku. Na web używa `dio_web_adapter` (XHR) automatycznie [pub] |
| `http` | 1.7.0 / 2026-12-10 | BSD-3 | 6, wasm | i tak jest w drzewie zależności; brak postępu uploadu w prostym API |
| `native_dio_adapter` | 1.8.0 | Apache-2.0 | bez web | opcjonalnie później (Cronet/URLSession, HTTP/2) |
| **`web_socket_channel`** (wybór) | 3.0.3 / 2025-04-17 | BSD-3 | 6, wasm | `WebSocketChannel.connect(uri)` działa na io i web. Na web nie da się ustawić nagłówków (nie są potrzebne: DDP loguje ramką `login`) [dok 02 §1.5] |
| `web_socket_client` | 0.2.1 | MIT | 6 | ma backoff, ale nie potrzebny: reconnect i tak piszemy pod DDP |
| `dart_meteor` | 4.1.0 / 2026-08-15 | BSD-2 | 6 | odrzucony: małe użycie (426 pobrań/30 dni), klient DDP piszemy sami (dok 02) |
| `rocketchat_sdk`, `rocket_chat_connector_flutter`, `rocketizer_chat` | 0.7.4 / 0.1.2 (2023, sdk <3.0) / 0.8.2 (tylko Android/iOS) | MIT/BSD | — | odrzucone: znikome użycie, brak pokrycia 9.x [pub] |

Pułapki HTTP:
- Nagłówki auth: `X-User-Id`, `X-Auth-Token`. Preflight CORS dla `/api/*` dopuszcza dokładnie: `Origin, X-Requested-With, Content-Type,
  Accept, X-User-Id, X-Auth-Token, x-visitor-token, Authorization` (+ `MCP-Protocol-Version`, gdy MCP włączone) i metody
  `GET, POST, PUT, DELETE, HEAD, PATCH` [kod: S:apps/meteor/server/api/v1/middlewares/cors.ts; serwer]. **Własny nagłówek (np. `X-Request-Id`) z web
  zabije preflight.** Interceptor dla web nie może dodawać innych nagłówków.
- Gdy `API_Enable_CORS=false` (domyślnie!), `OPTIONS` z `Origin` dostaje **405** „CORS not enabled…”, a `API_CORS_Origin` inne niż `*`
  daje **403 „Invalid origin”** dla obcych originów [kod: S:…/middlewares/cors.ts]. Klient web musi to wykryć i pokazać komunikat
  („administrator musi włączyć REST API CORS”), zamiast „brak sieci”.
- `GET` (bez preflightu) ma zawsze `Access-Control-Allow-Origin: *` [serwer, kod: cors.ts].

### 2.3 Baza lokalna i szyfrowanie

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`drift`** (wybór) | 2.36.0 / 2026-12-09 | MIT | 6, wasm | zapytania typowane, `watch()`, migracje, web przez wasm |
| **`drift_flutter`** (wybór) | 0.3.1 / 2026-07-11 | MIT | 6, wasm | `driftDatabase(name:, native: DriftNativeOptions(...), web: DriftWebOptions(sqlite3Wasm:, driftWorker:))` [kod: P:drift_flutter-0.3.1/lib/src/connect.dart] |
| **`sqlite3`** (wybór, jawnie) | 3.9.3 / 2026-12-06 | MIT | 6 | build hooks pobierają gotowe binaria z GitHub releases (sha256 w pakiecie); warianty `sqlite3`, `sqlite3mc`, `sqlcipher`, `system` [kod: P:sqlite3-3.9.3/doc/hook.md] |
| `drift_dev` (dev) | 2.36.0 | MIT | — | generator |
| `sqlite3_flutter_libs` / `sqlcipher_flutter_libs` | `0.6.0+eol` / `0.7.0+eol` (2026-02-15) | MIT | — | **EOL, nie dodawać** [pub] |
| `sqflite` | 2.4.8 | BSD-2 | Android, iOS, macOS | i tak wchodzi pośrednio (przez `flutter_cache_manager`), ale nie dla danych aplikacji |
| `isar` / `isar_community` | 3.1.0+1 (2023) / 3.4.1 | Apache-2.0 | `isar_community` bez web | odrzucone |
| `hive_ce` | 2.26.2 | Apache-2.0 | 6, wasm | odrzucony: brak zapytań, indeksów i joinów potrzebnych do list pokoi/wiadomości |
| `sembast` | 3.10.3+1 | BSD-3 | 6, wasm | odrzucony: NoSQL, wolniejszy przy 10^5 wiadomości [niepotwierdzone] |
| `objectbox` / `realm` | 5.3.2 / 20.2.0 (2025-09) | Apache-2.0 | bez web | odrzucone |

**Szyfrowanie bazy [dowód]:** w `pubspec.yaml`:
```yaml
hooks:
  user_defines:
    sqlite3:
      source: sqlite3mc   # SQLite3MultipleCiphers; 'sqlcipher' też dostępny (linkuje OpenSSL)
```
i w `DriftNativeOptions(setup: (db) => db.execute("PRAGMA key = '<klucz>'"))`. Wynik testu `flutter test` (Linux, oba Flutter):
`sqlite3 3.54.1`, `PRAGMA cipher` → `{chacha20: chacha20}`, pierwsze 15 bajtów pliku ≠ `SQLite format 3`, jawny tekst nie występuje
w pliku, otwarcie złym kluczem → `SqliteException` przy pierwszym `SELECT`.
- Klucz: 32 losowe bajty z `Random.secure()`, zapisane w `flutter_secure_storage`, w PRAGMA jako `x'<hex>'` [niepotwierdzone: format raw key dla sqlite3mc sprawdzić].
- **Pułapka:** Dart potrafi po cichu użyć systemowego SQLite, gdy natywne assety się nie załadują; po otwarciu bazy sprawdzić
  `PRAGMA cipher` i odmówić pracy, jeśli puste [kod: P:sqlite3-3.9.3/doc/hook.md].
- **Pułapka CI:** build hooks pobierają binaria z GitHuba podczas budowania (sieć wymagana) albo z lustra przez `url_pattern` [kod: hook.md].
- **Web:** bez szyfrowania. Klucz i tak leżałby w tym samym originie (localStorage), więc szyfrowanie nic nie daje. Na web trzymać
  mniejszy cache i czyścić przy wylogowaniu. Do `web/` trzeba skopiować `sqlite3.wasm` (z releasu `sqlite3-3.9.3` na GitHubie
  `simolus3/sqlite3.dart`) i `drift_worker.js` (z releasu `drift-2.36.0`), wersje zgodne z lockiem [kod: drift_flutter connect.dart; dok: https://drift.simonbinder.eu/platforms/web/].
  Szyfrowanie na web jest możliwe przez `sqlite3mc.wasm`, ale go nie używamy [kod: P:sqlite3-3.9.3/README.md].
- **OPFS na web** wymaga izolacji cross-origin (COOP/COEP). Z `COEP: require-corp` obrazy z serwera RC bez nagłówka CORP mogą przestać
  się ładować; bez COOP/COEP drift wybiera IndexedDB, a Skwasm działa jednowątkowo (komunikat w konsoli: „Skwasm will run in single-threaded mode”) [dowód: konsola Chrome; wpływ COEP na obrazy: niepotwierdzone].

Schemat bazy (zalecenie): tabele z kolumnami do zapytań (`id`, `rid`, `ts`, `tmid`, `_updatedAt`, flagi) **plus kolumna `raw` z pełnym
JSON z serwera**. Dzięki temu nowe pola z serwera nie wymagają migracji, a model można zregenerować z `raw`.

### 2.4 Bezpieczne przechowywanie tokenów

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`flutter_secure_storage`** (wybór) | 11.2.0 / 2026-09-16 | BSD-3 | 6, wasm | Keychain (iOS/macOS), Android: RSA-OAEP + AES-GCM, Windows: DPAPI (`CryptProtectData`) [kod: P:flutter_secure_storage_windows-4.2.2/lib/src/flutter_secure_storage_windows_ffi.dart], Linux: libsecret, Web: WebCrypto + localStorage |
| `flutter_secure_storage_linux_secret_service` | 0.1.0 / 2026-09-14 | MIT | Linux | czysty Dart po D-Bus, bez `libsecret-1-dev`; niedojrzały (249 pobrań/30 dni) |
| `flutter_secure_storage_linux_portal` | 0.1.0 | MIT | Linux | Secret Portal (Flatpak), niekompatybilny z libsecret |
| `biometric_storage` | 5.0.1 (2024-02) | MIT | 6 | odrzucony (stary) |
| **`shared_preferences`** (wybór, nie dla sekretów) | 2.5.6 | BSD-3 | 6, wasm | `SharedPreferencesAsync` (lista serwerów, preferencje UI) |

Linux bez keyringu (np. czysty X11/i3, kontener, sesja SSH):
- Budowanie: `libsecret-1-dev` obowiązkowy [dowód; kod: P:flutter_secure_storage_linux-3.0.3/linux/CMakeLists.txt:15 `libsecret-1>=0.18.4`].
  (Weryfikacja 2026-12-22: na pc-test jest już zainstalowany, `libsecret-1-dev 0.21.7`.) W czasie dowodu go nie było; dowód obszedł to bez sudo (`apt-get download` + `dpkg -x`
  do katalogu roboczego + poprawiony `.pc` i `PKG_CONFIG_PATH`). W CI/na maszynie deweloperskiej: `sudo apt install libsecret-1-dev`.
- Działanie: bez usługi `org.freedesktop.secrets` zapis rzuca `PlatformException` [niepotwierdzone: dokładny kod błędu].
  Strategia: interfejs `SecureStore` (rozdz. 5.3) z implementacją awaryjną: przy błędzie keyringu pokazać wybór „zapamiętaj tylko na
  czas działania aplikacji” (token w pamięci) albo „zapisz w pliku” (plik `0600` w `getApplicationSupportDirectory()`, z jawnym ostrzeżeniem).
  Nigdy nie spadać po cichu do pliku.
- W runtime: README każe dołączyć `libsecret-1-0` do paczki i mieć gnome-keyring/KWallet/`secret-service` [kod: P:flutter_secure_storage-11.2.0/README.md].

Web: działa tylko na https lub localhost; klucz WebCrypto jest nieprzenośny między przeglądarkami; podatne na XSS. Oficjalny klient
web RC też trzyma token w localStorage (dok 05 §1.11), więc to parytet. Opcja `WebOptions(wrapKey:, wrapKeyIv:)` tylko utrudnia analizę.

### 2.5 Modele i generowanie kodu

| Pakiet | Wersja / data | Licencja | Uwagi |
|---|---|---|---|
| **`freezed`** (dev) / **`freezed_annotation`** (wybór) | 4.0.3 (wymaga Dart ≥3.13.0) / 3.1.0 | MIT | `@freezed abstract class X with _$X` (składnia 4.x), unie `sealed` |
| **`json_serializable`** (dev) / **`json_annotation`** (wybór) | 6.15.2 / 4.12.0 | BSD-3 | |
| **`build_runner`** (dev) | 2.17.2 (2.16.1 na Flutter 3.47) | BSD-3 | flaga `--delete-conflicting-outputs` została usunięta („These options have been removed and were ignored”) [dowód] |
| `dart_mappable` | 4.11.0 / 2026-11-26 | MIT | alternatywa (jeden generator, mapowanie polimorficzne); odrzucona, bo zespół zna freezed |
| `macros` | 0.0.1 (2024) | BSD-3 | **discontinued** [pub]. Makra w Dart zostały porzucone; nie planować pod nie |

Sprawdzone [dowód, `test/md_test.dart`]: unia AST z dyskryminatorem i fallbackiem dla nieznanych typów węzłów:
```dart
@Freezed(unionKey: 'type', fallbackUnion: 'unknown')
sealed class MdNode with _$MdNode {
  @FreezedUnionValue('PLAIN_TEXT') const factory MdNode.plainText({required String value}) = MdPlainText;
  @FreezedUnionValue('PARAGRAPH') const factory MdNode.paragraph({required List<MdNode> value}) = MdParagraph;
  @FreezedUnionValue('BOLD') const factory MdNode.bold({required List<MdNode> value}) = MdBold;
  const factory MdNode.unknown() = MdUnknown;   // {"type":"SPOILER",...} → MdUnknown, bez wyjątku
  factory MdNode.fromJson(Map<String, dynamic> json) => _$MdNodeFromJson(json);
}
```
**Pułapka:** węzły AST mają różne kształty `value` (lista węzłów, pojedynczy węzeł, obiekt `{src,label}` dla `LINK`), patrz przykład w 2.7.
Dla takich węzłów pisać ręczne `fromJson` w tej samej unii albo trzymać `value` jako `Object?` i rzutować w rendererze.
Modele DTO: tolerancyjne (`@JsonKey(defaultValue: …)`, pola opcjonalne, `_id` → `id` przez `@JsonKey(name: '_id')`).

### 2.6 Lista wiadomości (odwrócone przewijanie, skok do wiadomości)

| Pakiet | Wersja / data | Licencja | Uwagi |
|---|---|---|---|
| **`super_sliver_list`** (wybór) | 0.4.1 / **2024-03-26** | MIT | `SuperListView`/`SuperSliverList` + `ListController.jumpToItem/animateToItem(index:, scrollController:, alignment:)`, estymacja wysokości dla elementów o zmiennej wysokości. Repo aktywne (push 2026-12-08), brak wydania od 2024 [pub; GitHub API] |
| `scrollable_positioned_list` | 0.3.8 (2023) | BSD-3 | **repo `google/flutter.widgets` zarchiwizowane** [GitHub API]; odrzucony |
| `flutter_chat_ui` / `flutter_chat_core` | 2.12.0 / 2.9.1 | Apache-2.0 / MIT | gotowy czat; odrzucony: własny model wiadomości, trudny do pogodzenia z RC (wątki, AST, załączniki, reakcje) |
| `infinite_scroll_pagination` | 6.0.0 | MIT | niepotrzebny przy drift + własnym oknie |

Zalecany wzorzec (projekt, nie dowód):
- `CustomScrollView(center: anchorKey)` z dwoma sliverami: starsze wiadomości nad kotwicą (rosną w górę), nowsze pod nią. Dociąganie
  starszych i nowych nie przesuwa widoku. Przy otwarciu pokoju kotwicą jest pierwsza nieprzeczytana albo koniec.
- Skok do wiadomości (`msg` z wyszukiwania, cytatu, wątku, deep linku): pobrać okno wokół `_id` (REST/metoda opisana w 01/02),
  zapisać do drift, przestawić kotwicę na tę wiadomość, `jumpToItem(alignment: 0.5)` i podświetlić.
- Zwykła lista z `reverse: true` jest prostsza, ale skok do odległej wiadomości wymaga przeładowania całego okna.
- Elementy listy mają stabilne klucze (`ValueKey(message.id)`), daty jako osobne elementy, nie nagłówki sticky na start.
- [dowód: `SuperListView.builder(reverse: true, listController: …)` + `jumpToItem(index: 500, alignment: 0.5)` kompiluje się na 4 celach; działanie niesprawdzone].

### 2.7 Renderowanie treści (AST `md`), kod, KaTeX, emoji

Kształt `md` z serwera (wiadomość `seeddm0004` w DM alice–bob) [serwer]:
```json
[{"type":"QUOTE","value":[{"type":"PARAGRAPH","value":[{"type":"PLAIN_TEXT","value":"cytat"}]}]},
 {"type":"UNORDERED_LIST","value":[
   {"type":"LIST_ITEM","value":[{"type":"PLAIN_TEXT","value":"lista"}]},
   {"type":"LIST_ITEM","value":[
     {"type":"LINK","value":{"src":{"type":"PLAIN_TEXT","value":"https://flutter.dev"},"label":[{"type":"PLAIN_TEXT","value":"https://flutter.dev"}]}},
     {"type":"PLAIN_TEXT","value":" "},
     {"type":"MENTION_USER","value":{"type":"PLAIN_TEXT","value":"alice"}},
     {"type":"PLAIN_TEXT","value":" "},
     {"type":"MENTION_CHANNEL","value":{"type":"PLAIN_TEXT","value":"general"}},
     {"type":"PLAIN_TEXT","value":" "},
     {"type":"EMOJI","value":{"type":"PLAIN_TEXT","value":"rocket"},"shortCode":"rocket"}]}]}]
```
Blok kodu: `{"type":"CODE","language":"dart","value":[{"type":"CODE_LINE","value":{"type":"PLAIN_TEXT","value":"void main() => print('blok kodu');"}}]}`;
inline: `BOLD`, `ITALIC`, `STRIKE` (lista węzłów), `INLINE_CODE` (pojedynczy węzeł) [serwer].

- **Renderer piszemy sami**: rekurencyjne mapowanie AST → `InlineSpan`/widgety bloków. Nieznany typ → tekst z `msg`.
- Brak `md` (stare wiadomości, załączniki z `text`): RN parsuje `msg` po stronie klienta pakietem `@rocket.chat/message-parser` 0.33.0
  [kod: M:package.json, M:app/containers/markdown/parseOffThread.ts]. Portu na Darta nie ma na pub.dev [pub: wyszukiwanie „rocket.chat”].
  MVP: zwykły tekst + linkowanie URL; port parsera w backlogu.
- **`EMOJI` ma dwa warianty** (poprawka weryfikacji; wcześniej: „tylko `shortCode`”): dla `:rocket:` →
  `{"type":"EMOJI","value":{"type":"PLAIN_TEXT","value":"rocket"},"shortCode":"rocket"}` (bez znaku), dla emoji wpisanego jako znak →
  `{"type":"EMOJI","value":null,"unicode":"👋"}` (wiadomość `seeddm0001`) [serwer]. Trzeci przypadek: emotikona (`:)`) daje
  `value: PLAIN_TEXT(":)")` + `shortCode`. Wiadomość złożona z 1–3 samych emoji to węzeł `BIG_EMOJI` z listą `EMOJI`
  [kod: S:packages/message-parser/src/definitions.ts:74-90, utils.ts:240-256]. Model `MdNode` musi mieć `value` nullable i opcjonalne
  `shortCode`/`unicode`. Dla wariantu `shortCode` potrzebna mapa shortcode → Unicode jako asset (RN ma `emojibase-data`
  17.0.0 [kod: M:package.json]). Emoji własne serwera: `GET /api/v1/emoji-custom.list` → `{"emojis":{"update":[],"remove":[]}}` na
  serwerze testowym (pusto) [serwer].

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`re_highlight`** (wybór) | 0.0.3 / 2024-02-05 | MIT | 6, wasm | port highlight.js 11.9; `Highlight()..registerLanguage('dart', langDart)`, `TextSpanRenderer(style, atomOneDarkTheme)`. Repo `reqable/re-editor` aktywne (push 2026-11-27) [GitHub API]. Rejestrować języki leniwie (cały zestaw zwiększa rozmiar web) [niepotwierdzone: o ile] |
| `flutter_highlight` / `highlight` | 0.7.0 / **2021-03-07** | MIT | 6 | porzucone; odrzucone |
| `syntax_highlight` | 0.5.0 | BSD-3 | 6 | gramatyki TextMate (Serverpod); mniej języków [niepotwierdzone] |
| **`flutter_math_fork`** (wybór, później) | 0.7.4 / 2025-05-21 | Apache-2.0 | 6, wasm | KaTeX (`Math.tex(...)`); RC ma KaTeX za ustawieniem |
| **`emoji_picker_flutter`** (wybór) | 5.0.1 / 2026-12-20 | MIT | 6, wasm (plugin) | wymaga Flutter ≥3.47. Własne emoji serwera i shortcode RC trzeba dołożyć samodzielnie [niepotwierdzone: API kategorii własnych] |
| `flutter_markdown` | 0.7.7+1 | BSD-3 | — | **discontinued** [pub] |
| `flutter_markdown_plus` / `gpt_markdown` / `markdown` | 1.1.0 / 1.4.2 / 7.4.0 | BSD-3 | 6 | niepotrzebne przy AST z serwera |
| `flutter_linkify` | 6.0.0 (2023) | MIT | 6 | opcjonalnie do fallbacku bez `md` |

### 2.8 Obrazy, avatary, cache

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`cached_network_image`** (wybór) | 4.1.2 / 2026-12-16 | MIT | 6, **bez tagu wasm** | `httpHeaders:`; mimo braku tagu build `--wasm` przechodzi [dowód]. Na Linuksie indeks cache to plik JSON (`libCachedImageData.json` w katalogu danych aplikacji) [dowód: uruchomienie pod Xvfb] |
| `extended_image` | 10.1.0 | MIT | 6, wasm | zapasowa opcja (ma własny cache i gesty) |
| **`flutter_svg`** (wybór) | 2.6.0 / 2026-12-11 | MIT | 6, wasm | **konieczny**: `/avatar/<user>` i `/avatar/room/<rid>` zwracają `image/svg+xml` (avatar literowy); `?format=png`, `?format=jpeg`, `&size=64` nie zmieniają typu [serwer] |
| **`photo_view`** (wybór) | 0.15.0 / 2024-04-17 | MIT | 6, wasm | podgląd pełnoekranowy z zoomem |
| `flutter_blurhash` | 0.9.1 | MIT | 6 | niepotrzebny: RC daje `image_preview` (base64 JPEG 32×32) w załączniku [serwer] |

Uwierzytelnianie plików [serwer + kod: S:apps/meteor/server/lib/media/file-upload/lib/FileUpload.ts:452-523]:
- `/file-upload/<fileId>/<name>` bez auth → **403**; z nagłówkami `X-User-Id`+`X-Auth-Token` → 200; z `?rc_uid=…&rc_token=…` → 200;
  cookies `rc_uid`/`rc_token` też są akceptowane.
- `OPTIONS` na `/file-upload/...` → **403** (preflight nie ma auth) → **na web tylko wariant z parametrami w URL**.
  Na io: nagłówki (token nie trafia do logów URL).
- `/avatar/...` i `/emoji-custom/...` działają bez auth i zwracają `ACAO: *` [serwer].
- Klucz cache obrazu: URL **bez** `rc_token` (`cacheKey:`), inaczej każdy nowy token unieważnia cache.

### 2.9 Pliki: wybór, przeciąganie, schowek

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`file_picker`** (wybór) | 13.6.3 / 2026-12-13 | MIT | 6, wasm | **nowe statyczne API**: `FilePicker.pickFiles({type, allowedExtensions, …})` → `List<PlatformFile>` (pusta lista = anulowano); parametrów `allowMultiple`, `withData` **nie ma** [dowód: analyzer]. Opcje per platforma (`AndroidOptions`, `WebOptions`, …). Na web pliki tylko jako bajty |
| `file_selector` | 1.1.0 | BSD-3 | 6 | alternatywa flutter.dev; gorsze filtry na mobile [niepotwierdzone] |
| `image_picker` | 1.2.4 | Apache/BSD | 6 | aparat na mobile (później) |
| **`desktop_drop`** (wybór) | najnowsze 0.9.2, **użyte 0.8.0** | Apache-2.0 | 6 | 0.9.x wymaga `cross_file ^0.4.0` (i Flutter ≥3.47.7), a `file_picker` ≥12 (także 13.6.3) `cross_file ^0.3.5+4` → konflikt; 0.8.1–0.8.4 wymagają `dbus ^0.7.10`, a `connectivity_plus` 7.3.2 pośrednio (przez `nm ^0.6.0` → `dbus ^0.8.0`) → konflikt. Zostaje 0.8.0 (w locku: `cross_file 0.3.5+5`, `dbus 0.8.1`) [dowód; pub: pubspec wersji, sprawdzone w weryfikacji] |
| **`pasteboard`** (wybór) | 0.6.2 / 2026-11-19 | Apache-2.0 | 6, wasm | `Pasteboard.image` → `Uint8List?` (wklejanie zrzutów ekranu) |
| `super_clipboard` / `super_drag_and_drop` | 0.9.1 (2025-06) | MIT | 6 | odrzucone: natywna część w Rust (cargokit), cięższy build [niepotwierdzone na pc-test] |
| `share_plus` | 13.3.1 | BSD-3 | 6 | backlog (udostępnianie z aplikacji) |
| `mime` (wybór) | 2.1.0 | BSD-3 | 6, wasm | `lookupMimeType(name, headerBytes:)` przed uploadem |

### 2.10 Wideo, audio, nagrywanie

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`media_kit`** + **`media_kit_video`** + **`media_kit_libs_video`** (wybór) | 1.2.6 (2025-12-13) / 2.0.1 / 1.0.7 | MIT | 6 | jeden odtwarzacz (libmpv) dla wideo i audio na 5 platformach natywnych, `<video>` na web. `MediaKit.ensureInitialized()` w `main`. Repo aktywne (push 2026-11-23), ale **rok bez wydania i 389 otwartych issues** (ryzyko) [pub; GitHub API]. Linux: `libmpv-dev` przy budowaniu, `libmpv2` w runtime [kod: P:media_kit-1.2.6/README.md]. Android: pobiera `libmpv-android-video-build` v1.1.7 (jar per ABI) przy pierwszym buildzie [dowód: log Gradle] |
| `video_player` + `fvp` | 2.14.1 / 0.40.0 | BSD-3 | `video_player`: Android, iOS, macOS, web; `fvp` dodaje Windows/Linux (libmdk) | plan B, gdy media_kit przestanie być rozwijany. Licencję binarki libmdk sprawdzić [niepotwierdzone] |
| `just_audio` | 0.10.6 | Apache/MIT | bez Windows/Linux | odrzucony |
| `audioplayers` | 6.8.1 | MIT | 6 | plan B dla samego audio (Linux przez GStreamer) |
| **`record`** (wybór) | 7.2.0 / 2026-11-11 | BSD-3 | 6, wasm | `AudioRecorder().start(RecordConfig(encoder: …), path:)`. **Linux w runtime wymaga `parecord`, `pactl`, `ffmpeg`** (`sudo apt install pulseaudio-utils ffmpeg`) [kod: P:record-7.2.0/README.md] |
| `flutter_sound` | 9.30.0 | **MPL-2.0** | 6 | odrzucony (licencja, waga) |

Kodeki notatek głosowych [kod: record README, tabela enkoderów]: `aacLc` działa na Android, iOS, Windows, macOS, Linux; na web tylko
Safari. Chrome/Firefox na web: `opus` lub `wav`. Plan: m4a/AAC na platformach natywnych, opus (webm) w Chrome/Firefox, AAC w Safari.
Odtwarzanie cudzych nagrań (mp3/webm/m4a/ogg): libmpv obsługuje wszystkie; na web zależy od przeglądarki (Safari a webm/opus) [niepotwierdzone].

### 2.11 Powiadomienia lokalne i push, badge

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`flutter_local_notifications`** (wybór) | 23.2.0 / 2026-12-15 | BSD-3 | 6 (web przez service worker) | `initialize(settings: InitializationSettings(android:, iOS:, macOS:, linux:, windows:, web:))` (parametr nazwany `settings:` w 23.x). Windows: `WindowsInitializationSettings(appName:, appUserModelId:, guid:)` (GUID walidowany). **Android: compileSdk 37 + desugaring** [dowód] |
| **`firebase_core`** + **`firebase_messaging`** (wybór, mobile/macOS/web) | 5.3.0 / 17.2.0 | BSD-3 | messaging: Android, iOS, macOS, web | `getToken()` jest **deprecated** w 17.x: używać `register()` i `onRegistered` [dowód: analyzer]. iOS min 15.0, macOS min 11.0 (podspec) |
| `unifiedpush` | 6.2.1 | Apache-2.0 | Android, Linux | serwer RC nie obsługuje UnifiedPush ani Web Push (dok 05) → odrzucony |
| `awesome_notifications` | 1.0.0 | Apache-2.0 | 6 | odrzucony (inna filozofia, duży) |
| **`app_badge_plus`** (wybór) | 1.4.0 / 2026-11-05 | MIT | Android (launchery), iOS, macOS | Android: badge zależy od launchera; dodaje kilkanaście uprawnień producentów (Samsung, Huawei, HTC, Sony…) [dowód: `aapt2 dump permissions`] |
| **`windows_taskbar`** (wybór) | 1.1.2 (2023-09) | MIT | Windows | nakładka/miganie ikony paska zadań |
| `flutter_app_badger` | 1.5.0 | Apache-2.0 | — | **discontinued** [pub] |

Push w RC (szczegóły w dok 05): domyślnie serwer wysyła przez bramkę `https://gateway.rocket.chat` (`Push_enable_gateway=true`)
[kod: S:apps/meteor/server/settings/push.ts:22,40], która działa tylko dla oficjalnych aplikacji (token FCM z naszego projektu da
`SENDER_ID_MISMATCH`, dok 05). Własna aplikacja = serwer z `Push_enable_gateway=false` i `Push_google_api_credentials` (JSON konta
serwisowego FCM) + klucz APNs [kod: S:apps/meteor/server/lib/notifications/push/push.ts:242]. Windows/Linux/web: brak push, tylko
aktywne połączenie DDP w tle (tray) + powiadomienia lokalne.

Badge na platformach bez API: Linux (Unity `LauncherEntry` po D-Bus, własny kod, działa tylko w części środowisk) [niepotwierdzone];
web: `(n)` w `document.title` i podmiana favicony przez `package:web` (zrobione w dowodzie, warstwa `platform_web.dart`) [dowód].

### 2.12 Desktop: okno, tray, autostart, jedna instancja, skróty

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`window_manager`** (wybór) | 0.7.2 / 2026-12-01 (Flutter ≥3.50, Dart ^3.14) | MIT | Win/Linux/macOS | na `nativeapi` (C++); API: `WindowManager.instance.getCurrent()!..title = …..minimumSize = const Size(360, 480).toNative(); window.show();` Bez kodu w runnerach (`my_application.cc`, `MainFlutterWindow.swift`). Linux build: `libgtk-3-dev libx11-dev libxi-dev`; macOS ≥10.15 [kod: P:window_manager-0.7.2/README.md]. Natywny rdzeń to `cnativeapi` 0.6.3 kompilowany build hookiem (`native_toolchain_c`) dla wszystkich celów, także Android/iOS, patrz TL;DR 13 [kod: P:cnativeapi-0.6.3/README.md] |
| **`tray_manager`** (wybór) | 0.9.2 / 2026-12-01 | MIT | Win/Linux/macOS | `TrayIcon.create()!`, `Menu.create()!`, `MenuItem.createWithLabelAndType(label, MenuItemType.normal)!`, `setContextMenuTrigger(ContextMenuTrigger.rightClicked)`, `setVisible(true)`. Linux: StatusNotifierItem po D-Bus, `libayatana-appindicator3-dev` niepotrzebny. **GNOME bez rozszerzenia AppIndicator nie pokaże ikony** (log: `[nativeapi] SNI: no StatusNotifierWatcher found; tray icon may not appear`) [dowód, powtórzony w weryfikacji; kod: README]. Ubuntu ma to rozszerzenie domyślnie włączone [kod: P:tray_manager-0.9.2/README.md:59] |
| **`launch_at_startup`** (wybór) | 0.6.0 / 2026-12-04 (Flutter ≥3.50) | MIT | Win/Linux/macOS | `LaunchAtLogin.isSupported()`, `LaunchAtLogin.createWithIdAndDisplayName(id, name)!`, `enable()/disable()/isEnabled`, `dispose()`. macOS: `SMAppService` od 13.0 (na starszych `isSupported()` = false). Na Flutter 3.47 pub rozwiązuje go do **0.0.1** (konflikt `win32_registry` z `device_info_plus` 13) [dowód] |
| **`windows_single_instance`** (wybór) | 1.2.0 / 2026-06-16 | MIT | Windows | `ensureSingleInstance(args, 'flutchat', onSecondWindow: (args) {...})` — argumenty drugiej instancji (np. deep link) trafiają do pierwszej |
| **`unix_single_instance`** (wybór) | 0.0.4 / 2024-04-29 | MIT | Linux, macOS | gniazdo unixowe w katalogu danych aplikacji; `if (!await unixSingleInstance(args, cmdProcessor)) exit(0);`. Druga instancja kończy się w <1 s z kodem 0 [dowód: Xvfb] |
| `flutter_single_instance` | 2.0.0 / 2026-12-09 | MIT | 6 | odrzucony: ciągnie `grpc`+`protobuf`. (Poprawka weryfikacji: tylko 1.7.0 przypinał `window_manager ^0.5.0`; 2.0.0 wymaga `^0.7.2`, czyli jest zgodny z wyborem [pub: pubspec 2.0.0].) |
| `bitsdojo_window` / `system_tray` | 2023 | MIT | desktop | porzucone |
| `hotkey_manager` | 0.4.1 (Flutter ≥3.50) | MIT | Android, Win, Linux, macOS | globalne skróty — backlog. Skróty w oknie: `Shortcuts`/`Actions` z SDK |

### 2.13 Deep linki, OAuth, przeglądarka, WebView

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| **`app_links`** (wybór) | 7.2.2 / 2026-10-06 | Apache-2.0 | 6, wasm | `AppLinks().uriLinkStream`. Windows: rejestracja schematu w rejestrze przy instalacji; Linux: `.desktop` z `MimeType=x-scheme-handler/<schemat>`; w obu przypadkach link przychodzi jako argument nowego procesu → przekazać do pierwszej instancji (2.12) [niepotwierdzone na Windows] |
| `uni_links` | 0.5.1 | BSD-2 | — | **discontinued** |
| `protocol_handler` | 0.3.1 (Flutter ≥3.50) | MIT | bez Linux | odrzucony |
| **`flutter_web_auth_2`** (wybór) | 6.1.0 / 2026-11-22 (Flutter ≥3.47) | MIT | 6, wasm | `FlutterWebAuth2.authenticate(url:, callbackUrlScheme:, options:)`. **Windows/Linux domyślnie przez WebView** (`desktop_webview_window` → WebKitGTK 4.1 / WebView2; Linux build: `libwebkit2gtk-4.1-dev`). Z `useWebview: false` callback musi być `http://localhost:{port}` [kod: P:flutter_web_auth_2-6.1.0/README.md:274]. Przy samym `useWebview: false` README pozwala podmienić `flutter_web_auth_2_desktop_webview` na stub przez `dependency_overrides` (git) i nie linkować WebKitGTK/WebView2 [kod: README:282-293] |
| **`url_launcher`** (wybór) | 6.3.3 | BSD-3 | 6, wasm | linki zewnętrzne, wideokonferencje (URL z serwera) |
| `flutter_appauth` | 13.3.0 | BSD-3 | Android, iOS, macOS | odrzucony (RC nie jest typowym dostawcą OIDC dla klienta) |
| `webview_flutter` | 4.14.1 | BSD-3 | Android, iOS, macOS | ewentualnie później (UIKit, iframe apps). Brak Windows/Linux |
| `flutter_inappwebview` | 6.1.5 (2024-10) | Apache-2.0 | bez Linux | odrzucony (stary) |
| `webview_all` | 1.5.6 / 2026-12-21 | MIT | 6 | nowy, mała adopcja (36 tys./30 dni) — obserwować |

OAuth w RC wg klienta RN [kod: M:app/containers/LoginServices/serviceLogin.ts, M:app/sagas/deepLinking.ts]: `state` =
base64url(JSON `{loginStyle:'redirect', credentialToken: random(43), isCordova: true, redirectUrl: 'rocketchat://auth'}`),
`redirect_uri = <serwer>/_oauth/<service>`; po powrocie deep link `rocketchat://auth?host=…&type=oauth&credentialToken=…&credentialSecret=…`
i logowanie `{oauth: {credentialToken, credentialSecret}}`. Czy serwer przepuści inny schemat niż `rocketchat://` (oraz
`http://localhost:port` na desktopie) — **[niepotwierdzone]**: walidacja redirectu jest w pakiecie Meteor `oauth`, którego nie ma w drzewie
źródeł. Sprawdzić na serwerze z prawdziwym dostawcą OAuth, zanim zadanie OAuth zostanie rozpisane.

### 2.14 WebRTC

| Pakiet | Wersja / data | Licencja | Platformy | Uwagi |
|---|---|---|---|---|
| `flutter_webrtc` (w dowodzie, do backlogu) | 1.8.0 / 2026-12-14 | MIT | tag: Android, iOS, Win, Linux, macOS; **web też się kompiluje (JS i wasm)** [dowód] | Linux build pobiera `libwebrtc-linux-x64-release.zip` (m150.7871.10) [dowód: log]. Stosuje Kotlin Gradle Plugin → ostrzeżenie „Future versions of Flutter will fail to build if your app uses plugins that apply KGP” [dowód] |
| `livekit_client` | 2.16.0 | Apache-2.0 | 6 | nie dotyczy RC |
| `jitsi_meet_flutter_sdk` | 13.4.2 | Apache-2.0 | Android, iOS | odrzucony |

W RC 9.1.2 wideokonferencje idą przez aplikacje Marketplace (klient dostaje URL), stare wbudowane WebRTC nie istnieje (dok 05). RN
używa `react-native-webrtc` 124.0.7 i `@rocket.chat/media-signaling` do rozmów VoIP [kod: M:package.json]. **MVP bez WebRTC**;
`flutter_webrtc` dodać dopiero w zadaniu VoIP (zwiększa APK i bundle Linux, patrz 3.3).

### 2.15 Lokalizacja, logowanie, info o urządzeniu

| Pakiet | Wersja | Uwagi |
|---|---|---|
| **`flutter_localizations`** (SDK) + **`intl`** (`any`, rozwiązuje się do 0.20.3) | | gen-l10n z ARB. `l10n.yaml`: `arb-dir: lib/l10n`, `template-arb-file: app_pl.arb`, `output-localization-file: app_localizations.dart`, **`nullable-getter: false`** (inaczej `AppLocalizations.of(context)` jest nullowalne → błąd analizy) [dowód]. Pliki trafiają do `lib/l10n/` (nie syntetyczny pakiet) [dowód]. Polskie plurale: `one/few/many/other` |
| `slang` / `easy_localization` | 4.19.4 / 3.0.8 | odrzucone (gen-l10n wystarcza) |
| **`logging`** (wybór) | 1.3.0 | lekki; `talker` 5.4.1 opcjonalnie dla ekranu logów |
| **`connectivity_plus`**, **`package_info_plus`**, **`device_info_plus`** (wybór) | 7.3.2 / 10.2.2 / 13.3.0 | wersja klienta do nagłówków i `minimumClientVersions` (dok 01) |
| **`crypto`** (wybór) | 3.0.8 | SHA-256 hasła dla DDP `login` (dok 02) |
| **`webcrypto`** (wybór, E2EE, dok 05) | 0.6.4 / 2026-12-10, Apache-2.0, 6, wasm | BoringSSL przez hooks; dodany do dowodu 3.50 razem z `sqlite3mc` (rozdz. 3.3) |
| **`web`** (wybór) | 1.1.2 | tylko w plikach `*_web.dart` (import warunkowy) |

### 2.16 Testy i jakość

| Pakiet | Wersja | Platformy | Rola |
|---|---|---|---|
| `flutter_test` (SDK) | | | unit/widget |
| **`bloc_test`** | 10.0.2 (Dart ^3.14; na 3.47: 10.0.1) | 6 | testy Bloc |
| **`mocktail`** | 1.0.5 | 6 | atrapy bez codegen |
| **`integration_test`** (SDK) | | wszystkie, w tym Linux i web | e2e na prawdziwym urządzeniu/desktopie; pakiet z pub.dev o tej nazwie to stary, discontinued — używać `sdk: flutter` |
| **`patrol`** | 4.12.0 | Android, iOS, macOS, web | natywne okna (uprawnienia, powiadomienia). **Nie ma Linux/Windows**. Stosuje KGP (ostrzeżenie Gradle) [dowód] |
| **`alchemist`** | 0.15.0 | bez web | testy golden (deterministyczne fonty w CI); `golden_toolkit` jest **discontinued** |
| `shelf` + `shelf_web_socket` | 1.4.3 / 3.0.0 | io | fałszywy serwer RC w testach (REST + WebSocket) |
| `fake_async` | 1.3.3 | 6 | czas w testach reconnectu/pingów |
| **`very_good_analysis`** | 11.1.0 (Dart ^3.14; na 3.47: 11.0.0) | | lint. Na kodzie dowodu najczęstsze: `public_member_api_docs` (28), `unnecessary_type_name_in_constructor` (13) → pierwszą regułę wyłączyć w aplikacji, zostawić w pakietach `rc_*` |

---

## 3. Dowód: projekt z całym zestawem

### 3.1 Co zbudowano

Na pc-test w `~/flutchat-research/`:
- `proof347/` — `flutter create --platforms=android,ios,web,windows,linux,macos` na **Flutter 3.47.4**,
- `proof350/` — to samo na **Flutter 3.50.3** z najnowszymi wersjami pakietów (+ `webcrypto` w drugiej rundzie),
- `ws/` — monorepo na pub workspaces (rozdz. 6.6),
- `sysroot/` — lokalnie rozpakowany `libsecret-1-dev` (bez sudo), `runhome/` — katalogi XDG do uruchomień pod Xvfb, `logs/` — logi buildów.
Kopia źródeł dowodu 3.50: `<katalog-roboczy>/flutter/proof350-src/` (pubspec, lock, `lib/`, `test/`, `android/app/build.gradle.kts`).

`lib/main.dart` importuje każdy pakiet i woła jego API: Bloc z `sequential()`, `GoRouter` z `/room/:rid`, `Dio` z interceptorem,
`WebSocketChannel.connect`, drift (`AppDb` z tabelą `Messages`, `watch()`), freezed (`RcUser`, unia `MdNode`),
`FlutterSecureStorage.write`, `SharedPreferencesAsync`, `FilePicker.pickFiles()`, `Pasteboard.image`, `AudioRecorder.start(opus)`,
`FlutterLocalNotificationsPlugin.initialize` (6 platform), Firebase, `AppLinks().uriLinkStream`, `FlutterWebAuth2.authenticate`,
`launchUrl`, `createPeerConnection`, `Connectivity`, `PackageInfo`, `DeviceInfoPlugin`, `sha256`, `lookupMimeType`, `webcrypto`
(SHA-256, AES-GCM keygen); w UI: `DropTarget`, `Math.tex`, `SvgPicture.network`, `CachedNetworkImage(httpHeaders:)`, `PhotoView`,
`EmojiPicker`, `re_highlight`, `SuperListView` z `ListController.jumpToItem`, `Video(controller: VideoController(Player()))`, gen-l10n PL/EN.
**Zastrzeżenie (weryfikacja):** wywołania API sieci/pamięci/powiadomień siedzą w `touchAll()`, które **nie jest wołane przy starcie**
(tylko przycisk). Dowód potwierdza więc kompilację i linkowanie na 4 celach oraz start UI i `platformInit` (okno, tray, autostart,
single instance), ale **nie** działanie w runtime: `FlutterSecureStorage.write`, `FlutterLocalNotificationsPlugin.initialize`,
`AudioRecorder`, `FilePicker`, `Pasteboard`, `AppLinks`, `FlutterWebAuth2`, `createPeerConnection`, drift przez `driftDatabase()`
z `PRAGMA key` w `setup:` (test szyfrowania używa bezpośrednio `sqlite3.open`, a test drift `NativeDatabase.memory()` bez klucza).
Kod tylko-desktopowy (`window_manager`, `tray_manager`, `launch_at_startup`, single instance, `windows_taskbar`, `app_badge_plus`) i tylko-webowy
(`package:web`) jest za importem warunkowym:
```dart
// lib/platform/platform.dart
export 'platform_stub.dart'
    if (dart.library.io) 'platform_io.dart'
    if (dart.library.js_interop) 'platform_web.dart';
```
Testy: `test/sqlcipher_test.dart` (szyfrowanie sqlite3mc, drift na `NativeDatabase.memory()`), `test/md_test.dart` (unia AST),
`test/webcrypto_test.dart` (SHA-256 przez BoringSSL; 3.50, druga runda).

### 3.2 Wyniki (budowanie równoległe w 4 kopiach projektu, 28 rdzeni)

| Krok | Flutter 3.47.4 | Flutter 3.50.3 |
|---|---|---|
| `flutter pub get` | OK po poluzowaniu: `desktop_drop`, `connectivity_plus`, `device_info_plus`, `package_info_plus` i dev (`build_runner`, `freezed`, `json_serializable`, `bloc_test`…) na `any`; `launch_at_startup` **usunięty** (rozwiązywał się do 0.0.1); 262 pakiety w locku | OK, wszystko w najnowszych wersjach poza `desktop_drop` 0.8.0; 264 pakiety (bez `webcrypto`) |
| `dart run build_runner build` | OK, 25 s (build_runner 2.16.1, analyzer 13.3.0) | OK, 26 s (2.17.2, analyzer 14.8.0) |
| `flutter analyze` | 0 błędów, 0 ostrzeżeń, 76 info (lint VGA) | 0 błędów, 0 ostrzeżeń, ~80 info |
| `flutter test` | **3/3 OK** (57 s, z pobraniem binariów hooks) | **3/3 OK** (74 s); runda 2 z `webcrypto`: **4/4 OK** (3.3) |
| `flutter build linux --debug` | **OK** (po dodaniu `libsecret-1-dev` i wyczyszczeniu `build/linux`, patrz pułapki) | **OK**, 77 s |
| `flutter build web` | **OK**, 42 s, „Wasm dry run succeeded” | **OK**, 48 s |
| `flutter build web --wasm` | **OK**, 39 s | **OK**, 47 s |
| `flutter build apk --debug` | **OK** po `compileSdk = 37` + desugaring + JDK 21, 212 s | **OK** po tych samych zmianach (pierwsza próba 243 s z pobieraniem, ponowna 39 s) |
| Uruchomienie Linux (Xvfb + `dbus-run-session`, 20 s) | start bez wyjątków, Impeller OpenGLES, `media_kit_libs_linux registered` | jak obok + `autostart=false` (launch_at_startup), druga instancja kończy się w 0 s z kodem 0 |
| Uruchomienie web JS (headless Chrome) | — | silnik wstał (`flt-embedding` w DOM) |
| Uruchomienie web wasm | — | **OK (weryfikacja)**: headless Chrome pobrał `main.dart.wasm`, konsola „Skwasm will run in single-threaded mode”, zrzut ekranu pokazuje UI (tytuł PL z gen-l10n, `Math.tex`, avatar SVG z serwera RC na `localhost:3000`) |

Rozmiary (debug, 3.50): APK **~278 MB** (wszystkie ABI, w środku libmpv i libwebrtc), bundle Linux **218 MB**, `build/web` 44 MB
(JS, `main.dart.js` 4,7 MB) i 48 MB (wasm, `main.dart.wasm` 4,1 MB + fallback JS). Wydania release z `--split-per-abi` będą wielokrotnie
mniejsze [niepotwierdzone: liczby].

APK (`aapt2 dump badging`): `compileSdkVersion='37'`, `targetSdkVersion='36'`, minSdk 24 (domyślny Flutter, wymagany przez
`app_links`, `flutter_local_notifications`, `flutter_secure_storage`, `record_android`, `url_launcher_android`, `shared_preferences_android`).
Uprawnienia dołożone przez pluginy: `INTERNET`, `POST_NOTIFICATIONS`, `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `ACCESS_NETWORK_STATE`,
`WAKE_LOCK`, `VIBRATE`, `com.google.android.c2dm.permission.RECEIVE`, `BLUETOOTH (maxSdk 30)`, kilkanaście uprawnień badge producentów [dowód].

### 3.3 Runda 2 (Flutter 3.50.3 + `webcrypto` 0.6.4)

Cel: sprawdzić, czy dwa pakiety z build hooks (`sqlite3` z `sqlite3mc` i `webcrypto` z BoringSSL) współistnieją [dowód]:
- `flutter test`: **4/4 OK** (57 s), w tym `webcrypto_test.dart` (SHA-256 przez BoringSSL) i test szyfrowania sqlite3mc,
- `flutter build linux --debug` OK (61 s), w bundlu obok siebie `lib/libsqlite3mc.so` i `lib/libbssl_dart.so`, bundle 224 MB; aplikacja startuje pod Xvfb,
- `flutter build web` OK (41 s), `flutter build web --wasm` OK (39 s),
- `flutter build apk --debug` OK (139 s), APK 285 MB.
Konfliktów między hooks nie ma.

### 3.4 Pułapki znalezione w dowodzie

1. **`libsecret-1-dev`** brak → `CMake Error … The following required packages were not found: - libsecret-1>=0.18.4` (z `flutter_secure_storage_linux`).
2. **Nieudana konfiguracja CMake zostawia zły cache**: po doinstalowaniu biblioteki kolejny build próbował instalować do
   `/usr/local/<app>` („file INSTALL cannot copy file … Permission denied”). Rozwiązanie: `rm -rf build/linux` po każdym błędzie konfiguracji.
3. **Android `compileSdk 37`**: `checkDebugAarMetadata` → „Dependency ':flutter_local_notifications' requires … compile against version 37”,
   to samo dla `androidx.core:core(-ktx):1.19.0`, oraz „requires core library desugaring to be enabled”. Poprawka w `android/app/build.gradle.kts`:
   ```kotlin
   android {
       compileSdk = 37
       compileOptions {
           sourceCompatibility = JavaVersion.VERSION_17
           targetCompatibility = JavaVersion.VERSION_17
           isCoreLibraryDesugaringEnabled = true
       }
   }
   dependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }
   ```
   Gradle sam doinstalował „Android SDK Platform 37.0” do `~/Android/Sdk/platforms/android-37.0` (licencja była zaakceptowana).
   Przy `compileSdk = flutter.compileSdkVersion` (36) AGP 9.1.0 zgłaszał też „Failed to find target with hash string 'android-37'”.
4. **JDK bez `javac`** (patrz 1). `JAVA_HOME` na JDK 21 albo `flutter config --jdk-dir`.
5. **`window_manager`/`tray_manager` 0.6+/0.8+**: `windowManager`, `WindowOptions`, `trayManager` nie istnieją w głównym imporcie
   (`Undefined name 'windowManager'`), są tylko w `legacy.dart`.
6. **`file_picker` 13**: `FilePicker.platform` i `allowMultiple`/`withData` nie istnieją.
7. **Konflikty wersji**: `cross_file` 0.3 vs 0.4 (`file_picker` vs `desktop_drop` 0.9), `dbus` 0.7 vs 0.8 (`desktop_drop` 0.8.1–0.8.4 vs
   `connectivity_plus` 7.3.2), `win32_registry` 2 vs 3 (`launch_at_startup` <0.6 vs `device_info_plus` ≥13.1), `analyzer` (build_runner ≥2.16.2
   vs `test`/`flutter_test` z 3.47), `window_manager` (`flutter_single_instance`).
8. **KGP**: `flutter_webrtc` i `patrol` stosują Kotlin Gradle Plugin; przyszłe Flutter mają przestać to budować.
9. Ostrzeżenie `flutter_local_notifications requires Android SDK version 37` pojawia się już przy `pub get`/budowie — nie ignorować.
10. `--delete-conflicting-outputs` w build_runner 2.16+ jest ignorowane (komunikat „These options have been removed”)
    [kod: P:build_runner-2.17.2/lib/src/build_runner.dart:118].
11. (Weryfikacja) `flutter analyze` kończy się **kodem 1 także przy samych `info`** (proof350: 0 błędów, 0 ostrzeżeń, 80 info → `EXIT=1`)
    [dowód]. Bramka CI musi albo mieć czysty kod, albo jawnie użyć `--no-fatal-infos`.
12. (Weryfikacja) `package:flutter/material.dart` deprecated na 3.50 (TL;DR 11): 5 z 80 info w dowodzie to `deprecated_member_use`
    (material, `GlobalMaterialLocalizations`, `GlobalCupertinoLocalizations`, `FirebaseMessaging.getToken`, `Database.dispose` → `close()` w sqlite3 3.x).
13. (Weryfikacja) `hooks.user_defines` w pubspecu pakietu-członka workspace jest ignorowany bez ostrzeżenia (TL;DR 12).

### 3.5 Pakiety systemowe (Ubuntu 26.04 na pc-test)

Do budowania Linux (wszystkie były, poza `libsecret-1-dev`): `clang cmake ninja-build pkg-config libgtk-3-dev` (Flutter),
`libsecret-1-dev` (secure storage), `libx11-dev libxi-dev` (nativeapi: okno, tray, autostart), `libmpv-dev` (media_kit),
`libwebkit2gtk-4.1-dev` (flutter_web_auth_2 → desktop_webview_window), `liblzma-dev`, `libstdc++-12-dev` (zwykle wymagane przez Flutter Linux).
`libsqlite3-dev` niepotrzebny (SQLite z hooks). `libayatana-appindicator3-dev` niepotrzebny od tray_manager 0.8.
W runtime (paczka .deb/Flatpak/AppImage musi deklarować): `libgtk-3-0`, `libsecret-1-0` + działający Secret Service, `libmpv2`,
`libwebkit2gtk-4.1-0`, `pulseaudio-utils` i `ffmpeg` (nagrywanie), `xdg-desktop-portal` (okna wyboru plików, schowek) [kod: README pakietów; częściowo dowód].
Android: SDK Platform 37, build-tools 36, NDK 28.2.13676358, JDK 17–21.

---

## 4. Platformy niezbudowane (iOS, macOS, Windows) — ocena z metadanych

| Pakiet | iOS min | macOS min | Windows | Ryzyko |
|---|---|---|---|---|
| szablon Flutter | 15.0 | 12.0 | — | |
| `firebase_core`/`firebase_messaging` | **15.0** | podspec 10.15 (core) / 10.13 (messaging), SwiftPM **11.0** (oba `Package.swift`) [kod: P:firebase_*/macos] | firebase_core ma Windows, messaging nie | najwyższe minimum iOS |
| `file_picker_darwin` | 14.0 | 10.13 | | |
| `flutter_local_notifications` | 13.0 | 10.15 | tak (WinRT, wymaga GUID) | |
| `window_manager`/`tray_manager`/`launch_at_startup` | — (ale `cnativeapi` kompiluje się też na iOS, jeśli nie ma `skip_platforms`) | **10.15** (build), autostart **13.0** (runtime) [kod: P:launch_at_startup-0.6.0/README.md:72] | tak (nativeapi, kompilacja C++17 w hooku → Visual Studio) | nowa biblioteka C++, mało przetestowana na Windows [niepotwierdzone] |
| `media_kit_libs_*_video` | 9.0 | 10.9 | tak (libmpv DLL) | |
| `record_darwin` | 12.0 | 10.15 | tak | |
| `flutter_webrtc` | 13.0 | 10.15 | tak | |
| `app_links`, `url_launcher`, `shared_preferences`, `connectivity_plus`, `device_info_plus` | 12–13 | 10.14–10.15 | tak | |
| `windows_single_instance` | — | — | tak (`win32` ^6, w locku 6.4.0) | |
| `sqlite3` (hooks) | prebuilt arm64 + sim | arm64, x64 | x64, arm64, x86 | |

Wniosek: **iOS 15.0, macOS 12.0 (szablon; twarde minimum z pakietów 11.0, autostart 13.0), Windows 10+** [niepotwierdzone dla Windows].
macOS wymaga entitlements: `com.apple.security.network.client` (HTTP/WS), `com.apple.security.device.audio-input` (record),
`com.apple.security.files.user-selected.read-write` (file_picker), keychain sharing dla secure storage [niepotwierdzone: lista z README pakietów, nie z builda].
iOS: `NSMicrophoneUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription`, schemat URL w `Info.plist`, Push capability.
Pierwszy build iOS/macOS zrobić jak najwcześniej (zadanie T0.4), bo tu jest największe ryzyko nieznanego.

---

## 5. Architektura

> **Uwaga weryfikacji (2026-12-22):** układ pakietów z 5.2 i zadania z rozdz. 6 są **nieaktualne względem repo**. Obowiązuje
> `docs/PLAN.md`: aplikacja w korzeniu repo (korzeń = workspace root), pakiety `packages/rc_core` (modele + kontrakty), `rc_rest`,
> `rc_realtime`, `rc_data` (drift + repozytoria + sync), `rc_ui` (Flutter: motywy, komponenty, renderer). Nie ma `apps/`, `fc_platform`,
> `fc_feature_*`, `rc_domain`, `rc_store`. Zasady z 5.1, granice z 5.3 i strategia testów z 5.5 przenoszą się na ten układ
> (`rc_core` ≈ `rc_models` + interfejsy z `rc_domain`). Wynikające stąd wymagania: `hooks.user_defines` (sqlite3mc, cnativeapi) muszą być
> w **głównym** `pubspec.yaml`; w chwili weryfikacji ich tam nie ma (szyfrowanie bazy nie jest włączone).

### 5.1 Zasady
1. Logika protokołu RC w **czystym Darcie** (bez Fluttera), testowalna na VM i działająca na web.
2. Jeden kierunek zależności: `rc_models` ← `rc_api`/`rc_realtime` ← `rc_store` ← `rc_domain` ← `fc_features` ← `app`.
3. UI czyta tylko z drift przez repozytoria (offline-first). Sieć zapisuje do drift, ekran odświeża się ze strumienia.
4. Każda zależność platformowa za interfejsem w `fc_platform` z implementacjami `*_io.dart` / `*_web.dart` / stub.
5. Pakiet ma jednego właściciela-agenta w danym zadaniu; zmiany w cudzym pakiecie tylko przez kontrakt (interfejs) uzgodniony w zadaniu.

### 5.2 Układ repozytorium (pub workspace)

```
flutchat/
  pubspec.yaml                 # workspace: [...]; dev: build_runner, very_good_analysis
  analysis_options.yaml
  .fvmrc                       # {"flutter": "3.50.x"}
  apps/flutchat/               # Flutter app: main.dart, composition root, router, theme, platformy (android/ios/...)
  packages/
    rc_models/                 # [Dart] DTO freezed/json: User, Room, Subscription, Message, Attachment, MdNode, File, Settings
    rc_api/                    # [Dart] REST (dio): RcRestClient, endpointy, RcApiException, paginacja, upload z postępem
    rc_realtime/               # [Dart] DDP (web_socket_channel): połączenie, ping/pong, login resume, call, sub, reconnect
    rc_store/                  # [Dart] drift: tabele, DAO, migracje, testy na NativeDatabase.memory(); bez drift_flutter
    rc_domain/                 # [Dart] repozytoria + silnik synchronizacji (REST+DDP → drift), use case'y, interfejsy dla UI
    fc_platform/               # [Flutter] interfejsy i implementacje: SecureStore, Notifier, Badge, DesktopShell, DeepLinks,
                               #           FileSource (pick/drop/paste), AudioRecorder, MediaPlayer, OAuthLauncher, DbOpener
    fc_ui/                     # [Flutter] design system, avatar, renderer AST, kod, emoji, załączniki, elementy listy
    fc_feature_auth/           # [Flutter+Bloc] serwer, logowanie, 2FA, OAuth
    fc_feature_rooms/          # [Flutter+Bloc] lista pokoi, wyszukiwanie, tworzenie
    fc_feature_chat/           # [Flutter+Bloc] lista wiadomości, kompozytor, wątki, reakcje, pliki
    fc_feature_settings/       # [Flutter+Bloc] profil, preferencje, konta
  tools/
    fake_rc_server/            # [Dart] shelf + shelf_web_socket, odtwarza fixture
    record_fixtures/           # [Dart] nagrywa odpowiedzi z serwera testowego do test_fixtures/ (bez tokenów)
  test_fixtures/               # JSON (REST) i .jsonl (ramki DDP) z serwera 9.1.2, zanonimizowane
```
Każdy pakiet: `resolution: workspace`, zależności po nazwie (`rc_models: any`) — pub rozwiązuje je do pakietów z workspace [dowód: `ws/`].

### 5.3 Granice importów i kontrakty

Granice wymusza sam pubspec (pakiet może importować tylko to, co ma w zależnościach; lint `depend_on_referenced_packages`) plus skrypt CI
`tool/check_imports.dart`, który odrzuca:
- `package:flutter/` w `rc_*`,
- `dart:io`, `dart:html`, `dart:js_interop`, `package:web/` poza plikami `*_io.dart`/`*_web.dart` w `fc_platform` i `apps/`,
- `package:dio`/`web_socket_channel` poza `rc_api`/`rc_realtime`, `package:drift` poza `rc_store` (i `fc_platform/db_opener*`),
- import `src/` cudzego pakietu (tylko publiczne barrel files).

Kontrakty (szkic; ostateczne sygnatury ustala zadanie T1.x i od tej chwili są zamrożone):
```dart
// rc_domain
abstract interface class SessionRepository {
  Stream<SessionState> watch();                       // unknown | loggedOut | loggedIn(Session) | expired
  Future<ServerInfo> probe(Uri server);               // /api/info + settings.public
  Future<Session> loginWithPassword(Uri server, String user, String password, {String? totp});
  Future<Session> loginWithOAuth(Uri server, OAuthCredential cred);
  Future<void> logout();                              // users.logout tylko własnego tokenu
}
abstract interface class RoomsRepository {
  Stream<List<RoomListItem>> watchRooms({RoomFilter filter});
  Future<void> sync();                                // subscriptions.get/rooms.get z updatedSince
}
abstract interface class MessagesRepository {
  Stream<MessageWindow> watchWindow(String rid, {String? anchorId, String? tmid});
  Future<void> loadOlder(String rid, {String? tmid});
  Future<void> loadAround(String rid, String messageId);
  Future<OutgoingMessage> send(String rid, String text, {String? tmid});   // z lokalnym _id, status pending/failed
  Future<void> markRead(String rid);
}
abstract interface class ConnectionMonitor { Stream<ConnectionStatus> watch(); }

// fc_platform
abstract interface class SecureStore {
  Future<String?> read(String key); Future<void> write(String key, String value); Future<void> delete(String key);
  SecureStoreCapability get capability;               // keychain | keyring | webCrypto | memoryOnly
}
abstract interface class Notifier { Future<void> init(); Future<void> show(LocalNotification n); Stream<String> taps(); }
abstract interface class DesktopShell { Future<void> init(List<String> args); void setUnread(int n); Stream<Uri> openedLinks(); }
abstract interface class FileSource { Future<List<PickedFile>> pick(); Stream<List<PickedFile>> drops(); Future<PickedFile?> pasteImage(); }
```
Wspólne typy przechodzące przez granice (`Session`, `RoomListItem`, `MessageView`, `PickedFile`) są niemutowalne (freezed) i nie zawierają
typów z dio/drift/flutter.

### 5.4 Przepływ danych
`rc_realtime` (zdarzenia `stream-room-messages`, `stream-notify-user` …) i `rc_api` (historia, sync) → `rc_domain.SyncEngine` →
upsert w `rc_store` (w transakcji, idempotentnie po `_id` i `_updatedAt`) → `watch…()` → Bloc → widgety. Wysyłanie: zapis lokalny
ze statusem `pending` → REST/DDP → potwierdzenie z serwera nadpisuje rekord (ten sam `_id` generowany przez klienta).

### 5.5 Strategia testów
| Poziom | Gdzie | Narzędzia | Uwagi |
|---|---|---|---|
| Unit DTO/parsery | `rc_models`, `rc_api` | `test`, fixture JSON | każdy fixture z serwera 9.1.2 musi się sparsować; test „nieznane pola nie psują parsowania” |
| DDP | `rc_realtime` | `fake_async`, `StreamChannel` w pamięci | ping/pong, reconnect, resume, kolejność `result`/`updated` |
| Baza | `rc_store` | `NativeDatabase.memory()` | migracje: `drift_dev` `schema dump` + testy migracji [dok: drift.simonbinder.eu/migrations] |
| Domena | `rc_domain` | `tools/fake_rc_server` (shelf) | scenariusze: login, sync, nowa wiadomość, edycja, usunięcie, utrata połączenia |
| Bloc | `fc_feature_*` | `bloc_test`, `mocktail` | repozytoria jako atrapy |
| Widgety/golden | `fc_ui`, features | `flutter_test`, `alchemist` | rozmiary: 360×800, 800×1000, 1440×900; motyw jasny i ciemny |
| Integracja | `apps/flutchat/integration_test` | `integration_test` na Linux (Xvfb) i web (chromedriver) | przeciw fake serwerowi w CI |
| E2E na żywym serwerze | jw. + `patrol` na Androidzie | serwer testowy pc-test | własne konta/pokoje z prefiksem; hasła z env, nigdy w repo; `RC_RATE_LIMITER=true` dla testów 429 |

### 5.6 Układ responsywny
Własny `LayoutBuilder` + `StatefulShellRoute` (pakiet `flutter_adaptive_scaffold` jest discontinued [pub]). Progi Material 3:
- **compact < 600 dp**: jeden panel; lista pokoi → czat jako kolejna trasa; wątek jako kolejna trasa; dolna nawigacja lub szuflada.
- **medium 600–839**: `NavigationRail` + jeden panel (lista albo czat); szczegóły pokoju jako arkusz.
- **expanded 840–1199**: rail + lista pokoi (320–360 dp, zmienna szerokość) + czat.
- **large ≥ 1200**: jak wyżej + prawy panel 360–420 dp (wątek, członkowie, pliki, wyszukiwanie).
Trasy są te same na każdej szerokości (`/room/:rid`, `/room/:rid/thread/:tmid`), zmienia się tylko kompozycja, więc deep linki i przycisk
wstecz działają wszędzie. Desktop/web: skróty (`Ctrl+K` szukaj, `Enter` wyślij, `Shift+Enter` nowa linia, `Esc` zamknij panel, `↑` edytuj
ostatnią), akcje na hover, menu pod prawym przyciskiem, przeciąganie plików na czat. Mobile: długie przytrzymanie, przesunięcie = odpowiedz.
Na web `usePathUrlStrategy()` i reguła serwera WWW przepisująca ścieżki na `index.html`.

---

## 6. Zadania dla agentów (fundament, równoległe)

Wspólne zasady: każdy agent pracuje w swoim pakiecie, uruchamia `dart run build_runner build --workspace`, `flutter analyze`,
testy pakietu; nie zmienia `pubspec.yaml` innych pakietów bez zadania. Kolejność: T0 → (T1.x równolegle) → T2.x.

| ID | Zadanie | Pakiet | Zależy od | Kryterium „gotowe” |
|---|---|---|---|---|
| T0.1 | Szkielet workspace: root pubspec, `.fvmrc` (3.50.x), pakiety puste, analysis_options, `tool/check_imports.dart`, CI: analyze+test | root | — | `flutter pub get`, `build_runner --workspace`, analyze i test zielone na Linux |
| T0.2 | `apps/flutchat`: `flutter create` 6 platform, `compileSdk 37` + desugaring, `hooks.user_defines.sqlite3.source: sqlite3mc`, `web/sqlite3.wasm` + `web/drift_worker.js`, gen-l10n PL/EN | app | T0.1 | build linux, web, web --wasm, apk debug |
| T0.3 | `tools/record_fixtures` + `test_fixtures/` (login, me, subscriptions.get, rooms.get, channels.history z flutchat-history, im.history z md, uploads, ramki DDP) | tools | T0.1 | pliki bez tokenów/haseł (skrypt maskuje) |
| T0.4 | Pierwszy build macOS/iOS/Windows (na maszynie z Xcode/Windows lub CI) z pakietami z rozdz. 2 | app | T0.2 | raport błędów/entitlements |
| T1.1 | `rc_models`: DTO + `MdNode` (wszystkie typy z message-parser, fallback) | rc_models | T0.3 | wszystkie fixture parsują się |
| T1.2 | `rc_api`: klient dio, auth, błędy, 429, upload `rooms.media` + `rooms.mediaConfirm` z postępem | rc_api | T1.1 | testy na fake serwerze |
| T1.3 | `rc_realtime`: DDP (dok 02) | rc_realtime | T1.1 | testy z fake_async |
| T1.4 | `rc_store`: schemat (kolumny + `raw`), DAO, `watch`, migracje | rc_store | T1.1 | testy na pamięci |
| T1.5 | `fc_platform`: `SecureStore` (z trybem awaryjnym Linux), `DbOpener` (szyfrowanie, `PRAGMA cipher` check), `DesktopShell`, `Notifier` | fc_platform | T0.2 | uruchomienie Linux pod Xvfb, testy web |
| T1.6 | `fc_ui`: motyw, avatar SVG, renderer AST (2.7), blok kodu, emoji shortcode → Unicode | fc_ui | T1.1 | golden testy |
| T2.1 | `rc_domain`: SessionRepository + SyncEngine | rc_domain | T1.2–T1.4 | scenariusze na fake serwerze |
| T2.2 | Feature auth: serwer, login, 2FA | fc_feature_auth | T2.1, T1.6 | integration_test Linux + web |
| T2.3 | Feature rooms + shell responsywny | fc_feature_rooms, app | T2.1 | golden 3 szerokości |
| T2.4 | Feature chat: lista (wzorzec 2.6), kompozytor, wysyłanie offline | fc_feature_chat | T2.1, T1.6 | e2e na serwerze testowym |

**Ocena równoległości (weryfikacja)** — dotyczy tej tabeli, ale te same ryzyka mają zadania z `docs/PLAN.md`:
1. Ścieżka krytyczna T0.1 → T0.3 → T1.1 → {T1.2, T1.3, T1.4, T1.6}: cztery zadania T1 czekają na komplet DTO. Równolegle od razu idzie tylko
   T1.5. Lepiej zamrozić minimalne modele i interfejsy w T0 (tak zrobił PLAN: `rc_core` w f0), a resztę DTO dokładać w zadaniach.
2. `tools/fake_rc_server` nie ma właściciela, a T1.2 i T2.1 testują „na fake serwerze”. Potrzebne osobne zadanie (albo przypisanie do T0.3).
3. Kompozycja aplikacji (router, `RepositoryProvider`, `main.dart`) jest wspólna dla T0.2, T2.2, T2.3 i T2.4: konflikty przy scalaniu.
   Rozwiązanie: T2.3 jako właściciel shella i routera, pozostałe zadania dodają trasy przez jedną funkcję rejestrującą w swoim pakiecie.
4. `hooks.user_defines` w T0.2 („w app”) zadziała tylko, jeśli app jest korzeniem workspace (TL;DR 12).
5. `build_runner --workspace` i `pub get` piszą do wspólnych `.dart_tool/` i `pubspec.lock`: agenci równoległi muszą mieć osobne
   kopie robocze (worktree/klon), a zmiany zależności (lock) scala jedna osoba [wniosek, niepotwierdzone testem].

Backlog stosu (kolejne funkcje, odhaczane): pliki i obrazy (2.8–2.9), notatki głosowe (2.10), powiadomienia lokalne + tray (2.11–2.12),
push mobile (05), deep linki (2.13), OAuth (2.13, najpierw potwierdzić redirect), KaTeX, port message-parser, E2EE (`webcrypto`, 05), VoIP (`flutter_webrtc`).

---

## 7. Lista decyzji (skrót)

| Obszar | Wybór | Wersja | Odrzucone |
|---|---|---|---|
| SDK | Flutter 3.50.x / Dart 3.14 przez FVM | 3.50.3–3.50.4 | 3.47.4 |
| Widżety Material (weryfikacja) | material_ui (+ cupertino_ui przy potrzebie) | 1.14.0 / 1.1.8 | `package:flutter/material.dart` (deprecated w 3.50) |
| Stan | flutter_bloc + bloc_concurrency + equatable | 9.1.4 / 0.3.2 / 3.0.0 | riverpod, get_it |
| Nawigacja | go_router | 18.2.1 | auto_route |
| HTTP / WS | dio / web_socket_channel | 5.11.1 / 3.0.3 | http, dart_meteor |
| Baza | drift + drift_flutter + sqlite3 (sqlite3mc) | 2.36.0 / 0.3.1 / 3.9.3 | sqflite, isar, hive_ce, objectbox, *_flutter_libs (EOL) |
| Sekrety | flutter_secure_storage (+ tryb awaryjny Linux) | 11.2.0 | biometric_storage |
| Modele | freezed + json_serializable | 4.0.3 / 6.15.2 | macros (discontinued), dart_mappable |
| Lista | super_sliver_list | 0.4.1 | scrollable_positioned_list (repo zarchiwizowane), flutter_chat_ui |
| Treść | własny renderer `md`, re_highlight, flutter_math_fork, emoji_picker_flutter | 0.0.3 / 0.7.4 / 5.0.1 | flutter_markdown (discontinued), flutter_highlight (2021) |
| Obrazy | cached_network_image, flutter_svg, photo_view | 4.1.2 / 2.6.0 / 0.15.0 | |
| Pliki | file_picker, desktop_drop, pasteboard, mime | 13.6.3 / 0.8.0 / 0.6.2 / 2.1.0 | super_clipboard (Rust) |
| Media | media_kit (+video, libs_video), record | 1.2.6 / 2.0.1 / 1.0.7 / 7.2.0 | just_audio, flutter_sound (MPL) |
| Powiadomienia | flutter_local_notifications, firebase_messaging (mobile/macOS/web), app_badge_plus, windows_taskbar | 23.2.0 / 17.2.0 / 1.4.0 / 1.1.2 | awesome_notifications, flutter_app_badger (discontinued) |
| Desktop | window_manager, tray_manager, launch_at_startup, windows_single_instance, unix_single_instance | 0.7.2 / 0.9.2 / 0.6.0 / 1.2.0 / 0.0.4 | flutter_single_instance, bitsdojo_window, system_tray |
| Linki/OAuth | app_links, flutter_web_auth_2, url_launcher | 7.2.2 / 6.1.0 / 6.3.3 | uni_links (discontinued), flutter_appauth |
| WebRTC | flutter_webrtc (dopiero VoIP) | 1.8.0 | jitsi SDK |
| WebView | brak w MVP | — | flutter_inappwebview |
| L10n | gen-l10n + intl | 0.20.3 | slang, easy_localization |
| Testy | flutter_test, bloc_test, mocktail, integration_test, patrol (mobile), alchemist, shelf | 10.0.2 / 1.0.5 / 4.12.0 / 0.15.0 | golden_toolkit (discontinued) |
| Monorepo | pub workspaces (+ opcjonalnie melos 8.11.1) | | |

---

## Weryfikacja (2026-12-22, niezależny weryfikator)

Metoda: ponowne uruchomienie dowodu na kopii `~/flutchat-research/v04/` (pc-test, Flutter 3.50.3 z FVM, Dart 3.14.3), zapytania do
pub.dev API (pubspec konkretnych wersji, tagi), odczyt pub-cache i źródeł Fluttera, własne wywołania na serwerze RC 9.1.2 (konto alice,
własny pokój prywatny `r-stos-files` z plikiem testowym 1×1 PNG; sesja wylogowana własnym `logout`).

**Sprawdzone i potwierdzone**
1. `flutter pub get --enforce-lockfile` na proof350: OK, lock 268 pakietów (z `webcrypto`) [dowód].
2. `flutter analyze`: 0 błędów, 0 ostrzeżeń, 80 info (28 `public_member_api_docs`, 13 `unnecessary_type_name_in_constructor`) [dowód].
3. `flutter test`: 4/4 OK, `sqlite3 3.54.1`, `PRAGMA cipher` → `{chacha20: chacha20}`, nagłówek pliku ≠ `SQLite format 3` [dowód].
4. `flutter build linux --debug`: OK (54 s); w `bundle/lib` są `libsqlite3mc.so`, `libbssl_dart.so`, `libcnativeapi.so`, `libwebrtc.so`; bundle 224 MB [dowód].
5. Start pod Xvfb + `dbus-run-session`: `autostart=false`, log SNI o braku StatusNotifierWatcher, druga instancja `EXIT=0` po 0 s [dowód].
6. `flutter build web` OK (32 s, „Wasm dry run succeeded”), `flutter build web --wasm` OK (28 s), build web 48 MB [dowód].
7. Wasm startuje w headless Chrome (wcześniej niesprawdzone) [dowód: zrzut ekranu].
8. APK dowodu: `compileSdkVersion='37'`, `targetSdkVersion='36'`, rozmiar 284 902 658 B (~285 MB) [dowód: `aapt2 dump badging`].
9. Domyślne Android 3.47.4 i 3.50.3: compileSdk 36, minSdk 24, targetSdk 36, NDK 28.2.13676358 [kod: flutter_tools FlutterExtension.kt:23-42].
10. Szablon: `IPHONEOS_DEPLOYMENT_TARGET = 15.0`, `MACOSX_DEPLOYMENT_TARGET = 12.0` [kod: templates 3.50.3].
11. `flutter_local_notifications` 23.2.0: `compileSdk = 37`, `desugar_jdk_libs:2.1.4`, README: compileSdk 37 minimum [kod].
12. Stable 3.50.4 / Dart 3.14.4 (2026-12-21), 3.50.3 / Dart 3.14.3, beta 3.52.0-0.2.pre [dok: releases_linux.json].
13. Wersje, daty i tagi platform wszystkich pakietów z tabel 2.x (≈60 pakietów) zgodne z pub.dev; `flutter_bloc` ≥9.1.3, `bloc_test` 10.0.2,
    `very_good_analysis` 11.1.0, `window_manager`/`tray_manager`/`launch_at_startup` najnowsze wymagają Dart ^3.14 [pub].
14. EOL/discontinued: `sqlite3_flutter_libs 0.6.0+eol`, `sqlcipher_flutter_libs 0.7.0+eol`, `macros`, `flutter_markdown`,
    `flutter_adaptive_scaffold`, `golden_toolkit`, `flutter_app_badger` [pub].
15. Konflikty: `desktop_drop` 0.9 ↔ `cross_file`, 0.8.1–0.8.4 ↔ `dbus` (przez `nm`), `launch_at_startup` 0.5.1 `win32_registry ^2` ↔
    `device_info_plus` ≥13 `^3`, `build_runner` ≥2.16.2 `analyzer >=14.3` [pub].
16. `/avatar/<user>`, `?format=png`, `?format=jpeg&size=64`, `/avatar/room/<rid>` → `image/svg+xml`, `ACAO: *` [serwer].
17. `/file-upload/<id>/<name>`: bez auth 403; nagłówki 200; `?rc_uid&rc_token` 200; cookie `rc_uid`/`rc_token` 200; `OPTIONS` z `Origin` → 403 [serwer].
18. Preflight `/api/v1/me`: 200, `Access-Control-Allow-Headers` dokładnie jak w 2.2 (bez `X-Request-Id`), metody jak w 2.2; `GET` ma `ACAO: *` [serwer; kod: S:…/middlewares/cors.ts:5-60].
19. `API_Enable_CORS` domyślnie `false` [kod: S:apps/meteor/server/settings/general.ts:24]; compose ustawia `true` i `API_CORS_Origin: "*"` [kod: docker/rocketchat/compose.yml:49-50].
20. `md` z `seeddm0002`/`0003`/`0004` dokładnie jak w 2.7; `emoji-custom.list` → `{"emojis":{"update":[],"remove":[]},"success":true}` [serwer].
21. `image_preview` w załączniku obrazu to base64 JPEG [serwer: `rooms.mediaConfirm` w `r-stos-files`].
22. API: `window_manager` 0.7.2 ma `legacy.dart` (stare API, deprecated); `launch_at_startup` 0.6.0 `SMAppService` od macOS 13; `tray_manager` 0.9.2 SNI; `file_picker` 13.6.3 statyczne `pickFiles` → pusta lista przy anulowaniu, brak `allowMultiple`/`withData`; `FirebaseMessaging.getToken` deprecated („Use register() and onRegistered”) [kod + dowód: analyze].
23. `record` 7.2.0 na Linuksie wymaga `parecord`, `pactl`, `ffmpeg`; `flutter_secure_storage` web tylko https/localhost; Windows DPAPI [kod].
24. `sqlite3` 3.9.3 `doc/hook.md`: `source: sqlite3mc`, `url_pattern`, ostrzeżenie o cichym fallbacku do systemowego SQLite [kod].
25. JDK 25 na pc-test bez `javac`, JDK 21 z `javac` [dowód].
26. Użytkownik: `flutter_bloc` w 27 pubspecach (z flutchat), `riverpod` w 3 [kod].

**Poprawione (błędy lub luki)**
- `EMOJI` nie zawsze ma tylko `shortCode`: wariant `{"value":null,"unicode":"👋"}` istnieje na serwerze (2.7).
- `flutter_single_instance` 2.0.0 nie przypina już `window_manager ^0.5.0` (2.12).
- `connectivity_plus` nie zależy od `dbus` wprost, tylko przez `nm` (2.9).
- Wasm: z „niesprawdzone” na potwierdzone (TL;DR 2, 3.2).
- Dodano: deprecjacja `package:flutter/material.dart` → `material_ui` (TL;DR 11), `user_defines` tylko w korzeniu workspace (TL;DR 12),
  `cnativeapi` kompilowany na Android/iOS i `skip_platforms` (TL;DR 13), `flutter analyze` z kodem 1 przy info (3.4), zastrzeżenie, że
  dowód nie wykonuje API w runtime (3.1), układ 5.2/6 nieaktualny względem `docs/PLAN.md`, ocena równoległości (6).
- `libsecret-1-dev` jest już na pc-test (2.4).

**Niesprawdzone (pozostaje do potwierdzenia)**
- Buildy iOS, macOS, Windows (w tym kompilacja `cnativeapi` hookiem na MSVC/Xcode), entitlements.
- `build_runner build --workspace` ~21 s i `ws/` z `build_runner` (sprawdzono tylko `pub get` i `dart test` w `ws/`).
- Działanie w runtime: secure storage (także błąd bez Secret Service), powiadomienia, nagrywanie, file picker, drop, schowek, deep linki, OAuth.
- `super_sliver_list`: odwrócona lista i skok do odległej wiadomości (tylko kompilacja).
- Format raw key `x'hex'` dla sqlite3mc; `driftDatabase()` z `setup: PRAGMA key` (szyfrowanie sprawdzone tylko na `sqlite3.open`).
- Wpływ COOP/COEP na obrazy z serwera RC; wsparcie kategorii własnych w `emoji_picker_flutter`.
- Rozmiary release i `--split-per-abi`; licencja libmdk (fvp).
- Stan dowodu na Flutter 3.47.4 (nie powtarzany: użytkownik przyjął 3.50.3, repo ma `.fvmrc` 3.50.3).

**Sekrety:** przeszukano `docs/` i `test/fixtures/` pod kątem haseł z `.env` (dosłownie), tokenów 43-znakowych, `rc_token=`,
`X-Auth-Token:`, `authToken`/`hashedToken`, hashy bcrypt: brak trafień. Jedyne 43-znakowe ciągi (`docs/research/05-…md:700,740`)
to syntetyczne wektory testowe JWK (bajty 0x20–0x3F, 0x60–0x7F), nie sekrety.
