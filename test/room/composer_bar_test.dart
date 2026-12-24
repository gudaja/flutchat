import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/media/capture_recovery.dart';
import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/temp_files_io.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/room/composer/emoji_picker.dart';
import 'package:flutchat/src/room/composer/link_dialog.dart';
import 'package:flutchat/src/room/composer/suggestions.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/thread/thread_cubit.dart';
import 'package:flutchat/src/voice/voice_recorder_cubit.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../helpers/thread_fakes.dart';
import '../helpers/voice_fakes.dart';
import 'composer_harness.dart';
import 'fakes.dart';

void main() {
  const minute = Duration(minutes: 1);
  final own = message('own', author: me, after: minute, text: 'stara treść');
  final foreign = message('foreign', after: minute * 2);

  late RoomTestAccount account;
  late FakeRoomRealtime realtime;
  late ComposerDrafts drafts;
  late ComposerDeps deps;

  setUp(() {
    account = RoomTestAccount()
      ..rooms.current = [
        roomEntry(roles: ['user']),
        roomEntry(rid: 'd1', type: RoomType.direct),
        roomEntry(rid: 'ro', readOnly: true),
      ]
      ..messages.timeline = [foreign, own];
    realtime = FakeRoomRealtime();
    deps = ComposerDeps(data: account, realtime: realtime);
    drafts = deps.account.drafts;
  });

  /// Stopka pokoju [rid] na prawdziwych cubitach i atrapach z test/room.
  /// Cubity pokoju [rid]; zamknięcie zaczyna się po teście.
  (RoomCubit, ComposerCubit) cubits(String rid, Set<String> permissions) {
    final room = RoomCubit(
      account: account,
      realtime: realtime,
      session: testSession(),
      rid: rid,
      clock: FakeClock(),
      permissions: permissions.isEmpty
          ? null
          : _Permissions(
              Permissions({
                for (final id in permissions) id: {'user'},
              }),
            ),
    );
    final composer = ComposerCubit(
      room: room,
      account: account,
      realtime: realtime,
      drafts: drafts,
    );
    // Bez await: anulowanie strumieni atrap (async*) nie kończy się
    // w zegarze testu widżetów; ważne, że zamknięcie się zaczyna.
    addTearDown(() {
      unawaited(composer.close());
      unawaited(room.close());
    });
    return (room, composer);
  }

  /// Stopka pokoju [rid] na prawdziwych cubitach i atrapach z test/room. [reuse] zostawia
  /// cubity poprzedniego wywołania (zmiana okna albo motywu bez zmiany pokoju).
  Future<(RoomCubit, ComposerCubit)> pump(
    WidgetTester tester, {
    String rid = 'r1',
    double width = 800,
    double textScale = 1,
    RcInputProfile profile = RcInputProfile.desktop,
    String theme = 'light',
    Set<String> permissions = const {},
    bool nested = false,
    (RoomCubit, ComposerCubit)? reuse,
    String? threadId,
    VoiceRecorderCubit Function(VoiceLimits limits) voiceRecorder = recordVoice,
    TextDirection direction = TextDirection.ltr,
    DeviceCamera camera = const NoDeviceCamera(),
  }) async {
    var (room, composer) = reuse ?? cubits(rid, permissions);
    ThreadCubit? thread;
    if (threadId != null) {
      thread = ThreadCubit(
        account: account,
        threads: FakeThreadRepository(),
        realtime: realtime,
        session: testSession(),
        rid: rid,
        threadId: threadId,
        clock: FakeClock(),
      );
      composer = ComposerCubit(
        room: thread,
        account: account,
        realtime: realtime,
        drafts: drafts,
      );
      final (threadCubit, threadComposer) = (thread, composer);
      addTearDown(() {
        unawaited(threadComposer.close());
        unawaited(threadCubit.close());
      });
    }
    final bar = ComposerBar(
      account: deps.account,
      mediaPicker: deps.picker,
      camera: camera,
      thread: thread,
      voiceRecorder: voiceRecorder,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(
          RcThemes.byId(theme, metrics: RcMetrics.forProfile(profile))!,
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
                  // Inne drzewo nad polem: jak przełożenie układu przy zmianie okna.
                  child: nested
                      ? Padding(padding: EdgeInsets.zero, child: bar)
                      : bar,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return (room, composer);
  }

  // Pole pisania, nie pole opisu w oknie plików.
  final field = find.descendant(
    of: find.byType(RcComposer),
    matching: find.byType(TextField),
  );

  TextEditingController controller(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!;

  Future<void> focusField(WidgetTester tester) async {
    await tester.tap(find.byType(TextField));
    await tester.pump();
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
  }

  Iterable<String> sends() =>
      account.messages.calls.where((c) => c.startsWith('send'));

  group('tekst', () {
    testWidgets('szkic pokoju w polu i placeholder z nazwą', (tester) async {
      drafts.write('r1', 'szkic');
      await pump(tester);
      expect(controller(tester).text, 'szkic');
      await pump(tester, rid: 'd1');
      expect(find.text('Wiadomość do @d1'), findsOneWidget);
      await pump(tester);
      controller(tester).clear();
      await tester.pump();
      expect(find.text('Wiadomość do #r1'), findsOneWidget);
    });

    testWidgets('pisanie trafia do cubitu i nie przesuwa kursora', (
      tester,
    ) async {
      final (_, composer) = await pump(tester);
      final states = <ComposerState>[];
      final subscription = composer.stream.listen(states.add);
      addTearDown(subscription.cancel);
      await focusField(tester);

      controller(tester).value = const TextEditingValue(
        text: 'abXc',
        selection: TextSelection.collapsed(offset: 3),
      );
      await tester.pump();
      expect(composer.state.text, 'abXc');
      expect(drafts.read('r1'), 'abXc');
      expect(realtime.typing, [true]);
      // Jedna zmiana, bez odbicia z powrotem do pola.
      expect(states.map((s) => s.text), ['abXc']);
      expect(controller(tester).selection.baseOffset, 3);

      // Samo przesunięcie kursora nie woła cubitu.
      controller(tester).selection = const TextSelection.collapsed(offset: 1);
      await tester.pump();
      expect(states, hasLength(1));
    });
  });

  group('wysyłanie', () {
    testWidgets('Enter wysyła, pole pustoszeje, fokus zostaje', (tester) async {
      await pump(tester);
      await focusField(tester);
      await tester.enterText(find.byType(TextField), '  cześć ');
      await tester.pump();
      await key(tester, LogicalKeyboardKey.enter);
      expect(sends(), ['send r1 cześć']);
      expect(controller(tester).text, '');
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    });

    testWidgets('przycisk wysyłania nieaktywny bez treści i ponad limit', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      account.setSettings(const ServerSettings({'Message_MaxAllowedSize': 5}));
      await pump(tester);
      final send = find.bySemanticsLabel('Wyślij');
      expect(
        tester.getSemantics(send),
        isSemantics(isButton: true, isEnabled: false),
      );
      await tester.enterText(find.byType(TextField), '12345');
      await tester.pump();
      expect(
        tester.getSemantics(send),
        isSemantics(isButton: true, isEnabled: true),
      );
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      expect(find.text('6 / 5'), findsOneWidget);
      expect(
        tester.getSemantics(send),
        isSemantics(isButton: true, isEnabled: false),
      );
      await focusField(tester);
      await key(tester, LogicalKeyboardKey.enter);
      expect(sends(), isEmpty);
      semantics.dispose();
    });

    testWidgets('kliknięcie wyślij', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'hej');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Wyślij'));
      await tester.pump();
      expect(sends(), ['send r1 hej']);
    });

    testWidgets('Enter tuż po literze, przed nową klatką, wysyła całość', (
      tester,
    ) async {
      await pump(tester);
      await focusField(tester);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'hej',
          selection: TextSelection.collapsed(offset: 3),
        ),
      );
      // Bez pump: przycisk wysyłania jest jeszcze z pustego pola.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(sends(), ['send r1 hej']);
      expect(controller(tester).text, '');
    });

    testWidgets(
      'Linux: spóźniony stan metody wprowadzania nie przywraca wysłanego',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await pump(tester);
        await focusField(tester);
        void update(String text) => tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        );
        update('hej');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.testTextInput.receiveAction(TextInputAction.unspecified);
        await tester.pump();
        expect(sends(), ['send r1 hej']);
        expect(controller(tester).text, '');
        // Metoda wprowadzania nie dostała jeszcze pustego pola i dopisuje kolejne litery.
        update('hejn');
        update('hejno');
        await tester.pump();
        expect(controller(tester).text, 'no');
        expect(controller(tester).selection.baseOffset, 2);
        // Stan po pustym polu idzie bez zmian.
        update('now');
        await tester.pump();
        expect(controller(tester).text, 'now');
        update('nowa');
        await tester.pump();
        expect(controller(tester).text, 'nowa');
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets('Enter zaraz po Ctrl+V wysyła tekst z wklejonym', (
      tester,
    ) async {
      final clipboard = Completer<Object?>();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) => switch (call.method) {
          'Clipboard.getData' => clipboard.future,
          'Clipboard.hasStrings' => Future.value({'value': true}),
          _ => Future.value(),
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pump(tester);
      await focusField(tester);
      await tester.enterText(find.byType(TextField), 'tekst ');
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(sends(), isEmpty);
      clipboard.complete({'text': 'wklejony'});
      await tester.pumpAndSettle();
      expect(sends(), ['send r1 tekst wklejony']);
      expect(controller(tester).text, '');
    });

    testWidgets('nieudana wysyłka: komunikat i tekst wraca do pola', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'ważne');
      await tester.pump();
      account.messages.error = const RcApiException('baza');
      await tester.tap(find.bySemanticsLabel('Wyślij'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Nie udało się wysłać wiadomości.'), findsOneWidget);
      expect(controller(tester).text, 'ważne');
    });
  });

  group('edycja', () {
    testWidgets('strzałka w górę, zapis Enterem i powrót szkicu', (
      tester,
    ) async {
      final (_, composer) = await pump(tester);
      await focusField(tester);
      await key(tester, LogicalKeyboardKey.arrowUp);
      expect(composer.state.editing, own);
      expect(controller(tester).text, 'stara treść');
      expect(controller(tester).selection.baseOffset, 'stara treść'.length);
      expect(find.text('Edytowanie wiadomości'), findsOneWidget);
      expect(find.text('Esc anuluje · Enter zapisuje'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'nowa treść');
      await tester.pump();
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pump();
      expect(account.messages.calls.last, 'edit own nowa treść');
      expect(composer.state.isEditing, isFalse);
      expect(controller(tester).text, '');
      expect(find.text('Edytowanie wiadomości'), findsNothing);
    });

    testWidgets('Esc i przycisk anulują edycję, szkic wraca', (tester) async {
      drafts.write('r1', 'szkic');
      final (_, composer) = await pump(tester);
      await focusField(tester);
      composer.startEditing(own);
      await tester.pump();
      expect(controller(tester).text, 'stara treść');
      await key(tester, LogicalKeyboardKey.escape);
      expect(composer.state.isEditing, isFalse);
      expect(controller(tester).text, 'szkic');

      composer.startEditing(own);
      await tester.pump();
      await tester.tap(find.text('Anuluj'));
      await tester.pump();
      expect(composer.state.isEditing, isFalse);
      expect(controller(tester).text, 'szkic');
    });

    testWidgets('strzałka w górę w niepustym polu nie edytuje', (tester) async {
      final (_, composer) = await pump(tester);
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump();
      await focusField(tester);
      await key(tester, LogicalKeyboardKey.arrowUp);
      expect(composer.state.isEditing, isFalse);
    });
  });

  testWidgets('blokada: tekst powodu zamiast pola', (tester) async {
    await pump(tester, rid: 'ro');
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Ten pokój jest tylko do odczytu.'), findsOneWidget);
  });

  testWidgets('stany pola zmieniają się na żywo, szkic i kursor zostają', (
    tester,
  ) async {
    await pump(tester, permissions: {'post-readonly'});
    await tester.enterText(field, 'szkic do później');
    controller(tester).selection = const TextSelection.collapsed(offset: 5);
    await tester.pump();
    Future<void> room(RoomEntry entry) async {
      account.rooms.emit([entry, ...account.rooms.current.skip(1)]);
      await tester.pump();
      await tester.pump();
    }

    for (final (entry, reason) in [
      (roomEntry(archived: true), 'Ten pokój jest zarchiwizowany.'),
      (roomEntry(readOnly: true), 'Ten pokój jest tylko do odczytu.'),
      (roomEntry(muted: ['anna']), 'Wyciszono Cię w tym pokoju.'),
      (
        roomEntry(blocker: true),
        'Ta osoba jest przez Ciebie zablokowana. Odblokuj ją, aby pisać.',
      ),
      (roomEntry(blocked: true), 'Nie możesz pisać do tej osoby.'),
    ]) {
      await room(entry);
      expect(find.text(reason), findsOneWidget);
      expect(field, findsNothing);
      await room(roomEntry(roles: ['user']));
      expect(controller(tester).text, 'szkic do później');
      expect(controller(tester).selection.baseOffset, 5);
    }

    // Tylko do odczytu, ale z prawem pisania: rola z post-readonly albo lista unmuted.
    await room(roomEntry(readOnly: true, roles: ['user']));
    expect(field, findsOneWidget);
    await room(roomEntry(readOnly: true, unmuted: ['anna']));
    expect(field, findsOneWidget);
    expect(sends(), isEmpty);
  });

  testWidgets('wiersz „pisze…” z RoomCubit', (tester) async {
    await pump(tester);
    // Stan cubitu dochodzi w mikrozadaniu, przebudowa w następnej klatce.
    Future<void> typing(String name, {required bool on}) async {
      realtime.emit(TypingChanged('r1', name, typing: on));
      await tester.pump();
      await tester.pump();
    }

    await typing('bob', on: true);
    expect(find.text('bob pisze…'), findsOneWidget);
    await typing('ewa', on: true);
    expect(find.text('bob i ewa piszą…'), findsOneWidget);
    await typing('bob', on: false);
    await typing('ewa', on: false);
    expect(find.textContaining('pisz'), findsNothing);
  });

  testWidgets('stopka na desktopie ma 112 (ramka 90 i wiersz 20)', (
    tester,
  ) async {
    await pump(tester);
    expect(tester.getSize(find.byType(ComposerBar)).height, 112);
  });

  for (final profile in RcInputProfile.values) {
    for (final scale in [1.5, 2.0]) {
      testWidgets('${profile.name}, skala $scale, szer. 320 bez przepełnień', (
        tester,
      ) async {
        drafts.write('r1', 'bardzo długi szkic wiadomości do sprawdzenia');
        final (_, composer) = await pump(
          tester,
          width: 320,
          textScale: scale,
          profile: profile,
        );
        // Kilka zmian stanu w jednej chwili (regresja pętli pole–cubit).
        realtime.emit(const TypingChanged('r1', 'bob', typing: true));
        composer
          ..setText('')
          ..startEditing(own);
        await tester.pump();
        await tester.pump();
        expect(controller(tester).text, 'stara treść');
        expect(tester.takeException(), isNull);
        await pump(tester, rid: 'ro', width: 320, textScale: scale);
        expect(tester.takeException(), isNull);
      });
    }
  }
  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tester.pump();
  }

  SuggestionsState suggestions(WidgetTester tester) => tester
      .widget<ComposerSuggestionsList>(find.byType(ComposerSuggestionsList))
      .state;

  group('podpowiedzi', () {
    testWidgets(
      '@: lista nad polem, strzałka i Enter wstawiają bez wysyłania',
      (tester) async {
        await pump(tester, permissions: {'mention-all'});
        await type(tester, 'hej @');
        expect(find.text('Osoby'), findsOneWidget);
        // Autor widocznej wiadomości (bez siebie) i @all z uprawnieniem, bez @here.
        expect(find.textContaining('bob'), findsOneWidget);
        expect(find.text('Z ostatnich wiadomości'), findsOneWidget);
        expect(find.text('all'), findsOneWidget);
        expect(find.text('here'), findsNothing);
        // Lista leży nad polem.
        expect(
          tester.getBottomLeft(find.byType(ComposerSuggestionsList)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(RcComposer)).dy),
        );

        await key(tester, LogicalKeyboardKey.arrowDown);
        expect(suggestions(tester).selected, 1);
        await key(tester, LogicalKeyboardKey.enter);
        expect(controller(tester).text, 'hej @all ');
        expect(controller(tester).selection.baseOffset, 'hej @all '.length);
        expect(sends(), isEmpty);
        expect(find.byType(ComposerSuggestionsList), findsNothing);

        await key(tester, LogicalKeyboardKey.enter);
        expect(sends(), ['send r1 hej @all']);
      },
    );

    testWidgets('dopisek wiersza przy jego końcu', (tester) async {
      await pump(tester);
      await type(tester, '@b');
      final row = find.ancestor(
        of: find.text('Z ostatnich wiadomości'),
        matching: find.byType(Row),
      );
      expect(
        tester.getTopRight(find.text('Z ostatnich wiadomości')).dx,
        closeTo(tester.getTopRight(row.first).dx, 1),
        reason: 'dopisek dosunięty do końca wiersza',
      );
    });

    testWidgets('Tab wybiera; Esc zamyka listę i wtedy Enter wysyła', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, '@b');
      await key(tester, LogicalKeyboardKey.tab);
      expect(controller(tester).text, '@bob ');
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );

      await type(tester, 'pa @b');
      expect(find.byType(ComposerSuggestionsList), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(ComposerSuggestionsList), findsNothing);
      expect(controller(tester).text, 'pa @b');
      await key(tester, LogicalKeyboardKey.enter);
      expect(sends(), ['send r1 pa @b']);
    });

    testWidgets('osoby z serwera po opóźnieniu; kliknięcie wybiera', (
      tester,
    ) async {
      deps.spotlight = (query) => (
        users: const [UserRef(id: 'uOla', username: 'ola', name: 'Ola Nowak')],
        rooms: const <Room>[],
      );
      await pump(tester);
      await type(tester, '@o');
      await type(tester, '@ol');
      expect(deps.queries, isEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(deps.queries, ['@ol']);
      await tester.tap(find.textContaining('ola'));
      await tester.pump();
      expect(controller(tester).text, '@ola ');
    });

    testWidgets('#: kanały z listy pokoi', (tester) async {
      account.rooms.current = [
        ...account.rooms.current,
        testRoom('rDev', 'dev-team', type: RoomType.privateGroup),
      ];
      await pump(tester);
      await type(tester, 'zob. #dev');
      await tester.pump();
      expect(find.text('Kanały'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.enter);
      expect(controller(tester).text, 'zob. #dev-team ');
    });

    testWidgets(':kod: emoji wstawia kod i zapisuje jako używane', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'super :thumbsu');
      expect(find.text(':thumbsup:'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.enter);
      expect(controller(tester).text, 'super :thumbsup: ');
      await tester.pump();
      expect(deps.account.emoji.state.recentCodes.first, 'thumbsup');
      expect(sends(), isEmpty);
    });

    testWidgets(':nazwa emoji po polsku, bez polskich znaków', (tester) async {
      await pump(tester);
      await type(tester, 'super :kciuk');
      await tester.pumpAndSettle();
      expect(find.text(':thumbsup:'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.enter);
      expect(controller(tester).text, 'super :thumbsup: ');
    });

    testWidgets('utrata fokusu chowa listę', (tester) async {
      await pump(tester);
      await type(tester, '@b');
      expect(find.byType(ComposerSuggestionsList), findsOneWidget);
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump();
      expect(find.byType(ComposerSuggestionsList), findsNothing);
    });
  });

  group('emoji', () {
    tearDown(() => emojiSkinTone.value = 0);

    Finder pickerField() => find.descendant(
      of: find.byType(EmojiPicker),
      matching: find.byType(TextField),
    );

    Future<void> openPicker(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Emoji'));
      await tester.pumpAndSettle();
    }

    testWidgets('okienko: szukanie, Enter wstawia w miejscu kursora', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'ok');
      await openPicker(tester);
      expect(find.byType(EmojiPicker), findsOneWidget);
      expect(find.byType(RcActionSheet), findsNothing);
      expect(
        tester.getSize(find.byType(EmojiPicker)),
        const Size(338, 478),
        reason: 'okienko 340×480 bez ramki 1',
      );
      // Fokus w polu szukania.
      expect(
        tester.widget<TextField>(pickerField()).focusNode!.hasFocus,
        isTrue,
      );
      await tester.enterText(pickerField(), 'thumbsup');
      await tester.pump();
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(EmojiPicker), findsNothing);
      expect(controller(tester).text, 'ok :thumbsup: ');
      expect(deps.account.emoji.state.recentCodes.first, 'thumbsup');
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    });

    testWidgets('strzałki po siatce, Enter wybiera; Esc zamyka bez zmian', (
      tester,
    ) async {
      await pump(tester);
      await openPicker(tester);
      // Ostatnio używanych brak: pierwsze emoji to pierwsze z buziek.
      expect(find.text('Brak emoji'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowRight);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // Wiersz drugi, kolumna pierwsza: dziesiąte emoji z buziek.
      expect(controller(tester).text, ':upside_down: ');

      await openPicker(tester);
      expect(find.text('Ostatnio używane'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(EmojiPicker), findsNothing);
      expect(controller(tester).text, ':upside_down: ');
    });

    testWidgets('od prawej do lewej strzałki w bok idą za odbitą siatką', (
      tester,
    ) async {
      await pump(tester, direction: TextDirection.rtl);
      await openPicker(tester);
      await key(tester, LogicalKeyboardKey.arrowDown);
      // Następne emoji leży na lewo od pierwszego.
      await key(tester, LogicalKeyboardKey.arrowLeft);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.arrowRight);
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller(tester).text, ':upside_down: ');
    });

    testWidgets('zakładka przewija do kategorii', (tester) async {
      await pump(tester);
      await openPicker(tester);
      expect(find.text('Flagi'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Flagi'));
      await tester.pumpAndSettle();
      expect(find.text('Flagi'), findsOneWidget);
    });

    testWidgets('szukanie po polskiej nazwie', (tester) async {
      await pump(tester);
      await openPicker(tester);
      await tester.enterText(pickerField(), 'kciuk w gore');
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller(tester).text, ':thumbsup: ');
    });

    testWidgets('odcień skóry zmienia emoji z odcieniami', (tester) async {
      await pump(tester);
      await openPicker(tester);
      await tester.tap(find.bySemanticsLabel('Odcień skóry'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Odcień 2'));
      await tester.pump();
      expect(emojiSkinTone.value, 2);
      await tester.enterText(pickerField(), 'thumbsup');
      await tester.pump();
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller(tester).text, ':thumbsup_tone2: ');
    });

    testWidgets('własne emoji serwera w zakładce i w szukaniu', (tester) async {
      deps.addCustomEmoji(
        const CustomEmoji(id: 'e1', name: 'papuga', extension: 'png'),
      );
      await pump(tester);
      await openPicker(tester);
      await tester.tap(find.bySemanticsLabel('Własne serwera'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('papuga'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('papuga'));
      await tester.pumpAndSettle();
      expect(controller(tester).text, ':papuga: ');
    });

    testWidgets('dotyk: arkusz od dołu, dotknięcie wybiera', (tester) async {
      await pump(tester, profile: RcInputProfile.touch, width: 390);
      await openPicker(tester);
      expect(find.byType(RcActionSheet), findsOneWidget);
      // Klawiatura ekranowa nie wyskakuje i nie zasłania siatki.
      expect(
        tester.widget<TextField>(pickerField()).focusNode!.hasFocus,
        isFalse,
      );
      // Komórka czytana nazwą emoji w języku aplikacji, nie kodem.
      expect(find.bySemanticsLabel('grinning'), findsNothing);
      await tester.tap(
        find.bySemanticsLabel('szeroko uśmiechnięta twarz').first,
      );
      await tester.pumpAndSettle();
      expect(controller(tester).text, ':grinning: ');
    });

    testWidgets('showEmojiPicker zwraca kod (np. do reakcji)', (tester) async {
      await pump(tester);
      final context = tester.element(find.byType(RcComposer));
      final result = showEmojiPicker(
        context,
        anchor: const Rect.fromLTWH(100, 100, 28, 28),
        account: deps.account,
      );
      await tester.pumpAndSettle();
      await tester.enterText(pickerField(), 'smile');
      await tester.pump();
      await key(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(await result, ':smile:');
    });
  });
  group('pliki', () {
    Finder inDialog(Finder finder) =>
        find.descendant(of: find.byType(UploadDialog), matching: finder);

    Future<void> attach(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Dołącz pliki'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'wybór: okno z odmową, opisem i usuwaniem; wysyłka z postępem',
      (tester) async {
        deps.picker.picked = [
          memoryFile('a.png', tinyPng, mimeType: 'image/png'),
          memoryFile('pusty.txt', const []),
          memoryFile('b.txt', const [1, 2, 3]),
        ];
        deps.api.uploadGate = Completer<void>();
        await pump(tester);
        await attach(tester);
        expect(find.text('Wyślij 3 pliki'), findsOneWidget);
        expect(find.text('Plik pusty.txt jest pusty.'), findsOneWidget);
        expect(find.text('3 B'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Usuń b.txt'));
        await tester.pump();
        expect(find.text('Wyślij 2 pliki'), findsOneWidget);
        expect(find.text('b.txt'), findsNothing);
        await tester.enterText(
          inDialog(find.byType(TextField)),
          'czerwony piksel',
        );
        await tester.tap(inDialog(find.text('Wyślij')));
        await tester.pumpAndSettle();
        expect(find.byType(UploadDialog), findsNothing);

        // Pusty plik nie idzie; obraz czeka na serwer z postępem.
        expect(deps.api.calls, ['upload r1 a.png']);
        expect(find.text('a.png'), findsOneWidget);
        expect(find.textContaining('Wysyłanie…'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(
          find.bySemanticsLabel('Przerwij wysyłanie a.png'),
          findsOneWidget,
        );

        deps.api.uploadGate!.complete();
        await tester.pumpAndSettle();
        expect(deps.api.calls, ['upload r1 a.png', 'confirm r1 F1']);
        expect(
          deps.api.messages.single.attachments.single.description,
          'czerwony piksel',
        );
        // Wysłany znika z paska: wiadomość jest już na osi.
        expect(find.text('a.png'), findsNothing);
      },
    );

    testWidgets('opis: Enter wysyła, Shift+Enter dodaje linię', (tester) async {
      deps.picker.picked = [
        memoryFile('a.txt', const [1, 2]),
      ];
      await pump(tester);
      await attach(tester);
      final description = inDialog(find.byType(TextField));
      await tester.tap(description);
      await tester.enterText(description, 'pierwsza');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      final text = tester.widget<TextField>(description).controller!;
      expect(text.text, 'pierwsza\n');
      expect(find.byType(UploadDialog), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(UploadDialog), findsNothing);
      expect(deps.api.calls, ['upload r1 a.txt', 'confirm r1 F1']);
    });

    testWidgets('przerwij i ponów; stan niepewny z ponowieniem', (
      tester,
    ) async {
      deps.picker.picked = [
        memoryFile('a.txt', const [1, 2]),
      ];
      deps.api.uploadGate = Completer<void>();
      await pump(tester);
      await attach(tester);
      await tester.tap(inDialog(find.text('Wyślij')));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Przerwij wysyłanie a.txt'));
      await tester.pumpAndSettle();
      expect(find.text('Wysyłanie przerwane'), findsOneWidget);

      deps.api
        ..uploadGate = null
        ..confirmError = const RcNetworkException('zerwane')
        ..searchError = const RcNetworkException('dalej brak sieci');
      await tester.tap(find.bySemanticsLabel('Ponów wysyłanie a.txt'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Nie wiadomo, czy plik został wysłany. Ponów, aby sprawdzić.',
        ),
        findsOneWidget,
      );

      // Ponowienie sprawdza pokój, znajduje wiadomość i nie potwierdza drugi raz.
      await tester.tap(find.bySemanticsLabel('Ponów wysyłanie a.txt'));
      await tester.pumpAndSettle();
      expect(find.text('a.txt'), findsNothing);
      expect(
        deps.api.calls.where((call) => call.startsWith('confirm')),
        hasLength(1),
      );
    });

    testWidgets('w wątku plik idzie do wątku, szkic osobno od pokoju', (
      tester,
    ) async {
      drafts.write('r1', 'szkic pokoju');
      deps.picker.picked = [
        memoryFile('a.txt', const [1, 2]),
      ];
      await pump(tester, threadId: 'p1');
      expect(controller(tester).text, isEmpty);
      await attach(tester);
      await tester.tap(inDialog(find.text('Wyślij')));
      await tester.pumpAndSettle();
      expect(deps.api.calls, ['upload r1 a.txt', 'confirm r1 F1']);
      expect(deps.api.messages.single.threadId, 'p1');
    });

    testWidgets('zasady serwera: powód w oknie, bez wysyłki', (tester) async {
      account.setSettings(const ServerSettings({'FileUpload_MaxFileSize': 10}));
      deps.picker.picked = [memoryFile('duży.png', tinyPng)];
      await pump(tester);
      await attach(tester);
      expect(find.text('Plik duży.png jest większy niż 10 B.'), findsOneWidget);
      expect(find.byType(RcTextField), findsNothing);
      final send = tester.widget<RcButton>(
        find.ancestor(
          of: inDialog(find.text('Wyślij')),
          matching: find.byType(RcButton),
        ),
      );
      expect(send.onPressed, isNull);

      account.setSettings(const ServerSettings({'FileUpload_Enabled': false}));
      await tester.tap(inDialog(find.text('Anuluj')));
      await tester.pumpAndSettle();
      await attach(tester);
      expect(
        find.text('Wysyłanie plików jest wyłączone na serwerze.'),
        findsOneWidget,
      );
    });

    testWidgets('w rozmowie bezpośredniej zasada FileUpload_Enabled_Direct', (
      tester,
    ) async {
      account.setSettings(
        const ServerSettings({'FileUpload_Enabled_Direct': false}),
      );
      deps.picker.picked = [
        memoryFile('a.txt', const [1]),
      ];
      await pump(tester, rid: 'd1');
      await tester.pump();
      await attach(tester);
      expect(
        find.text('W rozmowach bezpośrednich nie można wysyłać plików.'),
        findsOneWidget,
      );
    });

    testWidgets('błąd wyboru plików: komunikat', (tester) async {
      deps.picker.pickError = Exception('brak dostępu');
      await pump(tester);
      await attach(tester);
      expect(find.text('Nie udało się odczytać plików.'), findsOneWidget);
    });

    testWidgets('Ctrl+V: obraz ze schowka do okna, bez pliku zwykły tekst', (
      tester,
    ) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => switch (call.method) {
          'Clipboard.getData' => {'text': 'wklejony'},
          'Clipboard.hasStrings' => {'value': true},
          _ => null,
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      Future<void> paste() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      await pump(tester);
      await focusField(tester);
      await paste();
      expect(controller(tester).text, 'wklejony');
      expect(find.byType(UploadDialog), findsNothing);

      deps.picker.clipboard = [memoryFile('image.png', tinyPng)];
      await paste();
      expect(find.byType(UploadDialog), findsOneWidget);
      expect(find.text('image.png'), findsOneWidget);
      expect(controller(tester).text, 'wklejony');
      expect(deps.picker.pastes, 2);
    });

    testWidgets('upuszczony plik: podpowiedź nad polem, potem okno', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('upuszczenie');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/notatka.txt')..writeAsStringSync('abc');
      await pump(tester);
      final center = tester.getCenter(find.byType(RcComposer));
      Future<void> platform(String method, Object arguments) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            'desktop_drop',
            const StandardMethodCodec().encodeMethodCall(
              MethodCall(method, arguments),
            ),
            (_) {},
          );

      await platform('entered', [center.dx, center.dy]);
      await tester.pump();
      expect(find.text('Upuść pliki, aby je wysłać'), findsOneWidget);
      await tester.runAsync(() async {
        await platform('performOperation', [file.path]);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.text('Upuść pliki, aby je wysłać'), findsNothing);
      expect(find.text('notatka.txt'), findsOneWidget);
      expect(find.text('3 B'), findsOneWidget);
    });

    testWidgets('upuszczenie w pokoju bez pisania nic nie robi', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('upuszczenie');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/notatka.txt')..writeAsStringSync('abc');
      await pump(tester, rid: 'ro');
      await tester.pump();
      final center = tester.getCenter(find.byType(ComposerBar));
      Future<void> platform(String method, Object arguments) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            'desktop_drop',
            const StandardMethodCodec().encodeMethodCall(
              MethodCall(method, arguments),
            ),
            (_) {},
          );

      await platform('entered', [center.dx, center.dy]);
      await tester.pump();
      expect(find.text('Upuść pliki, aby je wysłać'), findsNothing);
      await tester.runAsync(() async {
        await platform('performOperation', [file.path]);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.byType(UploadDialog), findsNothing);
      expect(deps.api.calls, isEmpty);
    });

    testWidgets('postęp wysyłki nie jest ogłaszany, błąd tak', (tester) async {
      final semantics = tester.ensureSemantics();
      deps.picker.picked = [
        memoryFile('a.txt', const [1, 2]),
      ];
      deps.api.uploadGate = Completer<void>();
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('Dołącz pliki'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(UploadDialog),
          matching: find.text('Wyślij'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.textContaining('Wysyłanie…')),
        isSemantics(isLiveRegion: false),
      );
      await tester.tap(find.bySemanticsLabel('Przerwij wysyłanie a.txt'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Wysyłanie przerwane')),
        isSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });
  });

  group('wiadomość głosowa', () {
    late FakeVoiceEngine engine;
    late DateTime now;
    late StreamController<void> ticks;
    VoiceLimits? limits;

    setUp(() {
      engine = FakeVoiceEngine();
      now = t0;
      ticks = StreamController<void>.broadcast();
      limits = null;
    });

    VoiceRecorderCubit recorder(VoiceLimits serverLimits) {
      limits = serverLimits;
      return VoiceRecorderCubit(
        engine,
        limits: serverLimits,
        clock: () => now,
        ticks: (_) => ticks.stream,
      );
    }

    Finder mic() => find.bySemanticsLabel('Wiadomość głosowa');

    RcIconButton micButton(WidgetTester tester) => tester.widget<RcIconButton>(
      find.byWidgetPredicate((w) => w is RcIconButton && w.icon == RcIcons.mic),
    );

    /// Cubit nagrywania czeka na `cancel()` subskrypcji, a gotowa przyszłość z tego
    /// wywołania kończy się w prawdziwej pętli, nie w zegarze testu: przeplatanie obu.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<void> record(WidgetTester tester, Duration length) async {
      await tester.tap(mic());
      await tester.pump();
      await tester.pump();
      now = now.add(length);
      ticks.add(null);
      await tester.pump();
      await tester.pump();
    }

    Future<void> recordIn(
      WidgetTester tester, {
      String rid = 'r1',
      String? threadId,
    }) => pump(tester, rid: rid, threadId: threadId, voiceRecorder: recorder);

    testWidgets('nagrywanie: czas zamiast pola, zakończ wysyła przez kolejkę', (
      tester,
    ) async {
      drafts.write('r1', 'szkic');
      await recordIn(tester);
      await record(tester, const Duration(seconds: 3));
      expect(engine.starts, 1);
      expect(find.byType(RcVoiceRecorder), findsOneWidget);
      expect(find.text('00:03'), findsOneWidget);
      expect(field, findsNothing);
      expect(micButton(tester).onPressed, isNull);
      expect(
        find.bySemanticsLabel('Nagrywanie wiadomości głosowej'),
        findsOneWidget,
      );

      // Mikrofon znika, fokus na „zakończ”: Enter kończy i wysyła.
      expect(
        tester.binding.focusManager.primaryFocus?.debugLabel,
        'zakończ nagrywanie',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(engine.stops, 1);
      expect(deps.api.calls, hasLength(2));
      expect(
        deps.api.calls.first,
        matches(RegExp(r'^upload r1 nagranie-.*\.m4a$')),
      );
      expect(deps.api.calls.last, 'confirm r1 F1');
      expect(deps.api.uploadedBytes['F1'], engine.result);
      // Pole wraca ze szkicem; nagranie nie jest tekstem wiadomości.
      expect(find.byType(RcVoiceRecorder), findsNothing);
      expect(controller(tester).text, 'szkic');
      expect(sends(), isEmpty);
    });

    testWidgets(
      'poziom głośności i takty w tej samej sekundzie nie przebudowują pola',
      (tester) async {
        await recordIn(tester);
        await record(tester, const Duration(seconds: 2));
        RcVoiceRecorder shown() => tester.widget(find.byType(RcVoiceRecorder));
        final before = shown();

        engine.levelController.add(0.5);
        await tester.pump();
        now = now.add(const Duration(milliseconds: 300));
        ticks.add(null);
        await tester.pump();
        expect(identical(shown(), before), isTrue);

        now = now.add(const Duration(seconds: 1));
        ticks.add(null);
        await tester.pump();
        await tester.pump();
        expect(find.text('00:03'), findsOneWidget);
      },
    );

    testWidgets('w wątku nagranie idzie do wątku', (tester) async {
      await recordIn(tester, threadId: 'p1');
      await record(tester, const Duration(seconds: 2));
      await tester.tap(find.bySemanticsLabel('Zakończ nagrywanie i wyślij'));
      await settle(tester);
      expect(deps.api.messages.single.threadId, 'p1');
    });

    testWidgets('anuluj: silnik przerwany, nic nie idzie, fokus w polu', (
      tester,
    ) async {
      await recordIn(tester);
      await record(tester, const Duration(seconds: 2));
      await tester.tap(find.bySemanticsLabel('Anuluj nagrywanie'));
      await settle(tester);
      expect(engine.cancels, 1);
      expect(deps.api.calls, isEmpty);
      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    });

    testWidgets('za krótkie, za duże i bez zgody: komunikat, bez wysyłki', (
      tester,
    ) async {
      account.setSettings(
        const ServerSettings({'FileUpload_MaxFileSize': 100}),
      );
      await recordIn(tester);

      await record(tester, const Duration(milliseconds: 300));
      expect(limits!.maxBytes, 100);
      await tester.tap(find.bySemanticsLabel('Zakończ nagrywanie i wyślij'));
      await settle(tester);
      expect(find.text('Nagranie jest za krótkie'), findsOneWidget);
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .clearSnackBars();
      await settle(tester);

      await record(tester, const Duration(seconds: 2));
      await tester.tap(find.bySemanticsLabel('Zakończ nagrywanie i wyślij'));
      await settle(tester);
      expect(
        find.text('Nagranie przekracza limit rozmiaru pliku'),
        findsOneWidget,
      );
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .clearSnackBars();
      await settle(tester);

      engine.permission = MicPermission.permanentlyDenied;
      await tester.tap(mic());
      await settle(tester);
      expect(
        find.text(
          'Dostęp do mikrofonu jest wyłączony. Włącz go w ustawieniach systemu.',
        ),
        findsOneWidget,
      );
      expect(field, findsOneWidget);
      expect(deps.api.calls, isEmpty);
    });

    testWidgets('brak nagrywarki: komunikat o narzędziach', (tester) async {
      engine.startError = Exception('brak parecord');
      await recordIn(tester);
      await tester.tap(mic());
      await settle(tester);
      expect(find.textContaining('Nagrywanie niedostępne'), findsOneWidget);
      expect(field, findsOneWidget);
    });

    testWidgets('limit czasu: nagranie czeka, zakończ wysyła', (tester) async {
      await recordIn(tester);
      await record(tester, const Duration(minutes: 10));
      await settle(tester);
      expect(
        find.text('Osiągnięto limit nagrania. Wyślij je albo odrzuć.'),
        findsOneWidget,
      );
      expect(deps.api.calls, isEmpty);
      expect(find.text('10:00'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Zakończ nagrywanie i wyślij'));
      await settle(tester);
      expect(deps.api.calls, hasLength(2));
    });

    testWidgets('serwer: wyłączone nagrania, pliki albo typ', (tester) async {
      await recordIn(tester);
      expect(micButton(tester).onPressed, isNotNull);
      for (final (settings, reason) in [
        (
          {'Message_AudioRecorderEnabled': false},
          'Nagrywanie wiadomości głosowych jest wyłączone',
        ),
        ({'FileUpload_Enabled': false}, 'Wysyłanie plików jest wyłączone'),
        (
          {'FileUpload_MediaTypeWhiteList': 'image/*'},
          'Serwer nie przyjmuje nagrań',
        ),
        (
          {'FileUpload_MediaTypeBlackList': 'audio/mp4'},
          'Serwer nie przyjmuje nagrań',
        ),
      ]) {
        account.setSettings(ServerSettings(settings));
        await tester.pump();
        expect(micButton(tester).onPressed, isNull, reason: reason);
        expect(micButton(tester).semanticLabel, reason);
      }
    });

    testWidgets('zmiana pokoju przerywa nagrywanie i zwalnia mikrofon', (
      tester,
    ) async {
      await recordIn(tester);
      await record(tester, const Duration(seconds: 2));
      await recordIn(tester, rid: 'd1');
      await settle(tester);
      expect(engine.cancels, 1);
      expect(engine.disposed, isTrue);
      expect(find.byType(RcVoiceRecorder), findsNothing);
      expect(deps.api.calls, isEmpty);
      // Nagranie nie znika po cichu (to samo przy przełączeniu konta).
      expect(
        find.text('Nagrywanie przerwane, nagranie nie zostało wysłane.'),
        findsOneWidget,
      );
    });

    testWidgets('bez nagrywania zmiana pokoju bez komunikatu', (tester) async {
      await recordIn(tester);
      await recordIn(tester, rid: 'd1');
      await settle(tester);
      expect(
        find.text('Nagrywanie przerwane, nagranie nie zostało wysłane.'),
        findsNothing,
      );
    });

    testWidgets('pokój zablokowany w trakcie: nagrywanie przerwane', (
      tester,
    ) async {
      await recordIn(tester);
      await record(tester, const Duration(seconds: 2));
      account.rooms.emit([
        roomEntry(archived: true),
        ...account.rooms.current.skip(1),
      ]);
      await settle(tester);
      expect(engine.cancels, 1);
      expect(find.byType(RcVoiceRecorder), findsNothing);
      expect(find.text('Ten pokój jest zarchiwizowany.'), findsOneWidget);
      expect(deps.api.calls, isEmpty);
    });

    testWidgets('zamknięcie ekranu przerywa nagrywanie', (tester) async {
      await recordIn(tester);
      await record(tester, const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(engine.disposed, isTrue);
      expect(engine.recording, isFalse);
    });

    testWidgets('aplikacja w tle: nagranie czeka na decyzję', (tester) async {
      await recordIn(tester);
      await record(tester, const Duration(seconds: 2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await settle(tester);
      expect(engine.stops, 1);
      expect(find.byType(RcVoiceRecorder), findsOneWidget);
      expect(deps.api.calls, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.bySemanticsLabel('Anuluj nagrywanie'));
      await settle(tester);
      expect(find.byType(RcVoiceRecorder), findsNothing);
      expect(deps.api.calls, isEmpty);
    });

    testWidgets(
      'małe okno, duże pismo: nagrywanie mieści się bez przepełnienia',
      (tester) async {
        for (final scale in [1.5, 2.0]) {
          await pump(
            tester,
            width: 320,
            textScale: scale,
            profile: RcInputProfile.touch,
            voiceRecorder: recorder,
          );
          await record(tester, const Duration(seconds: 2));
          expect(tester.takeException(), isNull);
          expect(find.text('00:02'), findsOneWidget);
          await tester.tap(find.bySemanticsLabel('Anuluj nagrywanie'));
          await settle(tester);
        }
      },
    );
  });

  group('formatowanie', () {
    testWidgets(
      'Link: okno z zaznaczonym tekstem, wynik w miejscu zaznaczenia',
      (tester) async {
        await pump(tester);
        await tester.enterText(field, 'zobacz strona teraz');
        controller(tester).selection = const TextSelection(
          baseOffset: 7,
          extentOffset: 13,
        );
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Link'));
        await tester.pumpAndSettle();
        expect(find.byType(AddLinkForm), findsOneWidget);
        final fields = find.descendant(
          of: find.byType(AddLinkForm),
          matching: find.byType(TextField),
        );
        expect(
          tester.widget<TextField>(fields.first).controller!.text,
          'strona',
        );
        // Adres ma fokus, bo tekst już jest; bez adresu „Dodaj” nieaktywne.
        expect(
          tester.widget<TextField>(fields.last).focusNode!.hasFocus,
          isTrue,
        );
        RcButton add() =>
            tester.widget<RcButton>(find.widgetWithText(RcButton, 'Dodaj'));
        expect(add().onPressed, isNull);

        tester.testTextInput.enterText('zly adres');
        await tester.pump();
        expect(find.text('Nieprawidłowy adres'), findsOneWidget);
        tester.testTextInput.enterText('');
        await tester.pump();
        expect(find.text('Podaj adres'), findsOneWidget);

        tester.testTextInput.enterText('https://example.com/a');
        await tester.pump();
        expect(add().onPressed, isNotNull);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.byType(AddLinkForm), findsNothing);
        expect(
          controller(tester).text,
          'zobacz [strona](https://example.com/a) teraz',
        );
        expect(controller(tester).selection.baseOffset, 38);
        expect(sends(), isEmpty);
      },
    );

    testWidgets('Link: anulowanie nic nie zmienia, fokus wraca do pola', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(field, 'tekst');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Link'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
      await tester.pumpAndSettle();
      expect(controller(tester).text, 'tekst');
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    });

    testWidgets('KaTeX: pomoc składni, a z Katex_Enabled=false bez przycisku', (
      tester,
    ) async {
      final launched = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          launched.add((call.arguments as Map)['url'] as String);
          return true;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        ),
      );
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('KaTeX'));
      await tester.pumpAndSettle();
      expect(launched, ['https://khan.github.io/KaTeX/function-support.html']);

      account.setSettings(const ServerSettings({'Katex_Enabled': false}));
      await tester.pump();
      expect(find.bySemanticsLabel('KaTeX'), findsNothing);
    });
  });

  group('cytaty', () {
    testWidgets('cytat nad polem z autorem i treścią; usunięcie', (
      tester,
    ) async {
      final (_, composer) = await pump(tester);
      composer.addQuote('https://chat.example.com/channel/r1?msg=foreign');
      await tester.pumpAndSettle();
      expect(find.text('bob'), findsOneWidget);
      expect(find.text('treść foreign'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('treść foreign')).dy,
        lessThan(tester.getTopLeft(find.byType(TextField)).dy),
      );
      // Sam cytat wystarczy do wysłania.
      expect(composer.state.canSubmit, isTrue);

      await tester.tap(find.bySemanticsLabel('Usuń cytat'));
      await tester.pump();
      expect(composer.state.quotes, isEmpty);
      expect(find.text('treść foreign'), findsNothing);
    });

    testWidgets('wiadomość spoza osi: z operacji, nieznana jako niedostępna', (
      tester,
    ) async {
      final (_, composer) = await pump(tester);
      composer.addQuote('https://chat.example.com/channel/r1?msg=brak');
      await tester.pumpAndSettle();
      expect(find.text('Wiadomość niedostępna'), findsOneWidget);
    });
  });

  group('tekst i kursor zostają', () {
    Future<void> typeWithCursor(WidgetTester tester) async {
      await type(tester, 'abcdef');
      controller(tester).selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 4,
      );
      await tester.pump();
    }

    void expectRestored(WidgetTester tester) {
      expect(controller(tester).text, 'abcdef');
      expect(
        controller(tester).selection,
        const TextSelection(baseOffset: 2, extentOffset: 4),
      );
    }

    testWidgets('przy zmianie pokoju i powrocie', (tester) async {
      await pump(tester);
      await typeWithCursor(tester);
      await pump(tester, rid: 'd1');
      expect(controller(tester).text, '');
      await type(tester, 'inny');
      await pump(tester);
      expectRestored(tester);
      await pump(tester, rid: 'd1');
      expect(controller(tester).text, 'inny');
    });

    testWidgets(
      'szkic zmieniony poza polem (inne urządzenie): kursor na końcu',
      (tester) async {
        await pump(tester);
        await typeWithCursor(tester);
        await pump(tester, rid: 'd1');
        drafts.write('r1', 'z telefonu');
        await pump(tester);
        expect(controller(tester).text, 'z telefonu');
        expect(
          controller(tester).selection,
          const TextSelection.collapsed(offset: 10),
        );
      },
    );

    testWidgets('przy przebudowie po zmianie okna', (tester) async {
      final cubits = await pump(tester);
      await typeWithCursor(tester);
      await pump(tester, reuse: cubits, nested: true, width: 320);
      expectRestored(tester);
    });

    testWidgets('przy zmianie motywu, z fokusem', (tester) async {
      final cubits = await pump(tester);
      await focusField(tester);
      await typeWithCursor(tester);
      final before = controller(tester);
      await pump(tester, reuse: cubits, theme: 'dark');
      expect(identical(controller(tester), before), isTrue);
      expectRestored(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    });
  });

  group('dostępność i małe okno', () {
    testWidgets('przyciski paska mają etykiety, wiersze podpowiedzi stan', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Emoji')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Dołącz pliki')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await type(tester, '@b');
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('bob, Bob Kowal, Z ostatnich wiadomości'),
        ),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    for (final profile in RcInputProfile.values) {
      for (final scale in [1.5, 2.0]) {
        testWidgets(
          '${profile.name}, skala $scale, szer. 320: podpowiedzi, cytat, '
          'wysyłki, emoji i okno plików bez przepełnień',
          (tester) async {
            tester.view.physicalSize = const Size(320, 700);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            deps.picker.picked = [
              memoryFile('bardzo-długa-nazwa-pliku-do-wysłania.png', tinyPng),
            ];
            deps.api.uploadGate = Completer<void>();
            final (_, composer) = await pump(
              tester,
              width: 320,
              textScale: scale,
              profile: profile,
              permissions: {'mention-all', 'mention-here'},
            );
            composer.addQuote(
              'https://chat.example.com/channel/r1?msg=foreign',
            );
            await type(tester, '@');
            expect(find.byType(ComposerSuggestionsList), findsOneWidget);
            expect(tester.takeException(), isNull);

            await tester.tap(find.bySemanticsLabel('Dołącz pliki'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await tester.tap(
              find.descendant(
                of: find.byType(UploadDialog),
                matching: find.text('Wyślij'),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byType(LinearProgressIndicator), findsOneWidget);
            expect(tester.takeException(), isNull);

            await tester.tap(find.bySemanticsLabel('Emoji'));
            await tester.pumpAndSettle();
            expect(find.byType(EmojiPicker), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
  group('aparat na telefonie', () {
    late _FakeCamera camera;

    setUp(() => camera = _FakeCamera());
    tearDown(() => CaptureRecovery.shared = null);

    Future<void> choose(WidgetTester tester, String item) async {
      await tester.tap(find.bySemanticsLabel('Dołącz pliki'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    testWidgets('spinacz: menu z aparatem, filmem, galerią i plikami', (
      tester,
    ) async {
      deps.picker.picked = [
        memoryFile('z dysku.txt', const [1]),
      ];
      await pump(tester, profile: RcInputProfile.touch, camera: camera);
      await tester.tap(find.bySemanticsLabel('Dołącz pliki'));
      await tester.pumpAndSettle();
      for (final item in ['Zrób zdjęcie', 'Nagraj film', 'Zdjęcia i filmy']) {
        expect(find.text(item), findsOneWidget);
      }
      await tester.tap(find.text('Pliki'));
      await tester.pumpAndSettle();
      expect(camera.asked, isEmpty);
      expect(find.text('z dysku.txt'), findsOneWidget);
    });

    testWidgets('zdjęcie i film z aparatu, galeria: okno wysyłki', (
      tester,
    ) async {
      await pump(tester, profile: RcInputProfile.touch, camera: camera);
      final cases = {
        'Zrób zdjęcie': CaptureKind.photo,
        'Nagraj film': CaptureKind.video,
        'Zdjęcia i filmy': CaptureKind.gallery,
      };
      for (final MapEntry(key: item, value: kind) in cases.entries) {
        camera.result = [memoryFile('${kind.name}.jpg', tinyPng)];
        await choose(tester, item);
        expect(camera.asked.last, kind);
        expect(
          find.descendant(
            of: find.byType(UploadDialog),
            matching: find.text('${kind.name}.jpg'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Anuluj'));
        await tester.pumpAndSettle();
      }
      expect(deps.api.calls, isEmpty);
    });

    testWidgets('odmowa i brak aparatu: zrozumiały komunikat, bez okna', (
      tester,
    ) async {
      await pump(tester, profile: RcInputProfile.touch, camera: camera);
      camera.error = const CaptureDenied(CaptureKind.photo);
      await choose(tester, 'Zrób zdjęcie');
      expect(find.textContaining('nie ma dostępu do aparatu'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(ComposerBar)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      camera.error = const CaptureDenied(CaptureKind.gallery);
      await choose(tester, 'Zdjęcia i filmy');
      expect(find.textContaining('nie ma dostępu do zdjęć'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(ComposerBar)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      camera.error = const CaptureUnavailable();
      await choose(tester, 'Nagraj film');
      expect(find.textContaining('aparatu'), findsOneWidget);
      expect(find.byType(UploadDialog), findsNothing);
    });

    testWidgets('niewysłane zdjęcie z aparatu znika z dysku', (tester) async {
      final file = (await tester.runAsync(() async {
        final temp = await Directory.systemTemp.createTemp('f43-test-');
        addTearDown(() => temp.delete(recursive: true));
        final raw = File('${temp.path}/raw.jpg')..writeAsBytesSync(tinyPng);
        return adoptCapturedFile(raw.path, name: 'IMG_1.jpg', root: temp);
      }))!;
      final path = (file as DiskMediaSource).path;
      camera.result = [file];
      await pump(tester, profile: RcInputProfile.touch, camera: camera);
      await choose(tester, 'Zrób zdjęcie');
      expect(find.text('IMG_1.jpg'), findsWidgets);
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect(File(path).existsSync(), isFalse);
    });

    testWidgets(
      'zdjęcie odzyskane po zamknięciu przez system wraca do swojego pola',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
        final recovery = CaptureRecovery(prefs: prefs, camera: camera);
        CaptureRecovery.shared = recovery;
        final target = CaptureTarget(
          accountKey: testSession().accountKey,
          rid: 'r1',
        );
        await tester.runAsync(() => recovery.remember(target));
        camera.lost = [memoryFile('IMG_odzyskane.jpg', tinyPng)];
        await tester.runAsync(recovery.recover);

        await pump(tester, rid: 'r2', camera: camera);
        await tester.pumpAndSettle();
        expect(find.byType(UploadDialog), findsNothing, reason: 'inny pokój');

        await pump(tester, camera: camera);
        await tester.pumpAndSettle();
        expect(find.text('IMG_odzyskane.jpg'), findsWidgets);
        expect(recovery.pending, isNull);
      },
    );

    testWidgets('aparat zapamiętuje pole na czas pracy i potem zapomina', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
      CaptureRecovery.shared = CaptureRecovery(prefs: prefs, camera: camera);
      final opened = Completer<List<MediaSource>>();
      camera.pending = opened;
      await pump(tester, profile: RcInputProfile.touch, camera: camera);
      await choose(tester, 'Zrób zdjęcie');
      expect(
        jsonDecode(prefs.getString('aparat.otwarty_z')!),
        CaptureTarget(accountKey: testSession().accountKey, rid: 'r1').toJson(),
      );
      opened.complete(const []);
      await tester.pumpAndSettle();
      expect(prefs.getString('aparat.otwarty_z'), isNull);
    });
  });
}

/// Uprawnienia ustalone w teście.
class _Permissions extends Cubit<Permissions> {
  _Permissions(super.initialState);
}

/// Aparat telefonu: zapisuje, o co go poproszono, i oddaje ustalone pliki albo błąd.
class _FakeCamera implements DeviceCamera {
  final asked = <CaptureKind>[];
  List<MediaSource> result = const [];
  List<MediaSource> lost = const [];
  Exception? error;
  Completer<List<MediaSource>>? pending;

  @override
  bool get supported => true;

  @override
  Future<List<MediaSource>> capture(CaptureKind kind) async {
    asked.add(kind);
    if (pending case final pending?) return pending.future;
    if (error case final error?) throw error;
    return result;
  }

  @override
  Future<List<MediaSource>> recoverLost() async => lost;
}
