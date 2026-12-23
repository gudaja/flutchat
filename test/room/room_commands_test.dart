import 'package:flutchat/src/room/composer/suggestions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

void main() {
  late RoomPageDeps deps;
  late FakeCommandsApi api;

  Future<void> pump(
    WidgetTester tester, {
    RoomEntry? room,
    double scale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1000, 700);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    deps = RoomPageDeps(
      rooms: [
        room ?? roomEntry(roles: ['user']),
      ],
      messages: [message('m1', text: 'pierwsza')],
      settings: const ServerSettings({'E2E_Enable': true}),
    );
    api = FakeCommandsApi(
      serverCommands: const [SlashCommand(command: 'poll', appId: 'poll-app')],
    );
    deps.commands = api;
    await deps.start();
    await tester.pumpWidget(roomApp(deps, theme: RcThemes.light()));
    await tester.pumpAndSettle();
  }

  final field = find.descendant(
    of: find.byType(RcComposer),
    matching: find.byType(TextField),
  );

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
  }

  Message ephemeral(String id, String text) => Message(
    id: id,
    rid: 'r1',
    text: text,
    ts: t0.add(const Duration(hours: 1)),
    author: const UserRef(id: 'rocket.cat', username: 'rocket.cat'),
  );

  testWidgets(
    'komunikat efemeryczny na osi: „Widoczne tylko dla Ciebie” i Zamknij',
    (tester) async {
      await pump(tester);
      await send(tester, '/nieznana abc');
      expect(find.text('Widoczne tylko dla Ciebie'), findsOneWidget);
      expect(find.textContaining('/nieznana'), findsWidgets);
      // Tekst wraca do pola.
      expect(tester.widget<TextField>(field).controller!.text, '/nieznana abc');
      expect(
        find.bySemanticsLabel(RegExp('^Widoczne tylko dla Ciebie, ')),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(RcButton, 'Zamknij'));
      await tester.pumpAndSettle();
      expect(find.text('Widoczne tylko dla Ciebie'), findsNothing);
      expect(find.text('pierwsza'), findsOneWidget);
    },
  );

  testWidgets('komunikat serwera (stream) trafia na oś tego pokoju', (
    tester,
  ) async {
    await pump(tester);
    deps.realtime.emit(
      EphemeralMessageReceived(ephemeral('e1', 'Nie ma takiej osoby')),
    );
    deps.realtime.emit(
      EphemeralMessageReceived(
        Message(
          id: 'e2',
          rid: 'inny',
          text: 'z innego pokoju',
          ts: t0,
          author: const UserRef(id: 'rocket.cat', username: 'rocket.cat'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nie ma takiej osoby'), findsOneWidget);
    expect(find.text('z innego pokoju'), findsNothing);
  });

  testWidgets('komunikat efemeryczny ogłaszany czytnikowi ekranu', (
    tester,
  ) async {
    final announced = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        final map = message! as Map<Object?, Object?>;
        if (map['type'] == 'announce') {
          announced.add((map['data']! as Map)['message'] as String);
        }
        return null;
      },
    );
    await pump(tester);
    // Odpowiedź na komendę jest jedyną informacją, że się nie udała.
    await send(tester, '/nieznana abc');
    await tester.pump(const Duration(seconds: 1));
    expect(announced, [contains('/nieznana')]);

    deps.realtime.emit(
      EphemeralMessageReceived(
        ephemeral(
          'e1',
          'Nie ma takiej osoby',
        ).copyWith(ts: t0.add(const Duration(hours: 3))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(announced.last, contains('Nie ma takiej osoby'));
  });

  testWidgets('pokój szyfrowany: bez komend, tekst idzie jako wiadomość', (
    tester,
  ) async {
    final plain = roomEntry(roles: ['user']);
    await pump(
      tester,
      room: plain.copyWith(room: plain.room!.copyWith(encrypted: true)),
    );
    await tester.enterText(field, '/poll');
    await tester.pump();
    expect(find.byType(ComposerSuggestionsList), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(api.runs, isEmpty);
    expect(deps.data.messages.calls, contains('send r1 /poll'));
  });

  testWidgets('zwykły pokój: komenda serwera zamiast wiadomości', (
    tester,
  ) async {
    await pump(tester);
    await send(tester, '/poll Pytanie');
    expect(api.runs.single.command, 'poll');
    expect(
      deps.data.messages.calls.where((c) => c.startsWith('send')),
      isEmpty,
    );
    // Komenda aplikacji dostaje identyfikator wyzwalacza UiKit, ważny 5 s.
    expect(api.runs.single.triggerId, isNotNull);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('skala 2: komunikat efemeryczny bez przepełnień', (tester) async {
    await pump(tester, scale: 2);
    deps.realtime.emit(
      EphemeralMessageReceived(ephemeral('e1', 'Bardzo długi komunikat ' * 5)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
