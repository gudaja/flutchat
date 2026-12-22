import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import 'fakes.dart';

void main() {
  const minute = Duration(minutes: 1);
  final own = message('own', author: me, after: minute, text: 'stara treść');
  final foreign = message('foreign', after: minute * 2);

  late RoomTestAccount account;
  late FakeRoomRealtime realtime;
  late ComposerDrafts drafts;

  setUp(() {
    account = RoomTestAccount()
      ..rooms.current = [
        roomEntry(),
        roomEntry(rid: 'd1', type: RoomType.direct),
        roomEntry(rid: 'ro', readOnly: true),
      ]
      ..messages.timeline = [foreign, own];
    realtime = FakeRoomRealtime();
    drafts = ComposerDrafts();
  });

  /// Stopka pokoju [rid] na prawdziwych cubitach i atrapach z test/room.
  Future<(RoomCubit, ComposerCubit)> pump(
    WidgetTester tester, {
    String rid = 'r1',
    double width = 800,
    double textScale = 1,
    RcInputProfile profile = RcInputProfile.desktop,
  }) async {
    final room = RoomCubit(
      account: account,
      realtime: realtime,
      session: testSession(),
      rid: rid,
      clock: FakeClock(),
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
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(
          RcThemes.light(metrics: RcMetrics.forProfile(profile)),
        ),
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
                  child: const ComposerBar(),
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

  TextEditingController controller(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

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
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await focusField(tester);
      await key(tester, LogicalKeyboardKey.arrowUp);
      expect(composer.state.isEditing, isTrue);
      await key(tester, LogicalKeyboardKey.escape);
      expect(composer.state.isEditing, isFalse);
      expect(controller(tester).text, '');

      composer
        ..setText('')
        ..startEditing(own);
      await tester.pump();
      await tester.tap(find.text('Anuluj'));
      await tester.pump();
      expect(composer.state.isEditing, isFalse);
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
}
