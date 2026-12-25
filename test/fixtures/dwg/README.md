# Rysunki DWG do testów

- `BLOCKVISIBILITYPARAMETER.dwg` (AutoCAD 2018, AC1032) i jego bliźniak
  `BLOCKVISIBILITYPARAMETER.dxf` (ten sam rysunek zapisany jako DXF tekstowy) pochodzą
  z projektu [ACadSharp](https://github.com/DomCR/ACadSharp), katalog
  `samples/dynamic-blocks`, commit `cde4339bffae054d426d0ed0479acb798572a4cd`. Licencja MIT
  (Albert Domenech), tekst w `assets/licenses/LICENSE-ACadSharp.txt`.

  Plik DWG jest bez zmian (w informacjach o pliku zostaje login autora próbki, tak jak
  w repozytorium ACadSharp). W pliku DXF usunięta jest ścieżka lokalna z obiektu XRECORD
  (zostaje sama nazwa pliku) i wartość `$LASTSAVEDBY`; żadna z nich nie wpływa na rysunek.

Test `test/preview/drawing/dwg_adapter_test.dart` buduje z obu plików rysunek i porównuje
warstwy, przestrzenie, liczby elementów, granice i geometrię. Sześć próbek
`sample_AC10xx.dwg` (po ok. 1 MB) porównuje narzędzie `tool/dwg_dxf_compare.dart`; plików nie
ma w repozytorium.
