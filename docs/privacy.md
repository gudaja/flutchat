# flutchat privacy policy

[Polski](prywatnosc.md)

> **Draft.** Places marked **[OWNER TO FILL IN: …]** must be completed by the project owner
> before the policy is published or submitted to an app store. The technical parts describe the
> code as of December 2026 and were checked in the source; if the code changes, this document must
> change with it.

**Who is responsible:** **[OWNER TO FILL IN: name of the person or organisation publishing the
app, and a way to contact them about privacy that is not a public issue tracker]**

**Effective date:** **[OWNER TO FILL IN]**

## In short

flutchat is an unofficial client for Rocket.Chat servers. It has no server of its own: everything
you write goes to the Rocket.Chat server you sign in to, which is run by your organisation or
community, not by the flutchat project. The app contains **no analytics, advertising, tracking,
crash reporting or push services**, and the project does not receive any data from it.

Your Rocket.Chat server's own privacy policy covers what happens to your messages and account
there. Ask the server administrator about it.

## What the app connects to

### Your Rocket.Chat server

The app talks to the server address you enter (REST and WebSocket), for sign-in, rooms,
messages, files, avatars, custom emoji, notification sounds and settings. If the server is set up
to serve files from a CDN (`CDN_PREFIX`), files come from that address, and the app sends your
sign-in cookie only to the server and that CDN.

If you type a single word instead of an address (for example `acme`), the app treats it as
`https://acme.rocket.chat`, which is a server hosted by Rocket.Chat.

### Other addresses, automatically

Messages may point to content on other websites. The app downloads some of it **without you
tapping anything**, as soon as the message is on screen. Those websites then see your IP address
and the time, like any website you open. The app never sends them your sign-in data.

- **Link preview images.** Your server fetches the page title and description; the app then loads
  the preview image directly from the website. Turning on "Collapse media by default" in the
  preferences stops this.
- **Images in attachments** added by integrations, bots or webhooks with an address on another
  website, and their author icons. Images are subject to the "Download automatically" setting (default: always); author icons are not.
- **Images in Rocket.Chat app blocks** (UIKit) and in slash-command previews (for example a GIF
  search app on your server).
- **The first frame of videos** hosted elsewhere, when automatic media download allows it.
- **Redirects:** when your server redirects an avatar or file to another website, the app follows
  the redirect without sending your sign-in data.
- If you turned on the **local archive**, attachments are also downloaded in the background (not
  on mobile data).

Images written in Markdown (`![](address)`) are not loaded; they are shown as links.

### Other addresses, only when you choose

- **Links** you tap open in your system browser. If a link's text shows a different website than
  where it really leads, the app warns you first.
- **Video conferences** open the link your server's conference provider (Jitsi, Pexip,
  BigBlueButton…) returns, in your browser.
- **Sign-in with an external provider** (OAuth, SAML) opens your server's sign-in page, which
  passes you on to the provider (for example Google, GitHub or your company's identity service).
  On Android, iOS and macOS this uses the system browser; on Linux and Windows a separate sign-in
  window. On Linux the sign-in window's data is cleared after each attempt; on Windows it is not.
- **An avatar from an address** you type in your profile is previewed by downloading it from that
  address.
- **Images from other addresses in a Markdown document preview**: the app first shows only the
  address and downloads the image only after you click "Show image".
- **Help links** such as the formula (KaTeX) help page, and the server version warning's link
  (provided by your server).

### What the app does not connect to

No analytics or advertising services, no crash reporting, no Firebase or other push services,
no update checks (the server version check uses only your server's own data), no font services
(fonts are bundled), no maps or location services. The project has no server that receives data
from the app.

The operating system may make its own connections (for example connectivity checks, or the
system browser's certificate checks); those are outside the app. The app reads only the network
type from the system (for example "mobile data") to decide about automatic downloads.

## What the app stores on your device

| What | Where | Protection |
|---|---|---|
| Sign-in token, user ID and server address for each account | System secret store: Android Keystore, Apple Keychain, Secret Service on Linux (GNOME Keyring, KWallet…); on Windows, files encrypted with a key kept in the Windows Credential Manager; in the browser, encrypted local storage. On Linux without a Secret Service they are kept only in memory until the app closes | Encrypted by the system |
| End-to-end encryption private key (and the generated E2E password until you confirm you saved it) | System secret store | Encrypted by the system |
| App lock: a salted hash of the PIN (never the PIN itself), timeout, failed attempts, whether fingerprint/face unlock is on | System secret store | Encrypted by the system. Fingerprints and face data never reach the app: the system only answers whether the check passed |
| Client certificates for servers that require them | System secret store | Encrypted by the system |
| Each account's database key, when you turn on "Encrypt the message database" (random 256 bits, separate per account) | System secret store, never in a file | Encrypted by the system |
| Rooms, messages (including the **decrypted text of end-to-end encrypted messages**), users, drafts, pending uploads, server settings, search index, the list of downloaded files (file name, also from encrypted rooms, file address on the server, where it was saved, state and time, and for files from encrypted rooms the file key needed to retry) | One SQLite database per account, in the app's data folder (Linux: `~/.local/share/flutchat/bazy/`; Windows: `%APPDATA%\flutchat\bazy`; Android, iOS, macOS: app-private storage; browser: site storage) | **Not encrypted** by the app by default. With "Encrypt the message database" on in Preferences (one setting for all accounts; not in the browser and not on Linux without a Secret Service) the whole file, journals (`-journal`, `-wal`) included, is encrypted (SQLite3 Multiple Ciphers, ChaCha20-Poly1305) with a key from the secret store; when switching, the app writes a new copy next to it, verifies it and only then replaces the file. Deleted messages are overwritten in the file (`secure_delete`). The file name encodes the server address and user ID |
| Settings: theme, language, font size, account order, last opened screen, media download settings, removing location from photos, accepted server certificates, window position, closing to the tray, starting with only the tray icon | App preferences (Linux: `~/.local/share/io.github.gudaja.flutchat/shared_preferences.json`; Android: app-private storage) | Not encrypted |
| Quick replies typed into a notification while the app was not running (Android, iOS) | App preferences, until the app next starts | Not encrypted |
| Downloaded images and files (cache, max. 200 MB per account) and files kept by the local archive | App cache folder (Linux: `~/.cache/flutchat/media/`; Windows: `%LOCALAPPDATA%`; Android, iOS, macOS: app-private cache) | Folder readable only by you; files from encrypted rooms stay encrypted. Database encryption does **not** cover them |
| Temporary files: voice recordings before sending, decrypted files being played | System temporary folder (app-private on phones) | Deleted after use, at sign-out and at the next start |
| Photos and videos taken with the camera or picked from the gallery (Android, iOS) | App-private temporary folder (`flutchat-capture-…`) | Deleted after sending, cancelling or removing them from the send dialog; leftovers (for example after a crash) at the next start once they are 7 days old |
| Copies of photos and videos without location, before sending (when "Remove location from photos and videos" is on; not in the browser, where the copy stays in memory) | System temporary folder, app-private on phones (`flutchat-capture-clean-…`) | Deleted after sending, cancelling, removing from the upload list and at sign-out; leftovers after a crash at the first upload after the next start |
| Files you open in another app on the phone (Android, iOS), and on computers files opened from the preview screen, **including decrypted files from encrypted rooms** | Phone: app-private cache folder (`flutchat-open`); computer: system temporary folder (`flutchat-open`) | Deleted at sign-out and at the next start of the app; the system may delete them earlier. The other app gets read-only access to that one file and may keep its own copy |
| "Start with the system" entry (desktop, only if you turn it on) | Linux: `~/.config/autostart/io.github.gudaja.flutchat.desktop`; Windows: the `Run` key in the user's registry; macOS: Login Items | Removed when you turn the option off. Uninstalling does not remove it on Linux and Windows: turn the option off first |
| Files shared into the app from other Android apps | App-private storage excluded from backup | Deleted after sending or cancelling, at the latest after 24 hours |
| Files and archive exports you save | Where you choose | Archive exports are always password-encrypted; the app never deletes what you saved |

The app writes **no log files and no crash dumps**. Its diagnostic messages go only to the
developer console (`adb logcat`, terminal) and do not contain tokens or addresses by design.

**Device backups:** on Android, the app's data is excluded from cloud backup and device-to-device
transfer.

**Location in photos:** a photo or video may contain the place it was taken (GPS) if the camera
saves it. By default the app removes it before sending (Preferences → Sending photos and videos →
"Remove location from photos and videos"; a change applies from the next file). This covers every
way of sending: camera, gallery, file picker, drag and drop, paste, sharing from another app, the
browser and retrying from the queue; in an encrypted room the location is removed before
encryption. The app sends a copy; the original on your device is never changed. Image and sound are
not re-encoded: only metadata changes, and the file keeps its length. The location is always removed
from a picture used as an avatar (yours or a room's), even with the setting off.

Removed: GPS coordinates in EXIF (JPEG, TIFF, HEIC/AVIF, PNG, WebP, including the thumbnail and
extra images inside the file), location properties in XMP (extended XMP too) together with city,
region, country and shot location, the location fields in IPTC, the location entries in MP4, MOV
and 3GP videos (`©xyz`, `loci`, QuickTime location keys) and timed metadata tracks that record a
route, and in motion photos also the location in the attached video. Other metadata stays, among
others the camera model and serial number, date and time, orientation, colour profile and other
QuickTime keys; emptied IPTC fields stay as spaces. A file with no location is sent byte for byte
(also when it only has an empty GPS directory or empty place fields in XMP). Not recognised and
kept: place names in the camera maker's private notes (for example Panasonic, Nikon, Samsung) and
location in camera raw files with their own layout (for example CR3).

If the app finds a location but cannot remove it (for example an unknown or damaged file layout, a
GIF with XMP metadata, UTF-16 XMP, a location tag in an MKV or WebM video, or a route track in a
fragmented video), it does not send the file and shows a message with a "Send with location"
button; only then does the file go out with its location, and only after you choose so. With the
switch off, photos and videos are sent as they are. Do not count on the system: some Android
versions hide the location from apps without the "media location" permission, which this app does
not ask for, but a photo picked through the system file window arrives with the location intact.
Rocket.Chat servers also have their own setting that strips EXIF metadata from uploaded images (not
videos); whether it is on is up to the server's administrator.

**File preview:** the content of a file shown on the preview screen (text, code, Markdown) is kept in
memory only. A file downloaded for the preview goes to the same cache as other downloaded files (a
file from an encrypted room stays encrypted and is decrypted only in memory). Previews are not added
to the list of downloaded files.

**The list of downloaded files** covers all accounts and survives a restart. Removing an entry does
not delete the file; the app deletes a file from disk only after you confirm. An account's entries
are removed at sign-out together with the account's database. With database encryption on, the list
is encrypted with it.

**Clipboard:** the app writes to the clipboard only when you copy something (a message, a code, an
invite link, two-factor backup codes, your E2E password) and does not clear it afterwards. It reads
the clipboard only when you paste.

**Notifications** show the sender and the message text, also for encrypted rooms (decrypted on the
device), unless you turn on "Hide notification content". With the app lock on, content is always hidden.

## Signing out and removing data

Signing out of an account deletes, on the device: the account's database file (with the account's list of downloaded files) and its database key,
its end-to-end encryption keys, its cached and archived files, temporary files, the stored sign-in,
and some per-account settings. Some settings stay until you uninstall the app or clear its data: the
per-server theme choices, accepted certificates and client certificates, the app lock, the database
encryption choice, the last used server, and dismissed version warnings. Files and exports you saved
yourself are not touched.

Uninstalling the app (or "clear data" on Android) removes everything the app stored in its own
folders. On Linux and Windows, delete the folders listed above.

Your data on the Rocket.Chat server is not deleted by signing out; that is governed by your
server. If the server allows it, you can delete your account from the app's profile settings.

## Permissions

Android permissions in the app's manifest (including those added by libraries):

- **Microphone** (`RECORD_AUDIO`): only for voice messages, while you record.
- **Notifications** (`POST_NOTIFICATIONS`, `VIBRATE`): to show new messages.
- **Network** (`INTERNET`, `ACCESS_NETWORK_STATE`): to talk to your server and to know whether
  you are on mobile data.
- **Biometrics** (`USE_BIOMETRIC`, and `USE_FINGERPRINT` added by the AndroidX library for
  Android 8 and older): only if you turn on fingerprint/face unlock of the app lock.
- **Launcher badge permissions** of several phone makers (Samsung, Huawei, Honor, Sony, HTC,
  vivo…), added by the badge library: only to show the unread count on the app icon.

Files and photos need no permission: the app gets only the files you pick in the system dialog,
paste, drop or share into it. Photos and videos are taken by the system camera app, so the app
does not hold the camera permission on Android. The app does not ask for location, contacts,
the camera or storage access. The storage, media and package-install permissions that the file
opening library would add are removed from the manifest.

On iOS the app asks for the camera (photos and videos to send), the microphone (voice messages
and the sound of recorded videos) and Face ID (only if you turn on face unlock).

## Children

**[OWNER TO FILL IN: statement for app stores, e.g. that the app is not directed at children; the
age rules of each server are up to its operator.]**

## App store declarations

**[OWNER TO FILL IN when publishing: Google Play "Data safety", Apple "App Privacy" and similar
forms. Based on the facts above: the developer collects no data; data is sent to the server the
user chooses; data is encrypted in transit when the server uses HTTPS (the app also allows
plain `http://` addresses and warns about them).]**

## Changes

**[OWNER TO FILL IN: how changes to this policy are announced, e.g. in the repository history and
release notes.]**
