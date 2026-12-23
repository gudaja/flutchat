# Flutchat Test (f14)

Aplikacja testowa Rocket.Chat Apps-Engine **1.69.0** (RC 9.1.2, `@rocket.chat/ui-kit` 3.0.0) dla klienta flutchat.
Jej scenariusze są lustrem emulatora — identyfikatory (`viewId`, `actionId`, `blockId`) są w `src/ids.ts`
i nie wolno ich zmieniać bez emulatora.

Id: `fa91d12f-cc03-4e68-b491-df233a4294da`, slug `flutchat-test`.

## Pliki

- `FlutchatTestApp.ts` – klasa aplikacji: rejestracja komendy, przycisków, dostawcy wideo; obsługa akcji UIKit.
- `src/F14Command.ts` – komenda `/f14`.
- `src/views.ts` – wszystkie bloki, okna, panel i baner (`fill()` dopisuje `appId`/`blockId`).
- `src/F14VideoConfProvider.ts` – dostawca wideorozmów `f14`.
- `src/util.ts` – wysyłanie wiadomości, zapamiętywanie pokoju (persistence), `sleep`.
- `src/ids.ts` – identyfikatory.
- `i18n/pl.json`, `i18n/en.json` – opis komendy i etykiety przycisków.

## Komenda `/f14 <scenariusz>`

| scenariusz | co robi |
|---|---|
| `bloki` | dwie wiadomości od aplikacji: **1/2** bloki ze specyfikacji, **2/2** pozostałe bloki ui-kit 3.0.0 dozwolone w wiadomości (jeśli serwer odrzuci 2/2, przychodzi tekst „f14 bloki (2/2) odrzucone: …”) |
| `okno` | `openSurfaceView` (modal.open) okna `f14-form` |
| `panel` | `openContextualBarView` (contextual_bar.open) panelu `f14-bar` |
| `baner` | efemeryczna wiadomość z przyciskiem `banner_open` (1.69 nie ma powierzchni „banner” – patrz niżej) |
| `efem` | `notifier.notifyUser` – wiadomość efemeryczna z blokami i przyciskiem `open_modal` |
| inne / brak | efemeryczna pomoc |

### Bloki w `bloki`

Część 1/2 (blockId w nawiasach): section mrkdwn + accessory button `noop` (`sec_mrkdwn`); section plain_text +
fields + accessory image (`sec_plain`); section z accessory: overflow, datepicker, static_select,
multi_static_select, checkbox, radio_button, time_picker, users_select, channels_select, conversations_select,
external_select (`sec_*`); divider; image z title; context (mrkdwn, plain_text, image); actions z przyciskami
(`act_buttons`: `noop` zwykły, `open_modal` primary, `fail` danger, `url` z adresem, `value` z wartością
`f14-value`; `act_buttons2`: `slow`, `very_slow`, `bar_open`, `banner_open`, `confirm` z oknem potwierdzenia);
actions z elementami wyboru (`act_selects`: static_select, multi_static_select, overflow, datepicker,
time_picker; `act_toggles`: toggle_switch, checkbox, radio_button, linear_scale, datetimepicker); preview
(miniatura + stopka context); callout info z accessory `open_modal`; callout danger.

Część 2/2: header, markdown, rich_text (sekcja, lista, cytat, preformatted), alert, actions ze stylami
`secondary`/`warning`/`success` (`style_*`), card, carousel, container, context_actions (`feedback`,
`icon_button`), table, data_table (komórka-akcja `noop`), data_visualization (pie), info_card, input
(`msg_input`, Enter wysyła akcję), layout, task_card, plan, video.

Pominięte w wiadomości: `video_conf` (wymaga prawdziwego `callId`), `file` (wymaga `file_id`),
`tab_navigation` (dozwolony tylko w panelu — jest w `f14-bar`), `conditional` (nie ma go na liście żadnej powierzchni).

Obrazki i linki wskazują na serwer pomocniczy: `http://127.0.0.1:3299/f14.png`, `/f14-link`, `/f14-video`.

## Okna i panel

- `f14-form` (modal): wejścia (blockId = actionId) `name` (plain_text_input, wymagane), `bio` (multiline),
  `choice` (static_select), `choices` (multi_static_select), `date` (datepicker), `scale` (linear_scale 1–5),
  `check` (checkbox), `radio` (radio_button), `toggle` (toggle_switch), `time` (time_picker); przyciski
  `update`, `push`, `close`, `clear`, `noop`, `slow`, `fail`, `bar_open`; submit „Wyślij” (actionId `submit`),
  close „Anuluj” (`cancel`). Otwarte przyciskiem MESSAGE_ACTION ma dodatkowy blok `form_message` z id wiadomości.
- `f14-second` (modal na stosie): `close`, `clear`, `update`, `push`, `noop`; submit „OK”, close „Wróć”.
- `f14-bar` (contextual bar): tab_navigation (`tab_1`, `tab_2`), section, fields, przyciski `bar_update`,
  `bar_close`, `open_modal`, `noop`, static_select, datepicker.
- `f14-banner` (baner): przyciski `banner_close`, `open_modal`, `noop`.

Każde okno niesie `private_metadata` = `{"rid","tmid","mid"}`; dodatkowo ostatni pokój użytkownika jest w persistence.

## Akcje bloków (`executeBlockActionHandler`)

| actionId | odpowiedź |
|---|---|
| `open_modal` | `openModalViewResponse(f14-form)` |
| `slow` / `very_slow` | czeka 4 s / 8 s, potem jak `open_modal` |
| `fail` | rzuca błąd |
| `noop` | `successResponse()` |
| `update` | `updateModalViewResponse` okna, z którego przyszła akcja (`f14-form` albo `f14-second`): nowy tytuł i blok `form_intro`/`second_intro` |
| `push` | `pushModalViewResponse(f14-second)` (modal.push) |
| `close` | `closeModalViewResponse(<container.id>)` (modal.close) |
| `clear` | `clearModalViewsResponse()` (modal.clear) — jest w tej wersji 1.69 |
| `bar_open` / `bar_update` | `openContextualBarViewResponse` / `updateContextualBarViewResponse` (`f14-bar`) |
| `bar_close` | ręcznie złożone `contextual_bar.close` z widokiem `f14-bar` (responder nie ma metody) |
| `banner_open` / `banner_close` | ręcznie złożone `banner.open` (pola BannerView: `viewId: f14-banner`, `variant`, `title`, `blocks`) / `banner.close` (`viewId`) |
| każdy inny (selecty, datepicker, `url`, `value`, `confirm`, `tab_*`, `style_*`, …) | wiadomość `f14 wartość: <JSON.stringify(value)>` do pokoju, `successResponse()` |

`external_select` dostaje opcje z `executeBlockSuggestionHandler` (alfa…epsilon, filtr po wpisanym tekście).

## Wysłanie i zamknięcie okna

- viewSubmit `f14-form`: `name` puste (po `trim`) → `viewErrorResponse({viewId:'f14-form', errors:{name:'Pole wymagane'}})`;
  `slow` → 4 s opóźnienia; `fail` → błąd; potem (i dla każdego innego okna) wiadomość
  `f14 formularz <viewId>: <JSON view.state>` i `closeModalViewResponse(<viewId>)`.
- viewClosed: log (`f14 viewClosed`) i wiadomość `f14 zamknięto <viewId>`, jeśli pokój jest znany.

## Przyciski akcji (`ui.registerButton`)

| actionId | kontekst | warunek |
|---|---|---|
| `btn_roomAction` | ROOM_ACTION | – |
| `btn_messageAction` | MESSAGE_ACTION | – |
| `btn_messageBoxAction` | MESSAGE_BOX_ACTION | – |
| `btn_userDropdownAction` | USER_DROPDOWN_ACTION | – |
| `btn_roomSideBarAction` | ROOM_SIDEBAR_ACTION | – |
| `btn_admin` | ROOM_ACTION, `variant: danger` | `hasOneRole: ['admin']` |
| `btn_direct` | ROOM_ACTION | `roomTypes: [direct]` |
| `btn_public` | ROOM_ACTION | `roomTypes: [public_channel]` |
| `btn_all_roles` | ROOM_ACTION | `hasAllRoles: ['admin','user']` |

Każdy otwiera `f14-form` (`openModalViewResponse`); MESSAGE_ACTION dopisuje id wiadomości.

## Dostawca wideorozmów `f14`

`capabilities {mic, cam, title}`, `isFullyConfigured` → true,
`generateUrl` → `http://127.0.0.1:3299/f14-call/<call._id>`,
`customizeUrl` → `<call.url>?user=<username>&mic=<true|false>&cam=<true|false>`.

## Pakowanie

```sh
cd KATALOG_POZA_REPO/app   # obok: node/ i tools/ (npm --ignore-scripts)
PATH=$PWD/../node/bin:$PATH ESBUILD_BINARY_PATH=$PWD/../tools/node_modules/esbuild-linux-64/bin/esbuild \
  ../tools/node_modules/.bin/rc-apps package
# -> dist/flutchat-test_<wersja>.zip
# sam test typów: PATH=$PWD/../node/bin:$PATH ../tools/node_modules/.bin/tsc --noEmit -p .
```

## Instalacja (konto administratora)

```sh
# nowa instalacja
curl -X POST http://SERWER/api/apps -H "X-User-Id: $UID" -H "X-Auth-Token: $TOKEN" -F app=@dist/flutchat-test_0.1.0.zip
# aktualizacja istniejącej
curl -X POST http://SERWER/api/apps/fa91d12f-cc03-4e68-b491-df233a4294da -H "X-User-Id: $UID" -H "X-Auth-Token: $TOKEN" -F app=@dist/flutchat-test_0.1.0.zip
```

Serwer bez licencji (limit `privateApps` = 0) przyjmie paczkę, ale aplikacja zostaje w stanie
**`license-prevented`** i nie da się jej włączyć. Testy wymagają serwera z licencją dopuszczającą aplikacje prywatne.

## Ograniczenia API 1.69

- Brak powierzchni „banner” (`UIKitSurfaceType` = modal, home, contextualBar; brak `banner.*` w
  `UIKitInteractionType`), więc `/f14 baner` nie może otworzyć banera sam — robi to dopiero akcja `banner_open`
  odpowiedzią `banner.open` spoza typów Apps-Engine. Czy serwer przekaże ją klientowi, trzeba sprawdzić na serwerze z licencją.
- Responder nie ma `closeContextualBar…` — `bar_close` składa `contextual_bar.close` ręcznie.
