# flutchat

[Polski](README.pl.md)

flutchat is an **unofficial** [Rocket.Chat](https://www.rocket.chat/) client written in Flutter.
It is not made, endorsed or supported by Rocket.Chat Technologies Corp. and has no connection
to it. "Rocket.Chat" is used here only to say which server the app talks to.

The app connects to a Rocket.Chat server you already use (tested against Rocket.Chat 9.1.2) and
keeps its own local copy of your rooms and messages, so search and history also work offline.

| Desktop, light theme | Phone, dark theme | Sharing from another app |
|---|---|---|
| ![Room list and a conversation on a desktop window](docs/zrzuty-aplikacji/komputer-rozmowa-jasny.png) | ![A conversation on a phone-sized window in the dark theme](docs/zrzuty-aplikacji/telefon-rozmowa-ciemny.png) | ![The "Share" sheet with a link from another app](docs/zrzuty-aplikacji/telefon-udostepnianie.png) |

The screenshots come from a test with made-up people and rooms
(`test/zrzuty/zrzuty_aplikacji_golden_test.dart`); the app is shown in Polish.

**Status:** under development, no released builds yet. **License:** [MIT](LICENSE).
Bundled libraries, fonts and icons keep their own licenses (listed on the About screen; native
libraries: [docs/licencje-natywne.md](docs/licencje-natywne.md)).

## What works

Everything below was checked against a Rocket.Chat 9.1.2 test server, mostly on Linux and in
Chrome. The details are in the reports in [docs/raporty](docs/raporty) and in the checklist in
[docs/BACKLOG.md](docs/BACKLOG.md) (in Polish).

- Signing in with a password, two-factor codes (TOTP), OAuth providers configured on the server,
  registration, password reset, invite links, several servers and accounts at once.
- Room list (channels, private groups, direct messages, teams, discussions), directory, room info
  and moderation tools for room owners.
- Messages: Markdown, code, KaTeX, mentions, emoji, reactions, threads, quotes, forwarding,
  edit, delete, pins, stars, link previews, slash commands, Rocket.Chat app blocks (UIKit),
  drafts, an offline send queue. Read receipts are not implemented.
- Files: images, video and audio playback, voice messages, upload queue that survives restarts,
  pasting images from the clipboard, drag and drop on desktop. On Android and iOS the attach
  button also takes a photo or video with the system camera app or picks from the photo
  gallery; downloaded files open in another app on the phone (on desktop: the system default
  app).
- End-to-end encryption (E2EE) for messages and files, in the same format as the official web
  client.
- Local full-text search across all rooms (also encrypted rooms and offline) and an optional
  local archive that keeps messages the server deletes under a retention policy.
- Notifications while the app is running (system notifications on Linux, Android and the web),
  unread badge, tray icon on desktop. On desktop, closing the window hides it to the tray (can be
  turned off), and the app can start with the system, optionally with only the tray icon.
- PIN app lock with optional fingerprint/face unlock (Android, iOS, macOS, Windows; the PIN
  always works too), light, dark, high-contrast and custom themes (also per server), keyboard
  navigation, screen-reader labels, right-to-left languages. Languages: Polish and English.
- Android: the app shows up in the system "Share" list for text, links and files.
- Video conferences through the provider configured on the server (Jitsi, Pexip, BigBlueButton…);
  the call opens in the browser.

## Platforms

| Platform | State |
|---|---|
| Linux (x64) | Main development platform. Built and run on Ubuntu, used in live tests. |
| Web | Built (JavaScript and WebAssembly). Run in Chrome only; Firefox and Safari were never tried. |
| Android | Release build run on an Android 14 emulator (x86_64). Never run on a physical phone. |
| Windows | Debug build compiles in CI. **Never run.** |
| macOS | Debug build compiles in CI. **Never run.** |
| iOS | Debug build compiles in CI without signing. **Never run.** |

Nothing is promised for platforms that were never run.

### Permissions

The app asks for a permission only when the feature is first used.

| Permission | Platform | Used for |
|---|---|---|
| Notifications | Android 13+ | System notifications about messages |
| Microphone | Android, iOS, macOS | Voice messages; sound of videos recorded with the camera (iOS) |
| Camera | iOS | Taking a photo or video to send. On Android the system camera app takes it; the app itself does not hold the camera permission |
| Photo library | iOS 13 and older | Picking photos and videos (newer systems use a picker without a permission) |
| Biometrics (fingerprint, Face ID) | Android, iOS | Optional unlock of the app lock |
| Start at login | Windows, macOS, Linux | Only if you turn on "Start with the system" (macOS asks in System Settings → General → Login Items) |

The Android app does not ask for storage, media or location access: files are picked and saved
through the system dialogs, and other apps get a downloaded file through a read-only link to a
single cache folder of the app.

### Camera, opening files, fingerprint and autostart by platform

| Feature | Android | iOS | Linux | Windows | macOS | Web |
|---|---|---|---|---|---|---|
| Camera, video, photo gallery in the attach menu | yes | yes | – (file picker) | – (file picker) | – (file picker) | – (file picker) |
| Open a downloaded file in another app | yes | yes | yes (default app) | yes (default app) | yes (default app) | browser download |
| Fingerprint/face unlock | yes | yes | – | Windows Hello | Touch ID | – |
| Start with the system | – | – | yes (not in Flatpak/Snap) | yes | yes (macOS 13+) | – |
| Start with only the tray icon | – | – | yes | yes | – | – |
| Close the window to the tray | – | – | yes (if the desktop has a tray) | yes | yes | – |

Only the Linux column was tried live; Android was checked with tests and a release build, the
other platforms with tests only (see
[docs/raporty/f43-aparat-pliki-odcisk-autostart.md](docs/raporty/f43-aparat-pliki-odcisk-autostart.md)).

## Known limitations

- **No push notifications.** Android and iOS only get notifications while the app keeps its
  connection to the server; there is no Firebase or APNs.
- **The on-device database is not encrypted.** Messages, including the decrypted text of
  end-to-end encrypted rooms, and the search index are stored in plain SQLite files. Use full-disk
  encryption on the device. Tokens and keys are kept in the system secret store
  (see [docs/privacy.md](docs/privacy.md)).
- **E2EE** has not been audited by anyone outside the project. Compatibility was checked with the
  official web client's format; it was not checked against the official mobile apps.
- **SAML** on Rocket.Chat 9.1 needs an Enterprise license on the server; the client side was
  tested only against a mock server. **CAS** sign-in is not supported: the server hands the token
  back only to a browser window, which a native app cannot receive.
- Fingerprint/face unlock does not notice when someone adds a new fingerprint or face to the
  device: anyone the device accepts can unlock the app. Turn it off if others have their
  fingerprints on your device. There is no fingerprint unlock on Linux and the web.
- No native audio/video calls; conferences open in the browser.
- Sharing into the app from other apps exists on Android only (no iOS share extension yet).
- On Linux, voice messages need `parecord` and `pactl` (`pulseaudio-utils`, also works with
  PipeWire through `pipewire-pulse`) and `ffmpeg`. Without a working Secret Service (GNOME
  Keyring, KWallet…) sign-ins are kept only until the app closes.
- Video frames were not shown on the Android emulator (software rendering); sound works.
- No signed release builds and no store listings yet.

## Building

### Flutter

The project pins Flutter **3.50.3** in [`.fvmrc`](.fvmrc) (Dart 3.14). With
[FVM](https://fvm.app/): `fvm install`. The scripts in `tool/` use the FVM copy when it is
installed (`~/fvm/versions/3.50.3`), otherwise `flutter` from `PATH`; you can also set `FLUTTER`
and `DART`.

```bash
git clone <repository-url> flutchat
cd flutchat
flutter pub get
```

### Linux

Packages on Ubuntu 26.04 (names may differ on other distributions):

```bash
# to build
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev \
  libsecret-1-dev libmpv-dev libwebkit2gtk-4.1-dev libsoup-3.0-dev libx11-dev libxi-dev
# to run (most come with the -dev packages above)
sudo apt install libmpv2 libwebkit2gtk-4.1-0 libsecret-1-0 gnome-keyring \
  xdg-desktop-portal xdg-desktop-portal-gtk pulseaudio-utils ffmpeg
```

What each one is for: GTK (Flutter itself), `libsecret` (secret store for tokens and keys),
`libmpv` (audio and video through media_kit), WebKitGTK and libsoup (the sign-in window for
OAuth/SAML), X11/Xi (window and tray handling), an XDG desktop portal (file pickers),
`pulseaudio-utils` and `ffmpeg` (voice recording). SQLite does not need a system package.

```bash
flutter build linux --release      # build/linux/x64/release/bundle/flutchat
flutter run -d linux               # debug run
```

### VS Code

Run `fvm use` once in the project folder (or link `.fvm/flutter_sdk` to your Flutter SDK), open the
folder and press F5. The first configuration runs on Linux; the others in the "Run and Debug" panel
use Chrome or the device chosen in the status bar.

### Android

Android SDK with platform 37, the NDK version Flutter asks for, and JDK 17 or 21 (a full JDK
with `javac`; if `java` in `PATH` is only a JRE, set `JAVA_HOME`, which `tool/build.sh` does by
itself). The first build downloads the media_kit libmpv libraries from GitHub.

```bash
flutter build apk --release
```

The release build is signed with the debug key; there is no release signing setup yet.

### Web

```bash
flutter build web --release
flutter build web --release --wasm --output build/web-wasm
```

When the web app is served from a different address (origin) than the server, the server's CORS
settings must allow it:

- In Rocket.Chat administration (Settings → General → REST API) turn on `API_Enable_CORS` and set
  `API_CORS_Origin` to the app's address or `*`. Without it the browser's preflight for signed-in
  requests (headers `X-User-Id` and `X-Auth-Token`) fails.
- Rocket.Chat 9.1 sends no CORS headers with `/api/apps/*` responses (buttons of server apps and
  their labels), whatever these settings say. From another origin these requests always fail, so
  app buttons are missing; the app asks once per account session and does not retry. To get them,
  serve the app from the server's origin, or let a reverse proxy add `Access-Control-Allow-Origin`
  to `/api/apps/` responses.

Encryption, microphone and notifications need a secure context (`https://` or `localhost`).

### Windows, macOS, iOS

Standard Flutter builds (`flutter build windows|macos|ios`). They compile in CI but have never
been run; expect problems.

- **Windows: turn on Developer Mode** (Settings → System → For developers) and restart before the
  first build. The PDF preview (pdfrx) builds PDFium through a native-assets hook that creates
  symbolic links, and without Developer Mode the build stops with an error.
- macOS and iOS: the first build downloads the PDFium xcframework from GitHub
  (`espresso3389/pdfium-xcframework`) during `pod install`.

### PDFium (PDF preview)

On Linux, Android and Windows the first build downloads a prebuilt PDFium (`bblanchon/pdfium-binaries`,
chromium/8125) from GitHub; the SHA-256 checksums are pinned in the `pdfium_dart` package. The
build needs network access once, then uses the cache in `.dart_tool/`. On the web, PDFium runs as
WebAssembly from the app's own assets (`assets/packages/pdfrx/assets/`), never from a CDN. The
licenses of PDFium and its components are in `assets/licenses/LICENSE-PDFium.txt` and on the
About screen.

### Helper script

`tool/build.sh [linux|web|wasm|apk|apk-release|all]` builds several targets in parallel (debug,
except `apk-release`) and prints a summary table.

## Tests and the quality gate

```bash
tool/check.sh            # pub get, format check, analyze (infos are errors), all package tests
tool/check.sh --golden   # also screenshot (golden) tests
tool/check.sh --live     # also tests against a live server (see below)
```

`tool/check.sh` is the same gate for people and CI. Tests tagged `live`, `live-e2e` and `golden`
are skipped unless asked for. Live tests read the server address and test password from the
environment, for example `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… tool/check.sh --live`;
end-to-end encryption tests also need `RC_E2E_URL`, `RC_E2E_ADMIN_USER` and
`RC_E2E_ADMIN_PASSWORD` for a server with `E2E_Enable=true` and skip themselves otherwise.

Golden images were made with the pinned Flutter version on Linux; other systems may render text
slightly differently.

### Test server in Docker

[`docker/rocketchat`](docker/rocketchat) holds a disposable Rocket.Chat 9.1.2 + MongoDB + Mailpit
setup (Docker Compose), with a seed script that creates test users, rooms and messages. Only for
testing: it has rate limits switched off.

```bash
cd docker/rocketchat
cp .env.example .env       # set RC_ADMIN_PASSWORD and RC_TEST_PASSWORD
RC_SSH= ./rc.sh up         # RC_SSH empty = run Docker on this computer
./rc.sh seed
```

The server is then at `http://localhost:3000`. From the Android emulator use
`http://10.0.2.2:3000`.

## Repository layout

| Path | What it holds |
|---|---|
| `lib/` | The app: screens and state (`lib/src/<feature>`), routing, translations (`lib/l10n`, `app_pl.arb` is the template) |
| `packages/rc_core` | Models, errors and interfaces shared by everything else (pure Dart) |
| `packages/rc_rest` | Rocket.Chat REST client |
| `packages/rc_realtime` | Rocket.Chat realtime (DDP over WebSocket) client |
| `packages/rc_data` | Local database (drift/SQLite), repositories, synchronisation |
| `packages/rc_e2ee` | End-to-end encryption (keys, rooms, messages, files), no UI |
| `packages/rc_ui` | Theme, components and the message renderer |
| `test/`, `packages/*/test` | Unit, widget, golden and live tests; `test/helpers` has fakes and live-session scripts |
| `integration_test/` | Desktop and web checks that need a real platform |
| `android/`, `ios/`, `linux/`, `macos/`, `windows/`, `web/` | Platform projects |
| `tool/` | Quality gate, build script, generators for theme, icons and emoji data |
| `docker/rocketchat` | Test server |
| `docs/` | Plan, backlog, research and work reports (in Polish), privacy and license notes |

The packages form a [pub workspace](https://dart.dev/tools/pub/workspaces); one `flutter pub get`
in the root covers all of them.

## Forks: use your own application ID

The app identifies itself as `io.github.gudaja.flutchat`. If you publish your own build, change it
so your app does not collide with this one (on phones two apps with the same ID cannot be
installed side by side, and on desktop they would share settings, the single-instance lock and the
notification identity). The ID appears in:

- `android/app/build.gradle.kts` (`applicationId`, `namespace`) and the Kotlin package
  `android/app/src/main/kotlin/io/github/gudaja/flutchat/` (also the `ACTION_SHARE` string in
  `ShareInChannel.kt`)
- `ios/Runner.xcodeproj/project.pbxproj` and `ios/Runner/Info.plist`
- `macos/Runner/Configs/AppInfo.xcconfig`, `macos/Runner.xcodeproj/project.pbxproj` and
  `macos/Runner/Info.plist`
- `linux/CMakeLists.txt` (`APPLICATION_ID`), `linux/runner/my_application.cc`,
  `linux/packaging/io.github.gudaja.flutchat.desktop` (rename the file too)
- `windows/runner/main.cpp`, `windows/runner/flutter_window.cpp`,
  `lib/src/notifications/local_notifications_platform.dart` (`windowsAppUserModelId`)
- tests and helper scripts that check it (`git grep io.github.gudaja.flutchat`)

Please also use your own name and icon so users can tell the apps apart.

## Contributing, security, privacy

- [CONTRIBUTING.md](CONTRIBUTING.md): code style, the quality gate, theme and accessibility rules.
- [SECURITY.md](SECURITY.md): how to report a vulnerability privately.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- [docs/privacy.md](docs/privacy.md): what the app stores and which hosts it connects to.
- [docs/licencje-natywne.md](docs/licencje-natywne.md): licenses of the bundled native libraries
  (in Polish).
