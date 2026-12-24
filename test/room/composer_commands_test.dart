import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/commands_cubit.dart';
import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/room/composer/commands.dart';
import 'package:flutchat/src/room/composer/suggestions.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../helpers/fakes.dart';
import 'composer_harness.dart';
import 'fakes.dart';

const _giphy = SlashCommand(
  command: 'giphy',
  params: 'query',
  description: 'Gif z serwisu',
  providesPreview: true,
  appId: 'giphy-app',
);

const _poll = SlashCommand(command: 'poll', appId: 'poll-app');

void main() {
  const minute = Duration(minutes: 1);
  final own = message('own', author: me, after: minute, text: 'stara treść');

  late RoomTestAccount account;
  late FakeRoomRealtime realtime;
  late ComposerDeps deps;
  late FakeCommandsApi api;
  late CommandsCubit commands;
  late List<ClientCommandOpenRoom> opened;

  setUp(() {
    account = RoomTestAccount()
      ..rooms.current = [
        roomEntry(roles: ['user']),
      ]
      ..messages.timeline = [own];
    realtime = FakeRoomRealtime();
    deps = ComposerDeps(data: account, realtime: realtime);
    api = FakeCommandsApi(serverCommands: const [_giphy, _poll]);
    opened = [];
  });

  Future<ComposerCubit> pump(
    WidgetTester tester, {
    double width = 800,
    double textScale = 1,
    RcInputProfile profile = RcInputProfile.desktop,
    bool load = true,
    TextDirection direction = TextDirection.ltr,
  }) async {
    final room = RoomCubit(
      account: account,
      realtime: realtime,
      session: testSession(),
      rid: 'r1',
      clock: FakeClock(),
    );
    final composer = ComposerCubit(
      room: room,
      account: account,
      realtime: realtime,
      drafts: deps.account.drafts,
    );
    commands = CommandsCubit(
      api: api,
      roomId: 'r1',
      texts: const CommandTexts('pl'),
      debounce: Duration.zero,
    );
    addTearDown(() {
      unawaited(commands.close());
      unawaited(composer.close());
      unawaited(room.close());
    });
    if (load) await tester.runAsync(commands.load);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(
          RcThemes.byId('light', metrics: RcMetrics.forProfile(profile))!,
        ),
        builder: (context, child) =>
            Directionality(textDirection: direction, child: child!),
        locale: const Locale('pl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomLeft,
              child: SizedBox(
                width: width,
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider.value(value: room),
                    BlocProvider.value(value: composer),
                  ],
                  child: ComposerBar(
                    account: deps.account,
                    mediaPicker: deps.picker,
                    camera: const NoDeviceCamera(),
                    commands: commands,
                    onOpenRoom: opened.add,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return composer;
  }

  final field = find.descendant(
    of: find.byType(RcComposer),
    matching: find.byType(TextField),
  );

  TextEditingController controller(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!;

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
    await tester.pump();
  }

  Iterable<String> sends() =>
      account.messages.calls.where((c) => c.startsWith('send'));

  SuggestionsState list(WidgetTester tester) => tester
      .widget<ComposerSuggestionsList>(find.byType(ComposerSuggestionsList))
      .state;

  group('lista komend', () {
    testWidgets(
      'nad polem z parametrami i opisem; strzałki i Enter uzupełniają',
      (tester) async {
        await pump(tester);
        await type(tester, '/');
        expect(find.text('Komendy'), findsOneWidget);
        expect(find.textContaining('/giphy'), findsOneWidget);
        expect(find.textContaining('query'), findsOneWidget);
        expect(find.textContaining('Gif z serwisu'), findsOneWidget);
        expect(
          tester.getBottomLeft(find.byType(ComposerSuggestionsList)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(RcComposer)).dy),
        );

        await type(tester, '/gi');
        expect(list(tester).items.map((i) => i.insertText), [
          '/gimme',
          '/giphy',
        ]);
        await type(tester, '/s');
        final names = list(tester).items.map((i) => i.insertText).toList();
        expect(list(tester).selected, 0);
        await key(tester, LogicalKeyboardKey.arrowDown);
        expect(list(tester).selected, 1);
        await key(tester, LogicalKeyboardKey.enter);
        expect(controller(tester).text, '${names[1]} ');
        expect(sends(), isEmpty);
        expect(find.byType(ComposerSuggestionsList), findsNothing);
      },
    );

    testWidgets('Tab uzupełnia, Esc chowa listę, a Enter wtedy wykonuje', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, '/pol');
      await key(tester, LogicalKeyboardKey.tab);
      expect(controller(tester).text, '/poll ');

      await type(tester, '/poll');
      expect(find.byType(ComposerSuggestionsList), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(ComposerSuggestionsList), findsNothing);
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pump();
      expect(api.runs.single.command, 'poll');
    });

    testWidgets('kliknięcie wybiera komendę', (tester) async {
      await pump(tester);
      await type(tester, '/gi');
      await tester.tap(find.textContaining('/giphy'));
      await tester.pump();
      expect(controller(tester).text, '/giphy ');
    });
  });

  group('wykonanie', () {
    testWidgets(
      'komenda idzie do serwera zamiast wiadomości; pole pustoszeje',
      (tester) async {
        api.holdRuns = true;
        await pump(tester);
        await type(tester, '/poll Pytanie');
        await key(tester, LogicalKeyboardKey.enter);
        // Komenda aplikacji w toku: wskaźnik zamiast „pisze…”.
        expect(find.text('Wykonywanie komendy…'), findsOneWidget);
        expect(api.runs.single.params.trim(), 'Pytanie');
        api.runHolds.single.complete();
        await tester.pump();
        await tester.pump();
        expect(controller(tester).text, isEmpty);
        expect(sends(), isEmpty);
        expect(find.text('Wykonywanie komendy…'), findsNothing);
      },
    );

    testWidgets('tekst wpisany w trakcie komendy zostaje w polu', (
      tester,
    ) async {
      api.holdRuns = true;
      await pump(tester);
      await type(tester, '/poll Pytanie');
      await key(tester, LogicalKeyboardKey.enter);
      await type(tester, 'następna wiadomość');
      api.runHolds.single.complete();
      await tester.pump();
      await tester.pump();
      expect(controller(tester).text, 'następna wiadomość');
    });

    testWidgets('tekst wpisany w trakcie wyboru podglądu zostaje w polu', (
      tester,
    ) async {
      final hold = Completer<void>();
      api.previewRunHold = hold;
      await pump(tester);
      await type(tester, '/giphy kot');
      await tester.pump();
      api.previewReplies.last.complete(
        const CommandPreview(
          i18nTitle: 'Wyniki',
          items: [
            CommandPreviewItem(
              id: 'a',
              type: CommandPreviewType.text,
              value: 'A',
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      await key(tester, LogicalKeyboardKey.enter);
      expect(api.previewRuns, hasLength(1));
      await type(tester, 'następna wiadomość');
      hold.complete();
      await tester.pump();
      await tester.pump();
      expect(controller(tester).text, 'następna wiadomość');
    });

    testWidgets('nieznana komenda: tekst wraca do pola', (tester) async {
      await pump(tester);
      await type(tester, '/nieznana abc');
      await key(tester, LogicalKeyboardKey.enter);
      expect(controller(tester).text, '/nieznana abc');
      expect(commands.state.ephemeral.single.text, contains('/nieznana'));
      expect(sends(), isEmpty);
      expect(api.runs, isEmpty);
    });

    testWidgets('/shrug wysyła zwykłą wiadomość z dopiskiem', (tester) async {
      await pump(tester);
      await type(tester, '/shrug hej');
      await key(tester, LogicalKeyboardKey.enter);
      expect(sends(), [r'send r1 hej ¯\\_(ツ)_/¯']);
      expect(api.runs, isEmpty);
    });

    testWidgets('/open otwiera pokój i czyści pole', (tester) async {
      await pump(tester);
      await type(tester, '/open #ogolny');
      await key(tester, LogicalKeyboardKey.enter);
      expect(opened.single.name, 'ogolny');
      expect(controller(tester).text, isEmpty);
      expect(sends(), isEmpty);
    });

    testWidgets('przy edycji wiadomości komendy się nie wykonują', (
      tester,
    ) async {
      final composer = await pump(tester);
      composer.startEditing(own);
      await tester.pump();
      await type(tester, '/poll x');
      expect(find.byType(ComposerSuggestionsList), findsNothing);
      await key(tester, LogicalKeyboardKey.enter);
      expect(api.runs, isEmpty);
    });

    testWidgets(
      'wyłączone (np. szyfrowany pokój): tekst idzie jako wiadomość',
      (tester) async {
        await pump(tester);
        commands.setEnabled(enabled: false);
        await type(tester, '/poll x');
        expect(find.byType(ComposerSuggestionsList), findsNothing);
        await key(tester, LogicalKeyboardKey.enter);
        expect(api.runs, isEmpty);
        expect(sends(), ['send r1 /poll x']);
      },
    );
  });

  group('podgląd wyników', () {
    const items = [
      CommandPreviewItem(
        id: 'a',
        type: CommandPreviewType.text,
        value: 'Pierwszy',
      ),
      CommandPreviewItem(
        id: 'b',
        type: CommandPreviewType.text,
        value: 'Drugi',
      ),
    ];

    Future<void> showPreview(WidgetTester tester) async {
      await type(tester, '/giphy kot');
      await tester.pump();
      expect(find.text('Wczytywanie podglądu…'), findsOneWidget);
      api.previewReplies.last.complete(
        const CommandPreview(i18nTitle: 'Wyniki', items: items),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('pozycje nad polem; strzałka i Enter wybierają', (
      tester,
    ) async {
      await pump(tester);
      await showPreview(tester);
      expect(api.previewCalls.last, ('giphy', 'kot', 'r1'));
      expect(find.byType(CommandPreviewPopup), findsOneWidget);
      expect(find.text('Wyniki'), findsOneWidget);
      expect(find.text('Pierwszy'), findsOneWidget);

      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pump();
      expect(api.previewRuns.single.$2.id, 'b');
      expect(controller(tester).text, isEmpty);
      expect(sends(), isEmpty);
    });

    testWidgets('od prawej do lewej strzałki w bok idą za odbitym wierszem', (
      tester,
    ) async {
      await pump(tester, direction: TextDirection.rtl);
      await type(tester, '/giphy kot');
      await tester.pump();
      api.previewReplies.last.complete(
        const CommandPreview(
          i18nTitle: 'Wyniki',
          items: [
            ...items,
            CommandPreviewItem(
              id: 'c',
              type: CommandPreviewType.text,
              value: 'Trzeci',
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      // Druga pozycja, potem w lewo, czyli dalej w odbitym wierszu: trzecia.
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pump();
      expect(api.previewRuns.single.$2.id, 'c');
    });

    testWidgets('kliknięcie wybiera; Esc chowa podgląd', (tester) async {
      await pump(tester);
      await showPreview(tester);
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(CommandPreviewPopup), findsNothing);
      await type(tester, '/giphy kota');
      await tester.pump();
      api.previewReplies.last.complete(
        const CommandPreview(i18nTitle: 'Wyniki', items: items),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Pierwszy'));
      await tester.pump();
      expect(api.previewRuns.single.$2.id, 'a');
    });
  });

  for (final profile in RcInputProfile.values) {
    for (final scale in [1.5, 2.0]) {
      testWidgets('${profile.name}, skala $scale, szer. 320: lista i podgląd', (
        tester,
      ) async {
        await pump(tester, width: 320, textScale: scale, profile: profile);
        await type(tester, '/');
        expect(tester.takeException(), isNull);
        await type(tester, '/giphy kot');
        await tester.pump();
        api.previewReplies.last.complete(
          const CommandPreview(
            i18nTitle: '',
            items: [
              CommandPreviewItem(
                id: 'a',
                type: CommandPreviewType.text,
                value: 'Pierwszy wynik',
              ),
            ],
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.byType(CommandPreviewPopup), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
