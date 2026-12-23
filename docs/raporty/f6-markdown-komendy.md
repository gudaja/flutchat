# Raport f6-markdown-komendy

Zakres: MSG-05 (parser markdown), CMP-10 (komendy slash), UIK-01/02/05 (bloki UiKit, akcje,
stare akcje załączników). Zrobiona jest logika pod ekranami: rc_core, rc_rest, rc_realtime oraz
nowe `lib/src/commands` i `lib/src/uikit`. Ekranów, `lib/l10n`, `rc_ui`, `rc_data` ani reszty
`lib/src` nie ruszałem, bo są poza zakresem. Jak to podpiąć, opisuję niżej.

Źródła: publiczne repo Rocket.Chat, tag 9.1.2 (`packages/message-parser`, `packages/ui-kit`,
`core-typings`, `apps/meteor/client/lib/chats/flows/processSlashCommand`,
`client/startup/slashCommands`, `ActionManager`, `server/api/v1/commands.ts`). Zachowanie
sprawdzałem na serwerze testowym, zawsze na własnych grupach, usuwanych także po błędzie.

## Co zrobione

### 1. Parser markdown (MSG-05), `packages/rc_core/lib/src/md/`

- `markdown_parser.dart`: port gramatyki peggy `grammar.pegjs` i `utils.ts` z message-parser
  9.1.2, przenoszony reguła po regule. Daje te same typy AST (`md`) co serwer, więc wynik idzie
  przez istniejące `parseMd`. Publicznie: `markdownToMd(text, {options, now, localTimeIsUtc})`
  i `markdownStepBudget(n)`.
- `markdown_options.dart`: `MarkdownOptions` (colors, emoticons, katexDollarSyntax,
  katexParenthesisSyntax, customDomains, maxLength) oraz `MarkdownOptions.fromSettings(settings)`
  z ustawień serwera: `HexColorPreview_Enabled`, `Katex_Enabled` (bramka dla obu składni KaTeX),
  `Katex_Dollar_Syntax`, `Katex_Parenthesis_Syntax`, `Message_CustomDomain_AutoLink`. Wartości
  domyślne są takie jak na świeżym serwerze 9.1.
- `autolink.dart`: rozpoznawanie domen jak `tldts` u serwera. Tabele PSL i klasy znaków Unicode
  są generowane do `markdown_tables.g.dart` skryptem `tool/gen_md_tables.py`.
- `message_blocks.dart`: jedna funkcja `messageBlocks(message, {options})`. Gdy jest `md` serwera,
  używa go; wiadomość systemowa daje zwykły tekst; w pozostałych przypadkach (wiadomości bez `md`,
  np. niewysłane) działa parser. Do tego `contentBlocks(md, text, …)` dla załączników
  i `markdownBlocks(text, …)`. Tak jak serwer, parser najpierw domyka niedomknięty blok kodu
  (`closeUnclosedCodeBlock`), a tekst dłuższy niż 10 000 znaków (`MESSAGE_MAX_PARSE_LENGTH`)
  pokazuje jako zwykły tekst. Dotychczasowe wywołania `messageBlocks` w `lib/src/room` od razu
  dostają parser dla wiadomości bez `md`.
- Bezpieczeństwo: parser liczy kroki i ma budżet `500·n + 100 000`. Po przekroczeniu reszta
  tekstu staje się zwykłymi liniami. Parser nigdy nie rzuca, bo ma `catch` na najwyższym poziomie.
  Testy na 100 kB złośliwego wejścia (tysiące `*`, `[`, `>`, `[*`, `` ` ``, `~`, `||` i podobnych)
  kończą się w ≤ 2 s bez limitu długości i w milisekundach z limitem. Najgorszy przypadek przy
  10 000 znaków trwa < 1 s.
- Zgodność: `tool/md_corpus.py` wysłał 814 tekstów na serwer testowy, do własnej grupy
  `f6-md-corpus-<czas>`, usuniętej po nagraniu. Pary tekst/`md` są w
  `test/fixtures/md_corpus.json` (wszystkie przypadki z testów message-parser i własne trudne
  przypadki). `markdown_corpus_test.dart` porównuje drzewa AST: **814 na 814 zgodnych**,
  z jednym zamierzonym wyjątkiem opisanym niżej.

Zamierzone różnice względem serwera:
1. Gdy parser przekroczy budżet kroków, reszta tekstu jest pokazywana jako zwykły tekst. Serwer
   parsuje do końca, nawet jeśli trwa to bardzo długo. W korpusie dotyczy to tylko tekstu
   `'*a' * 2400`.
2. Klient nie parsuje tekstu dłuższego niż `maxLength`, tak jak serwer. Różnica jest tylko taka,
   że dla takich wiadomości bez `md` klient pokazuje zwykły tekst.
3. Godziny w `<t:…>` dla wiadomości niewysłanych liczone są w lokalnej strefie urządzenia
   (`now`/`localTimeIsUtc` w testach). Serwer liczy je w swojej strefie.

### 2. Komendy slash (CMP-10)

- rc_core `models/commands.dart`: `SlashCommand` (`permissions` jako lista, bo serwer podaje
  napis albo listę), `SlashCommandPage`, `CommandPreview`/`CommandPreviewItem`,
  `SlashCommandCall` (`tmid`, `triggerId`), `CommandErrorMessages`.
- rc_core `contracts/commands.dart`: `RcCommandsApi` (`commands`, `runCommand`,
  `commandPreview`, `runCommandPreview`).
- rc_rest: blok „f6-markdown-komendy” na końcu `DioRestApi` (`commands.list` stronami
  z `appsLoaded`, `commands.run`, `GET/POST commands.preview`).
- rc_realtime: subskrypcja `<uid>/message`, która daje zdarzenie `EphemeralMessageReceived(Message)`.
- `lib/src/commands/slash_commands.dart`: `parseSlashCommand` (regex jak w web),
  `commandFilter`, `previewInput`, komendy klienta (`builtInCommands`, `mergeCommands`,
  `clientCommandAction`: shrug, lennyface, tableflip, unflip, gimme, open).
- `lib/src/commands/command_texts.dart`: `CommandTexts(languageCode)`, czyli słownik pl/en
  kluczy serwera (opisy i parametry komend, komunikaty) z podstawianiem `{{x}}`.
- `lib/src/commands/commands_cubit.dart`: `CommandsCubit`, opis w sekcji dla autorów ekranów.

### 3. UiKit (UIK-01/02/05)

- rc_core `models/uikit.dart`:
  - teksty `UiKitPlainText`/`UiKitMarkdown` z i18n;
  - elementy: button, static/multi select, overflow, date picker, text input (kilka rodzajów),
    toggle/checkbox/radio, image, `UiKitUnknownElement`;
  - bloki: section, divider, context, actions, image, input, preview, video_conf,
    `UiKitUnknownBlock`;
  - `parseUiKitBlocks` nigdy nie rzuca;
  - `UiKitBlockAction.toJson(triggerId)` daje ciało jak `ActionManager` web;
  - `UiKitServerInteraction` (modal/banner/contextual_bar/errors);
  - `AttachmentAction` i `parseAttachmentActions` dla starych `attachments[].actions`, z tym
    samym filtrem co web;
  - adresy wyłącznie http/https (`uiKitSafeUrl`), `appId` sprawdzane `isValidUiKitAppId`, zanim
    trafi do adresu.
- rc_core `contracts/uikit.dart`: `RcUiKitApi.sendBlockAction`, który w rc_rest woła
  `POST /api/apps/ui.interaction/<appId>`.
- rc_realtime: subskrypcja `<uid>/uiInteraction`, która daje `UiKitInteractionReceived`.
- `lib/src/uikit/uikit_triggers.dart`: `UiKitTriggers` (rejestr triggerId konta).
- `lib/src/uikit/uikit_cubit.dart`: `UiKitCubit` (jeden na wiadomość).

## Wyniki testów

- `tool/check.sh --live` (RC_URL=http://127.0.0.1:3000): **OK, wszystkie kroki** (format,
  analyze, flutchat, rc_core, rc_data, rc_realtime, rc_rest, rc_ui).
- Nowe testy:
  - rc_core: `markdown_parser_test.dart` (22), `markdown_corpus_test.dart` (814 przypadków),
    `uikit_commands_test.dart` (9: modele komend, bloki z danymi jak w RC, interakcje, stare
    akcje);
  - rc_rest: `commands_api_test.dart` (8, atrapa adaptera) i `commands_live_test.dart`
    (4 live: lista stronami z uprawnieniami, `/topic` zmienia temat, nieznana komenda, zły wątek,
    preview komendy bez podglądu);
  - rc_realtime: `fixtures_test.dart` (efemeryczna z fixture, efemeryczna bez pól, uiInteraction)
    i `live_test.dart` („komenda slash: wiadomość efemeryczna”, czyli `/invite @nie-ma-…` daje
    efemeryczną od rocket.cat strumieniem);
  - flutchat: `test/commands/commands_cubit_test.dart` (17),
    `test/commands/slash_commands_test.dart` (5), `test/uikit/uikit_cubit_test.dart` (9).
- Test tłumaczeń wykrył brak polskiego opisu `/xmpp-join`. Web pokazuje tam dosłowny napis
  „Join xmpp rooms”, który nie jest kluczem, więc dopisałem tłumaczenie.

## Zachowanie potwierdzone na serwerze testowym

- `commands.list` zwraca 28 komend z polem `permission` (napis lub lista) i `appsLoaded: true`.
- Nieznana komenda w `commands.run` daje 400 `The command provided does not exist (or is
  disabled).`. Zły `tmid` daje 400 `Invalid thread.`.
- `GET commands.preview` dla komendy bez podglądu daje 400 `error-invalid-command`.
- `/invite` nieistniejącej osoby zwraca 200, a komunikat przychodzi jako efemeryczna przez
  `<uid>/message`.
- Serwer domyka nieparzyste ``` w `msg`, a `md` liczy z tekstu po domknięciu.

## Decyzje

- **Osobne kontrakty** `RcCommandsApi` i `RcUiKitApi` zamiast nowych metod w `RcRestApi`.
  Rozszerzenie `RcRestApi` zepsułoby atrapy w `rc_data` (FakeServer, CountingRest), a tego
  pakietu nie wolno mi ruszać. `DioRestApi` implementuje wszystkie trzy kontrakty.
- Nowe zdarzenia `RealtimeEvent` niczego nie psują, bo istniejące `switch`e mają gałąź domyślną.
- Komendy **nie** są wykonywane przy edycji wiadomości. Web je wykonuje, ale to raczej
  przypadek niż zamysł. Różnica jest świadoma.
- Parametry komend klienta są przycinane. Web zostawia wiodącą spację; serwer przy tych samych
  komendach przycina.
- `/join` z błędem `error-user-already-in-room` daje `ClientCommandOpenRoom`, tak jak web.
- Komunikaty klienta (brak komendy, brak uprawnienia, błąd) to `Message` od `rocket.cat` w stanie
  cubitu, razem z efemerycznymi z serwera. Ekran wplata je w oś.
- Lista komend: przy `appsLoaded: false` albo błędzie cubit ponawia z rosnącym odstępem
  1, 2, 4… s, najwyżej co 30 s. Do tego czasu działają komendy wbudowane.
- Podgląd: debounce 300 ms. Odpowiedzi na wcześniejszy tekst są odrzucane (licznik generacji).
- UiKit: przycisk z `url` zwraca `UiKitOpenUrl` i **jednocześnie** wysyła akcję, jak web.
  Czas na odpowiedź to 5 s (`TRIGGER_TIMEOUT`). W trakcie akcji kolejne kliknięcia w tej
  wiadomości są ignorowane. Odpowiedź jest przyjmowana tylko dla znanego triggerId i tylko raz,
  bez względu na to, czy przyszła w treści HTTP, czy strumieniem.
- Specjalne `appId` (`videoconf-core` join/callBack, `media-call-core` open-history,
  `mention-core` share-message) obsługuje klient. Nie idą do serwera aplikacji.
- Słownik napisów komend jest w `lib/src/commands/command_texts.dart`, bo `lib/l10n` było
  nietykalne. To głównie klucze serwera (`Slash_*`, `No_such_command`…), a nie napisy interfejsu.
  Brakujące w RC polskie tłumaczenia (Ban/Unban, brak uprawnienia, błąd komendy) uzupełniłem.

## Czego nie zrobiono / niezweryfikowane

- **UiKit nie jest sprawdzony na żywo.** Na serwerze testowym nie ma zainstalowanej aplikacji,
  a instalacja zmieniłaby ustawienia globalne. Model i ciała żądań są testowane na danych
  odwzorowanych z typów i kodu RC 9.1.2 (`ui-kit`, `ActionManager`, blok `video_conf`
  z VideoConfService).
- Widoki modal/banner/contextual bar są tylko w modelu (`UiKitView`, `UiKitServerInteraction`).
  Brakuje ekranów, cubitu widoku i wysyłania `viewSubmit`/`viewClosed`.
- `blockSuggestion` (external select) i walidacja pól `input` nie są obsłużone.
- `button_alignment` starych akcji pominięte: freezed `Attachment` nie ma tego pola, a regeneracja
  modelu w rc_core była zbyt ryzykowna przy pracy równoległej.
- Podgląd komend (`commands.preview`) jest przetestowany atrapą. Serwer testowy nie ma komendy
  z podglądem, bo te pochodzą z aplikacji.
- Brak testu wydajności na prawdziwym urządzeniu. Testy czasu są w VM Darta.

## Dla autorów ekranów: klasy i podpięcie

### Markdown
- Kafelek wiadomości: `messageBlocks(message, options: options)` z `package:rc_core/md.dart`.
  `options` to `MarkdownOptions.fromSettings(ustawieniaSerwera)`, obliczone raz na konto
  i odświeżane przy zmianie ustawień. Bez `options` działają wartości domyślne serwera 9.1.
- Załączniki: zamiast `mdOrText` w `lib/src/room/content/content_env.dart` użyć
  `contentBlocks(a.md, a.text, options: …, mentions: …, channels: …)`. Wtedy opisy i teksty
  załączników bez `md` też przejdą przez parser.
- Tekst `mrkdwn` z UiKit (`UiKitMarkdown.text`): `markdownBlocks(text, options: …)`, a gdy
  `verbatim`, zwykły tekst.

### Komendy (`CommandsCubit`, jeden na pole pisania pokoju albo wątku)
- Konstrukcja: `CommandsCubit(api: dioRestApi, roomId, texts: CommandTexts(locale.languageCode),
  threadId, hasPermission: (perms) => perms.any(permissions.has),
  allowUnrecognized: settings['Message_AllowUnrecognizedSlashCommand'], enabled: !e2e ||
  !room.encrypted || settings['E2E_Allow_Unencrypted_Messages'], events: realtime.events,
  triggers: uiKitTriggersKonta)`, potem `load()`.
- Pole pisania: przy każdej zmianie wywołać `textChanged(tekstDoKursora)`. Gdy
  `state.filter != null`, pokazać `state.suggestions` (`/command`, `params` i `description` przez
  `texts.translate`). Wybór podpowiedzi: `complete(cmd)` daje nowy tekst pola.
- Podgląd: `state.preview` (status loading/ready/failed, `preview.items` z obrazem/filmem/
  tekstem). Wybór: `selectPreviewItem(item)`.
- Wysyłka: najpierw `await submit(text)`. Wynik `CommandNotHandled` oznacza wysłanie zwykłej
  wiadomości; `CommandHandled` wyczyszczenie pola; `CommandClientAction(ClientCommandSend(t))`
  wyczyszczenie pola i wysłanie `t` zwykłą ścieżką (z wątkiem);
  `CommandClientAction(ClientCommandOpenRoom(name, types))` otwarcie pokoju (dla `@` w razie
  potrzeby `im.create`). Przy edycji wiadomości nie wołać `submit`.
- `state.ephemeral`: wiadomości tylko dla mnie (od rocket.cat). Wplatać w oś z oznaczeniem
  „widoczne tylko dla Ciebie” i przyciskiem zamknięcia (`dismissEphemeral(id)`).
  `state.running` służy jako wskaźnik zajętości.
- `setEnabled(enabled: …)` wołać, gdy zmieni się szyfrowanie pokoju.

### UiKit
- `UiKitTriggers(events: realtime.events)`: jeden na konto. `interactions` to strumień odpowiedzi
  aplikacji (otwarcie okna, banera, paska) do obsłużenia przez powłokę konta.
- `UiKitCubit(message:, api: dioRestApi, triggers:)`: jeden na wiadomość z `blocks` albo
  `attachments[].actions`. Renderować `state.blocks` (nieznane bloki pomijać) i
  `state.attachmentActions`. Gdy `state.busy`, wyszarzyć elementy. Zmiana `state.errorSerial`
  oznacza pokazanie komunikatu: `UiKitActionError.timeout` daje
  `texts.translate(CommandTextKeys.uiKitTimeout)`, `failed` daje `somethingWentWrong`.
- `action(element, value: …)` zwraca `UiKitOpenUrl(url)` (otworzyć w przeglądarce),
  `UiKitCoreOutcome(joinVideoConference|callBack|openCallHistory|shareMessage, id)` albo
  `UiKitNothing`. Przed akcją z `element.confirm` pokazać okno potwierdzenia.
- `attachmentAction(a)` zwraca `UiKitOpenUrl` (w oknie, gdy `webview`), `UiKitSendMessage`,
  `UiKitFillComposer` albo `UiKitQuoteMessage(messageId)`.

### Potrzebne napisy (lib/l10n, pl / en)
- „Widoczne tylko dla Ciebie” / “Only you can see this message”
- „Komendy” / “Commands” (nagłówek listy podpowiedzi; jest też w `CommandTexts.commandsTitle`)
- „Zamknij” / “Dismiss” (wiadomość efemeryczna)
- „Brak podglądu” / “No preview”, „Nie udało się pobrać podglądu” / “Couldn't load preview”
- Komunikaty komend i UiKit są już w `CommandTexts` (`No_such_command`,
  `You_do_not_have_permission_to_execute_this_command`,
  `Something_went_wrong_while_executing_command`, `UIKit_Interaction_Timeout`,
  `Something_went_wrong`).

### Podpięcie w innych katalogach (poza moim zakresem)
- `lib/src/app` (usługi konta): utworzyć `UiKitTriggers` z `realtime.events` i zamknąć je przy
  wylogowaniu. `DioRestApi` przekazać jako `RcCommandsApi`/`RcUiKitApi`.
- `lib/src/room` (pole pisania): `CommandsCubit` obok `ComposerCubit`, `submit` przed wysyłką.
  W kafelku wiadomości `UiKitCubit` dla wiadomości z blokami.
- `rc_ui`: widżety bloków UiKit i lista podpowiedzi komend, z kolorami i rozmiarami z motywu.
