## What and why

<!-- What changes for the user or the code, and why. Link the issue or backlog item (e.g. MSG-07). -->

## How it was tested

- [ ] `tool/check.sh` passes
- [ ] `tool/check.sh --golden` passes (needed when anything looks different; changed images checked by eye)
- [ ] `tool/check.sh --live` passes (needed for network features; which server version?)
- [ ] Every behaviour change has a test that fails without it

Platforms where the change was run by hand:

- [ ] Linux
- [ ] Web (browser: )
- [ ] Android (emulator or phone: )
- [ ] Windows / macOS / iOS

## Checklist

- [ ] Colors, text styles and sizes only from the theme; no new `rc-token-ok` / `rc-kierunek-ok` exceptions without a reason
- [ ] Works right-to-left and with 200% text; new controls have screen-reader labels
- [ ] New texts in `app_pl.arb` and `app_en.arb`, generated files committed
- [ ] No new dependencies (or discussed in an issue first)
- [ ] No real names, addresses, tokens or private paths in code, tests, screenshots or logs

## Screenshots

<!-- For visual changes: before and after, light and dark theme. Made-up data only. -->
