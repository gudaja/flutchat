# Raport f0-narzedzia: bramka jakości i skrypty budowania

Gałąź `pc2/f0-narzedzia`. Zmienione pliki: `tool/check.sh` (nowy), `tool/build.sh` (nowy),
`analysis_options.yaml`, `test/widget_test.dart` (tylko kolejność importów), ten raport.

## Co zrobione

### `tool/check.sh [--live] [--golden]`

- Kolejno `pub get`, potem równolegle: `format`, `analyze` i po jednym kroku testów na pakiet.
  Każdy krok ma własny log, kod wyjścia i czas. Kroki nie przerywają się nawzajem: na końcu jest `wait` na każdy PID.
- **Pakiety**: pakiet główny i członkowie pub workspace z sekcji `workspace:` w głównym `pubspec.yaml`.
  Wzorce glob (`packages/*`) rozwija bash; brane są tylko katalogi z `pubspec.yaml`. Pakiet Fluttera to taki,
  który w pubspec ma `sdk: flutter`. Testuje go `flutter test --no-pub`, a czysto dartowy `dart test`. Pakiet bez `test/`
  dostaje status `POMIN.` z uwagą.
- **pub get**: `flutter pub get`, gdy którykolwiek pakiet jest flutterowy, w przeciwnym razie `dart pub get`.
  Gdy się nie uda, analiza i testy dostają `POMIN.`, a format i tak się wykonuje. Wynik całości to błąd.
- **format**: `dart format --output=none --set-exit-if-changed` na plikach `*.dart` znalezionych przez `find`.
  Pomija `.dart_tool`, `.git`, `.fvm`, `.pub-cache`, `build/`, `packages/*/build/` oraz `*.g.dart` i `*.freezed.dart`
  (lista `generated` na początku skryptu).
- **analyze**: `flutter analyze --no-pub --fatal-infos --fatal-warnings` (dla czystego Darta `dart analyze` z tymi samymi
  flagami). W workspace jedno wywołanie w katalogu głównym analizuje też `packages/*` (sprawdzone, niżej).
- **tagi**: domyślnie `--exclude-tags live,golden`. `--live` i `--golden` usuwają odpowiedni tag z wykluczeń.
  Kod 79 („No tests ran”, gdy filtry odrzuciły wszystkie testy) liczy się jako OK z uwagą „brak testów po filtrach
  tagów”. Bez tego pakiet z samymi testami `live` blokowałby bramkę.
- **wynik**: tabela `krok / wynik / czas / uwagi`, potem pełne logi tylko kroków z błędem i lista nieudanych kroków.
  Kody wyjścia: 0 gdy wszystko OK, 1 przy jakimkolwiek błędzie, 2 przy złym argumencie, 130 przy przerwaniu
  (Ctrl-C/TERM zabija uruchomione kroki). Logi trafiają do `mktemp -d` i są usuwane po wyjściu.
- Skrypt sam przechodzi do katalogu repo (`tool/..`), więc działa z dowolnego katalogu.
  `FLUTTER` i `DART` można nadpisać zmiennymi środowiskowymi.

### `tool/build.sh [linux|web|wasm|apk|all]...`

- Domyślnie `all` (= linux web wasm apk). Można podać kilka celów, powtórzenia są usuwane. Wszystkie buildy w trybie
  debug, równolegle, z tabelą `cel / wynik / czas / artefakt (rozmiar)`, wierszem `razem` i pełnym logiem tylko celów
  z błędem. Kody wyjścia jak w `check.sh`.
- Po udanym buildzie skrypt sprawdza, czy główny plik wynikowy istnieje i nie jest pusty. Daty pliku nie sprawdza,
  bo build przyrostowy bez zmian zostawia stary plik. Pierwsza wersja sprawdzała datę i dawała fałszywy błąd, poprawione.

### Równoległe buildy w jednym katalogu: znalezione problemy i rozwiązania

1. **web i wasm nadpisywały się nawzajem.** Oba domyślnie piszą do `build/web`. Test: dwa razy równolegle
   `flutter build web --debug` i `flutter build web --debug --wasm` z tym samym `-o`. Oba kończyły się kodem 0,
   ale w drugim przebiegu katalog był niespójny: `flutter_bootstrap.js` z buildu JS (`compileTarget: dart2js`),
   a obok przeterminowany `main.dart.wasm` z buildu wasm. Jeden z wyników ginie po cichu.
   **Rozwiązanie:** wasm buduje się do `build/web-wasm`, web do `build/web`.
2. **Każdy `flutter build` robi własne `pub get`.** W pierwszym przebiegu `apk` rozwiązywał zależności od nowa
   („Resolving dependencies… Got dependencies!”), równolegle z innymi buildami czytającymi
   `.dart_tool/package_config.json`. Ten wyścig ani razu nie zepsuł buildu, ale może.
   **Rozwiązanie:** jedno `flutter pub get` na początku, potem każdy build z `--no-pub`. Dla `build web` i `build apk`
   flaga jest ukryta w `-h`, ale działa (sprawdzone).
3. Linux (CMake w `build/linux`), Gradle (`build/app`, `android/.gradle`) i web (`.dart_tool/flutter_build/<hash>`,
   hash zależy od konfiguracji) mają osobne katalogi pośrednie. Blokadę startową SDK
   („Waiting for another flutter command to release the startup lock”) flutter zwalnia po starcie, więc buildy tylko
   chwilę na siebie czekają.

Po tych zmianach `all` przeszło 6 razy na 7 (2 zimne po `flutter clean`, 4 ciepłe). Jedyny błąd (`linux` w ciepłym
przebiegu) dawała moja pierwsza kontrola daty artefaktu, a nie równoległość. Po poprawce kontroli wszystkie przebiegi przeszły. Artefakty są poprawne: `unzip -t` na APK
bez błędów (`libflutter.so` dla 3 ABI i `kernel_blob.bin`), `build/web` ma tylko `main.dart.js`, `build/web-wasm` ma
`main.dart.wasm` i `main.dart.mjs`. Binarka Linux ma wszystkie biblioteki (`ldd`) i działała 8 s na własnym Xvfb `:97`.

### JDK dla apk (problem środowiska pc-test)

Domyślna `java` w PATH to OpenJDK 25 w wersji samego JRE (bez `javac`), a `JAVA_HOME` jest puste. `flutter build apk`
padał na tym: `Toolchain installation '/usr/lib/jvm/java-25-openjdk-amd64' does not provide the required capabilities:
[JAVA_COMPILER]`. Jest też pełny JDK 21 (`/usr/lib/jvm/java-21-openjdk-amd64`). Skrypt wybiera pełny JDK tylko dla celu
apk i tylko wtedy, gdy `JAVA_HOME` nie jest ustawione, `flutter config` nie ma `jdk-dir`, a obok `java` z PATH nie ma
`javac`. Wtedy bierze pierwszy JDK z `/usr/lib/jvm` z `javac` (najpierw 21, potem 17, potem dowolny) i wypisuje to w logu.
Ustawień globalnych nie zmieniałem. Trwałe rozwiązanie dla właściciela maszyny: `flutter config --jdk-dir
/usr/lib/jvm/java-21-openjdk-amd64` albo pakiet `openjdk-25-jdk`.

### `analysis_options.yaml`

- `strict-casts`, `strict-inference`, `strict-raw-types`. Działanie sprawdziłem tymczasowym kodem (potem cofniętym):
  `invalid_assignment` z `dynamic`, `strict_raw_type`, `inference_failure_on_untyped_parameter`, `unawaited_futures`.
- Ponad `flutter_lints` dochodzi ok. 60 reguł w trzech grupach (asynchroniczność, typy i deklaracje, styl i porządek)
  plus kilka flutterowych. Są wśród nich wszystkie wymagane: `unawaited_futures`, `prefer_final_locals`, `avoid_print`,
  `directives_ordering`, `always_declare_return_types`. Poza tym m.in. `avoid_dynamic_calls`, `type_annotate_public_apis`,
  `cancel_subscriptions`, `only_throw_errors`, `prefer_single_quotes`, `always_use_package_imports`,
  `use_build_context_synchronously`, `omit_obvious_local_variable_types`, `comment_references`, `eol_at_end_of_file`.
- Analiza pomija też `**/build/**`, `**/*.g.dart` i `**/*.freezed.dart`.
- Obecny kod przechodzi bez żadnego `ignore`. Jedyna zmiana to kolejność importów w `test/widget_test.dart`
  (`directives_ordering`: `package:flutchat` alfabetycznie przed `package:flutter`).

## Wyniki testów

### Bramka na czystym repo

```
krok                     wynik       czas  uwagi
pub get (flutter)        OK         0.3 s
format                   OK         0.1 s
analyze                  OK         8.0 s
test flutchat [flutter]  OK         5.7 s
OK: wszystkie kroki przeszły.            exit=0
```

### Bramka przy celowych usterkach (każda osobno, potem `git checkout`)

| Usterka | Wynik | Kod |
|---|---|---|
| `void   f( ) {}` dopisane do testu | `format BŁĄD`, log: `Changed ./test/widget_test.dart`, reszta OK | 1 |
| `print(1);` w funkcji w teście | `analyze BŁĄD`, log: `info • Don't invoke 'print'… • avoid_print`, reszta OK | 1 |
| `find.text('2')` zamiast `'1'` | `test flutchat [flutter] BŁĄD`, pełny log testu, reszta OK | 1 |
| zły argument | komunikat i pomoc | 2 |

### Workspace (tymczasowy projekt w `mktemp -d`, potem usunięty)

Projekt: aplikacja Flutter z `workspace: [packages/*]`, `packages/core` (czysty Dart, `test` + test z tagiem `live`),
`packages/ui` (Flutter, test + test z tagiem `golden`, który zawsze pada), kopia `check.sh` i `analysis_options.yaml`.

| Przypadek | Wynik |
|---|---|
| domyślnie | 3 pakiety; `wsapp` POMIN. (brak `test/`), `core [dart]` OK, `ui [flutter]` OK; exit 0 |
| `--live` | `test core (packages/core) [dart]` BŁĄD (test live się uruchomił); exit 1 |
| `--golden` | `test ui (packages/ui) [flutter]` BŁĄD (test golden się uruchomił); exit 1 |
| `print` w `packages/core/lib` i `packages/ui/lib` | `analyze` BŁĄD z oboma plikami: analiza z katalogu głównego obejmuje `packages/*` |
| w pakiecie głównym tylko test z tagiem `golden` | `test wsapp [flutter]` OK, uwaga „brak testów po filtrach tagów” (kod 79) |
| zepsuty `pubspec.yaml` | `pub get` BŁĄD, `format` wykonany, analiza i testy POMIN.; exit 1 |

### `tool/build.sh all`

Czasy zależą od obciążenia: inni agenci pracowali równolegle na tej samej maszynie (28 rdzeni, 30 GB RAM).

| Przebieg | pub get | linux | web | wasm | apk | razem |
|---|---|---|---|---|---|---|
| zimny po `flutter clean`, równolegle (1) | 0.3 s | 7.2 s | 19.0 s | 14.5 s | 14.7 s | **19.3 s** |
| zimny po `flutter clean`, równolegle (2, wersja końcowa) | 0.3 s | 7.3 s | 16.3 s | 14.9 s | 34.7 s | **35.0 s** |
| zimny po `flutter clean`, kolejno (`build.sh <cel>` po kolei) | 4× ~0.3 s | 5.5 s | 13.8 s | 10.1 s | 12.1 s | **~42 s** |
| ciepły, równolegle (typowo, 3 przebiegi) | 0.2 s | 1.2–1.4 s | 12.2–12.4 s | 1.1–1.3 s | 1.9–3.2 s | **12.6 s** |
| ciepły, równolegle, maszyna obciążona przez innych agentów | 0.3 s | 3.2 s | 28.4 s | 2.5 s | 27.6 s | **28.8 s** |

Wszystkie przebiegi kończyły się `OK` i kodem 0. Rozmiary: linux 86M, web 47M, wasm 54M, apk 144M (debug).
Pierwszy w ogóle build apk (Gradle bez cache dla tego worktree) trwał 61 s.
Ciepły `web` zawsze kompiluje dart2js od nowa (~12 s), więc to on wyznacza czas ciepłego `all`.

Ścieżka błędu: `int x = "a";` dopisane tymczasowo do `lib/main.dart` (potem `git checkout`). `build.sh linux web` dał
`linux BŁĄD`, `web BŁĄD`, pełne logi z błędem kompilacji i exit 1. Nieznany cel daje exit 2.

## Decyzje

- **Analiza raz z katalogu głównego**, a nie osobno dla każdego pakietu: analizator i tak obejmuje podkatalogi z własnymi
  `analysis_options.yaml`, a jedno wywołanie jest szybsze. Sprawdzone na workspace.
- **Testy: jeden krok na pakiet**, wszystkie równolegle. Tabela pokazuje, który pakiet padł.
- **Kod 79 jako OK**: pakiet z samymi testami `live`/`golden` nie może blokować bramki. W tabeli jest uwaga.
- **`format` przez `find`, nie `git ls-files`**: obejmuje nowe, jeszcze niedodane pliki i działa poza gitem (CI, mktemp).
- **Testy golden** z `--golden` tylko się uruchamiają, bez `--update-goldens`. Aktualizacja wzorców ma być świadoma.
- **Reguły odrzucone**:
  - `discarded_futures`: dużo szumu w callbackach Fluttera, np. `onPressed: () => Navigator.push(...)`.
  - `close_sinks`: fałszywe alarmy.
  - `require_trailing_commas`: kłóci się z nowym stylem formatera.
  - `lines_longer_than_80_chars`: formater pilnuje kodu, a reguła łapie długie URL-e w stringach.
  - `prefer_expression_function_bodies`, `diagnostic_describe_all_properties`: zbyt pedantyczne.
  - `prefer_relative_imports`: sprzeczna z wybraną `always_use_package_imports`.
  - `unnecessary_await_in_return`, `use_if_null_to_convert_nulls_to_bools`: przestarzałe w tym SDK.
  - `omit_obvious_property_types`: niezgodna z `type_annotate_public_apis`.
  - `sort_pub_dependencies`: obecny `pubspec.yaml` jej nie spełnia, a jest poza moim zakresem. Warto ją włączyć po
    posortowaniu zależności.
- **Wybór JDK w `build.sh`** zamiast zmiany konfiguracji maszyny (opis wyżej).
- Wspólne funkcje (`run_step`, tabela) są skopiowane w obu skryptach, a nie w osobnej bibliotece: zakres plików obejmował
  tylko `tool/check.sh` i `tool/build.sh`.

## Czego nie zrobiono / uwagi dla innych

- **Integracja**: kod pisany równolegle przez innych agentów pod starym `analysis_options.yaml` może nie przejść
  nowych reguł. Najczęściej: `always_use_package_imports`, `prefer_single_quotes`, `directives_ordering`,
  `strict-inference`, `avoid_dynamic_calls`. Po scaleniu trzeba uruchomić `tool/check.sh` i poprawić kod, nie reguły.
- **Tagi**: kto używa tagów `live`/`golden`, powinien je zadeklarować w `dart_test.yaml` pakietu, bo inaczej
  `package:test` ostrzega o niezadeklarowanych tagach. `dart_test.yaml` jest poza moim zakresem.
- Workspace: główny `analysis_options.yaml` dołącza `package:flutter_lints`, więc w workspace ten pakiet musi być
  w zależnościach któregoś członka (wspólny `package_config.json`). W teście był, bo zależy od niego aplikacja główna.
- Nie ma celów iOS/macOS/Windows: nie da się ich zbudować na Linuksie, a zlecenie ich nie obejmowało.
  `build.sh` łatwo rozszerzyć o kolejne gałęzie `case`.
- `shellcheck` nie jest zainstalowany. Sprawdziłem tylko `bash -n` i ręcznie wszystkie ścieżki opisane wyżej.
- Licencje Android SDK nie są zaakceptowane (`flutter doctor`), ale build debug apk tego nie wymaga.
