# Fonty zapasowe dla web

Silnik Fluttera w przeglądarce nie widzi fontów systemu. Znaki spoza fontów aplikacji (emoji)
i font domyślny Roboto pobiera spod `fontFallbackBaseUrl`. Domyślnie to `https://fonts.gstatic.com/s/`,
a `web/flutter_bootstrap.js` kieruje go tutaj, więc aplikacja nie łączy się z serwerami Google.

Ścieżki są takie, jakich oczekuje silnik Fluttera 3.50.3 (`font_fallback_data.dart` i `canvaskit/fonts.dart`
w `bin/cache/flutter_web_sdk`). Po zmianie wersji Fluttera trzeba je sprawdzić; robi to test
`test/web/web_fonts_test.dart`. Pliki pobrano z `https://fonts.gstatic.com/s/` pod tymi ścieżkami.

- `notocoloremoji/v39/…{0..9}.woff2`: Noto Color Emoji (Google), podzielony na części jak w Google Fonts.
  Licencja: SIL Open Font License 1.1, treść w [LICENSE-NotoColorEmoji.txt](LICENSE-NotoColorEmoji.txt).
- `roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2`: Roboto Regular (Google), font domyślny silnika.
  Licencja: Apache 2.0, treść w [LICENSE-Roboto.txt](LICENSE-Roboto.txt).

Innych pism (np. chińskiego, arabskiego) tu nie ma: znaki spoza Inter i emoji pokazują się jako puste prostokąty.

Sumy SHA-256 są w `SHA256SUMS`. Sprawdzenie: `cd web/fonts && sha256sum -c SHA256SUMS`.
