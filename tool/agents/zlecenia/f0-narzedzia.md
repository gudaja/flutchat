# f0-narzedzia: bramka jakości i skrypty budowania

Zakres plików: `tool/check.sh`, `tool/build.sh`, `analysis_options.yaml`, `test/widget_test.dart`, `docs/raporty/f0-narzedzia.md`.
Nie zmieniaj `lib/`, `pubspec.yaml`, `docker/`, `tool/agents/` ani reszty `docs/`: powstają gdzie indziej.

1. `tool/check.sh`: jedna bramka dla ludzi, agentów i CI. Kolejno `pub get`, potem równolegle: format (tylko sprawdzenie,
   bez plików generowanych `*.g.dart`, `*.freezed.dart`), `flutter analyze` z ostrzeżeniami i infami jako błędem, testy.
   Ma działać dla obecnego pojedynczego pakietu i później dla pub workspace z pakietami w `packages/*`: pakiety Fluttera
   testuj przez `flutter test`, czysto dartowe przez `dart test`. Testy z tagiem `live` (żywy serwer) i `golden` domyślnie
   pomijaj, włączaj flagami `--live` i `--golden`. Wynik: krótka tabela krok/wynik/czas, pełny log tylko dla kroków
   z błędem, kod wyjścia różny od zera przy każdym błędzie. Kroki się nie przerywają nawzajem.
2. `tool/build.sh [linux|web|wasm|apk|all]`: budowanie debug, `all` równolegle, z podsumowaniem i tymi samymi zasadami
   kodów wyjścia. Sprawdź, czy równoległe buildy w jednym katalogu się nie psują; jeśli tak, rozwiąż to i opisz.
3. `analysis_options.yaml`: tryby strict-casts, strict-inference, strict-raw-types i rozsądny zestaw dodatkowych lintów
   ponad `flutter_lints` (m.in. unawaited_futures, prefer_final_locals, avoid_print, directives_ordering,
   always_declare_return_types). Obecny kod ma przechodzić bez wyjątków `ignore`.
4. Sprawdź bramkę w obie strony: na czystym repo przechodzi, a przy celowo zepsutym formacie, analizie i teście (osobno,
   potem cofnij) zwraca błąd i wskazuje krok. Obsługę workspace sprawdź na tymczasowym projekcie w `mktemp -d`.
   Uruchom `tool/build.sh all` i podaj wyniki oraz czasy w raporcie.
