# Pliki PDF do testów

Pozostałe dokumenty testowe składa w pamięci `test/preview/pdf/pdf_samples.dart`. Tu leży tylko
dokument zaszyfrowany, bo szyfrowania nie ma w tym generatorze.

- `password-aes256.pdf`: jedna strona z `samplePdf` (wiersze „Tajny dokument” i „Haslo
  zadzialalo”), zaszyfrowana AES-256 (R6). Hasło użytkownika `kiwi-47`, właściciela
  `wlasciciel-47`. Hasła są testowe, nie są sekretem. Polecenie:

  ```sh
  mutool clean -E aes-256 -U kiwi-47 -O wlasciciel-47 plain.pdf password-aes256.pdf
  ```
