# Font Inter

Pliki TTF pochodzą z oficjalnego wydania Inter 4.1 (autor: Rasmus Andersson):
`https://github.com/rsms/inter/releases/download/v4.1/Inter-4.1.zip`, katalog `extras/ttf/`.
Licencja: SIL Open Font License 1.1. Pełna treść jest w pliku [LICENSE-Inter.txt](LICENSE-Inter.txt) (`LICENSE.txt` z archiwum).
Font wolno dołączać do aplikacji i rozpowszechniać razem z nią. Nie wolno sprzedawać samego fontu.

Suma SHA-256 archiwum: `9883fdd4a49d4fb66bd8177ba6625ef9a64aa45899767dde3d36aa425756b11e`.
Jest zgodna z niezależnym wpisem w Homebrew (`Casks/font/font-i/font-inter.rb`, wersja 4.1).
Sumy plików w repo są w `SHA256SUMS`. Sprawdzenie: `cd packages/rc_ui/fonts && sha256sum -c SHA256SUMS`.

Grubości: 400 Regular, 500 Medium, 600 SemiBold, 700 Bold, 800 ExtraBold. Odpowiadają skali typografii
z `docs/design/tokens.json`. Oryginał używa wersji zmiennej. Statyczne pliki dają w testach golden
ten sam wynik na każdej maszynie.

# Font ikon Rocket.Chat

`RocketChatIcons.ttf` powstaje z paczki npm `@rocket.chat/icons` 0.53.0 (Rocket.Chat Technologies Corp.):
`https://registry.npmjs.org/@rocket.chat/icons/-/icons-0.53.0.tgz`, plik `dist/font/rocketchat.ttf`.
Licencja: MIT, treść w [LICENSE-RocketChatIcons.txt](LICENSE-RocketChatIcons.txt) (plik `LICENSE` z repo Rocket.Chat 9.1.2).
Licencja nie obejmuje znaków towarowych, dlatego z fontu wycięto znaki Rocket.Chat i innych firm.
Font i stałe `RcIcons` generuje `tool/gen_icons.py <rozpakowana paczka>`; tam jest też lista wyciętych ikon.
