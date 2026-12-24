# Contributing to flutchat

Thank you for taking the time. flutchat is an unofficial Rocket.Chat client; please read
[README.md](README.md) first, especially the platform table and known limitations.

The project does not have a license yet (see the README). Until the owner picks one, it is not
settled under which terms contributions will be published; please keep that in mind before you
send larger changes.

## Before you start

- Look for an existing issue, or open one, for anything bigger than a small fix, so we can agree
  on the approach first. Security problems go through [SECURITY.md](SECURITY.md), not issues.
- The plan and the feature checklist are in [docs/PLAN.md](docs/PLAN.md) and
  [docs/BACKLOG.md](docs/BACKLOG.md) (in Polish); each item has an ID such as `MSG-07` that you
  can mention in issues and pull requests.
- Code comments, commit messages and project docs are in Polish so far. Contributions in English
  are welcome.

## Setup

Use the Flutter version pinned in [`.fvmrc`](.fvmrc) (with FVM: `fvm install`). System packages
for each platform are listed in the README. Then:

```bash
flutter pub get
tool/check.sh
```

## The quality gate: `tool/check.sh`

Every change must pass `tool/check.sh` with no changes to its rules. It runs `pub get`, a format
check (`dart format`), `flutter analyze` with warnings **and infos** treated as errors, and the
tests of the app and of every package in `packages/`.

- `tool/check.sh --golden` also runs the screenshot (golden) tests. Run it when you change how
  anything looks; regenerate images with `flutter test --update-goldens --tags golden <path>` and
  look at every changed image before committing it.
- `tool/check.sh --live` also runs tests against a real server; see the README for the Docker test
  server and the environment variables.
- Do not weaken a test, a lint or a gate to make it pass. A single `// ignore: <rule>` needs a
  comment explaining why.
- Do not reformat or move code you are not changing.

## Code style

- Follow the lints in [`analysis_options.yaml`](analysis_options.yaml) (strict casts, inference
  and raw types; `flutter_lints` plus extra rules). `dart format` decides formatting.
- State lives in `flutter_bloc` cubits; navigation uses `go_router`. Look at a neighbouring
  feature in `lib/src/<feature>` and follow its structure.
- Rocket.Chat protocol code belongs in the packages (`rc_rest`, `rc_realtime`, `rc_data`,
  `rc_e2ee`), shared models in `rc_core`, reusable widgets and the theme in `rc_ui`. Screens stay
  in `lib/`.
- No new dependencies without discussing them in an issue first: every package adds license,
  maintenance and platform risk.
- Every user-visible text goes through `lib/l10n/app_pl.arb` (the template) and `app_en.arb`;
  run `flutter gen-l10n` and commit the generated files. Both files must use the same
  placeholders.
- Database schema changes need a migration and a test for it.

## Theme: no hard-coded colors or sizes

Colors, text styles, spacing, radii and shadows in widgets come only from the theme:
`RcColors.of(context)`, `RcTypography.of(context)` and `RcMetrics.of(context)` (package `rc_ui`).
Never write `Color(0x…)`, `Colors.…`, `TextStyle(fontSize: …)`, `EdgeInsets.all(8)` or similar
literals in widgets. The test `test/architektura/bez_stalych_test.dart` enforces this; the rare
justified exception needs a `// rc-token-ok: <reason>` comment and the number of exceptions is
capped. Theme tokens are generated (`tool/gen_theme.dart`); the design notes are in
[docs/design/wyglad-i-motywy.md](docs/design/wyglad-i-motywy.md).

## Text direction (right-to-left)

The layout must work left-to-right and right-to-left without changes. Use the direction-aware
variants: `EdgeInsetsDirectional`, `AlignmentDirectional`, `PositionedDirectional`,
`TextAlign.start`/`end`, `BorderDirectional`, and icons that flip where they show direction (back,
send, reply…). `test/architektura/kierunek_test.dart` checks this; the exception marker is
`// rc-kierunek-ok: <reason>` (for example code blocks and URLs, which always run left-to-right).
`test/kierunek/` has right-to-left screen tests and goldens.

## Accessibility

- Every interactive element needs a label a screen reader can read (`semanticLabel`,
  `Semantics(label: …)`), and states such as selected or expanded must be exposed.
- Tap targets: at least the platform minimum (Android 48×48 dp); text contrast: WCAG 2.2 AA in
  every built-in theme (`docs/design/kontrast.json`).
- The app must stay usable with 200% text scale, keyboard only (desktop and web), and reduced
  motion.
- `Semantics(liveRegion: …)` needs `container: true`
  (`test/architektura/obszary_na_zywo_test.dart`).
- New screens belong in the screen-wide check `test/dostepnosc/ekrany_test.dart` (labels,
  double reading, tap targets at several text scales); widget tests can also use Flutter's
  `androidTapTargetGuideline`, `labeledTapTargetGuideline` and `textContrastGuideline`.

## Tests

- Every behaviour change or bug fix comes with a test that fails without the change.
- Prefer widget and unit tests with the fakes in `test/helpers`. Tests that need a server are
  tagged `live` (or `live-e2e` for encryption) and must skip themselves when the environment
  variables are missing.
- Screenshot tests are tagged `golden`. They must not contain real names, addresses or servers;
  use `example.com` and made-up people.
- Do not commit `build/` or the `failures/` folders that failing golden tests create.

## Commits and pull requests

- Small, focused commits; one behaviour change per commit, together with its test. The message
  starts with the area, e.g. `Pokój: …` or `Room: …`, and says what changed and why.
- Fill in the pull request template: what changed, how you tested it (which platforms, live or
  not), screenshots for visual changes.
- Do not change the GitHub Actions workflows in the same pull request as a feature.

## Conduct

Everyone taking part is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).
