import 'dart:async';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../helpers/jump_fakes.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

const _wide = Size(1000, 700);

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  setUp(() => deps = RoomPageDeps(messages: conversation(30)));

  Future<void> pump(
    WidgetTester tester, {
    String? location,
    Size size = _wide,
    double textScale = 1,
    List<RoomPanel>? panels,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await deps.start();
    await tester.pumpWidget(
      roomApp(
        deps,
        location: location,
        panels: panels,
        router: (value) => router = value,
      ),
    );
    await tester.pumpAndSettle();
  }

  Uri location() => router.routerDelegate.currentConfiguration.uri;

  Finder tile(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(RcMessageTile));

  bool highlighted(WidgetTester tester, String text) =>
      tester.widget<RcMessageTile>(tile(text)).highlighted;

  bool onScreen(WidgetTester tester, String text) {
    final finder = find.text(text);
    if (finder.evaluate().isEmpty) return false;
    final rect = tester.getRect(finder);
    return rect.top >= 0 && rect.bottom <= _wide.height;
  }

  String? snackbar(WidgetTester tester) => find
      .descendant(of: find.byType(SnackBar), matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .firstOrNull;

  final recent = find.text('Przejdź do najnowszych');

  group('wiadomość na osi pokoju', () {
    setUp(() => deps.operations.found['m3'] = message('m3'));

    testWidgets('?msg= przewija do niej, wyróżnia i znika z adresu', (
      tester,
    ) async {
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 'm3'));
      expect(onScreen(tester, 'Wiadomość 3'), isTrue);
      expect(onScreen(tester, 'Wiadomość 29'), isFalse);
      expect(highlighted(tester, 'Wiadomość 3'), isTrue);
      expect(location().queryParameters, isEmpty);
      expect(location().path, '/pokoj/r1');
      expect(recent, findsOneWidget);

      deps.clock.advance(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(highlighted(tester, 'Wiadomość 3'), isFalse);

      await tester.tap(recent);
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Wiadomość 29'), isTrue);
      expect(recent, findsNothing);
    });

    testWidgets('ponowne przejście do tej samej wiadomości znów przewija', (
      tester,
    ) async {
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 'm3'));
      await tester.tap(recent);
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Wiadomość 3'), isFalse);

      router.go(Routes.withMessage(Routes.room('r1'), 'm3'));
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Wiadomość 3'), isTrue);
      expect(highlighted(tester, 'Wiadomość 3'), isTrue);
    });

    testWidgets('permalink w wiadomości przechodzi do niej w pokoju', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: [
          message(
            'link',
            text: 'Zobacz https://chat.example.com/channel/r1?msg=m3',
            after: const Duration(hours: 1),
          ),
          ...conversation(30),
        ],
      );
      deps.operations.found['m3'] = message('m3');
      await pump(tester);
      await tester.tap(
        find.textContaining('chat.example.com', findRichText: true),
      );
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Wiadomość 3'), isTrue);
      expect(highlighted(tester, 'Wiadomość 3'), isTrue);
      expect(location().toString(), '/pokoj/r1');
    });
  });

  group('okno historii', () {
    late FakeMessageWindow window;

    setUp(() {
      deps = RoomPageDeps(messages: conversation(30))
        ..operations.found['s2'] = message('s2');
      window = FakeMessageWindow(
        rid: 'r1',
        targetId: 's2',
        snapshot: windowOf([
          for (var i = 4; i >= 0; i--)
            message(
              's$i',
              text: 'Stara $i',
              after: Duration(days: -30, minutes: i),
            ),
        ], hasOlder: false),
      );
      deps.operations.window = window;
    });

    testWidgets('pokazuje okno z wyróżnieniem; powrót do najnowszych', (
      tester,
    ) async {
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 's2'));
      expect(onScreen(tester, 'Stara 2'), isTrue);
      expect(highlighted(tester, 'Stara 2'), isTrue);
      expect(find.text('Wiadomość 29'), findsNothing);
      expect(find.text('Początek rozmowy'), findsOneWidget);
      expect(recent, findsOneWidget);
      // Dół okna widać: prośba o nowszą stronę.
      expect(window.calls, contains('newer'));

      await tester.tap(recent);
      await tester.pumpAndSettle();
      expect(window.calls, contains('close'));
      expect(find.text('Stara 2'), findsNothing);
      expect(onScreen(tester, 'Wiadomość 29'), isTrue);
      expect(recent, findsNothing);
    });

    testWidgets('nowsza strona łączy okno z osią pokoju', (tester) async {
      window.newer = joinedWindow;
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 's2'));
      expect(window.calls, containsAllInOrder(['newer', 'close']));
      expect(find.text('Stara 2'), findsNothing);
      expect(find.byType(RcMessageTile), findsWidgets);
    });

    testWidgets('po połączeniu z osią starsze od skoku nie są „nowe”', (
      tester,
    ) async {
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 's2'));
      // Jak w repozytorium: oś dostaje wiadomości okna, okno się łączy.
      deps.data.messages.setTimeline([
        ...conversation(30),
        for (var i = 4; i >= 0; i--)
          message(
            's$i',
            text: 'Stara $i',
            after: Duration(days: -30, minutes: i),
          ),
      ]);
      window.set(joinedWindow);
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Stara 2'), isTrue);
      expect(recent, findsOneWidget);
      expect(find.textContaining('nowych wiadomości'), findsNothing);
    });

    testWidgets('własna wiadomość wysłana z okna wraca na dół osi', (
      tester,
    ) async {
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 's2'));
      deps.data.messages.setTimeline([
        message(
          'moja',
          text: 'Moja nowa',
          author: me,
          after: const Duration(hours: 1),
          delivery: DeliveryStatus.pending,
        ),
        ...conversation(30),
      ]);
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Moja nowa'), isTrue);
      expect(find.text('Stara 2'), findsNothing);
      expect(recent, findsNothing);
    });

    testWidgets('cudza nowa wiadomość nie zabiera z okna', (tester) async {
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 's2'));
      deps.data.messages.setTimeline([
        message('cudza', text: 'Cudza nowa', after: const Duration(hours: 1)),
        ...conversation(30),
      ]);
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Stara 2'), isTrue);

      await tester.tap(recent);
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Cudza nowa'), isTrue);
    });

    testWidgets('odpowiedź komendy w oknie wraca na dół osi', (tester) async {
      deps.commands = FakeCommandsApi();
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 's2'));
      deps.realtime.emit(
        EphemeralMessageReceived(
          message(
            'tylko-ja',
            text: 'Odpowiedź komendy',
            after: const Duration(hours: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Odpowiedź komendy'), isTrue);
      expect(find.text('Stara 2'), findsNothing);
    });

    testWidgets('strona przyszła przed końcem doczytywania: przy krawędzi '
        'doczytuje dalej', (tester) async {
      final done = Completer<void>();
      window
        ..pageDone = done.future
        ..newer = windowOf([
          message('s5', text: 'Stara 5', after: const Duration(days: -29)),
          for (var i = 4; i >= 0; i--)
            message(
              's$i',
              text: 'Stara $i',
              after: Duration(days: -30, minutes: i),
            ),
        ], hasOlder: false);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = _wide;
      addTearDown(tester.view.reset);
      await deps.start();
      await tester.pumpWidget(
        roomApp(
          deps,
          location: Routes.withMessage(Routes.room('r1'), 's2'),
          router: (value) => router = value,
        ),
      );
      // Wskaźnik doczytywania kręci się do końca strony, więc bez pumpAndSettle.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Stara 5'), findsOneWidget);
      expect(window.calls.where((c) => c == 'newer'), hasLength(1));
      done.complete();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      // Dół okna nadal widać: kolejna strona.
      expect(window.calls.where((c) => c == 'newer'), hasLength(2));
    });

    testWidgets('w oknie menu wiadomości działa', (tester) async {
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 's2'));
      final gesture = await tester.startGesture(
        tester.getCenter(tile('Stara 2')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dodaj gwiazdkę').last);
      await tester.pumpAndSettle();
      expect(deps.operations.calls, contains('star s2 true'));
    });
  });

  testWidgets('nieznana wiadomość: komunikat, oś bez zmian', (tester) async {
    await pump(tester, location: Routes.withMessage(Routes.room('r1'), 'x'));
    expect(snackbar(tester), 'Nie znaleziono wiadomości.');
    expect(onScreen(tester, 'Wiadomość 29'), isTrue);
    expect(location().queryParameters, isEmpty);
  });

  testWidgets('odpowiedź w wątku otwiera panel wątku z wyróżnieniem', (
    tester,
  ) async {
    final reply = message('t1', threadId: 'm5', text: 'Odpowiedź w wątku');
    deps.operations.found['t1'] = reply;
    deps.threadData.snapshot = ThreadSnapshot(
      parent: message('m5', text: 'Początek wątku'),
      replies: [reply],
      hasOlder: false,
      loaded: true,
    );
    await pump(
      tester,
      location: Routes.withMessage(Routes.room('r1'), 't1'),
      panels: roomPanels,
    );
    expect(location().path, '/pokoj/r1/watek/m5');
    expect(location().queryParameters, isEmpty);
    expect(highlighted(tester, 'Odpowiedź w wątku'), isTrue);
  });

  testWidgets('odpowiedź spoza pobranej części wątku: doczytuje i wyróżnia', (
    tester,
  ) async {
    final reply = message('t1', threadId: 'm5', text: 'Stara odpowiedź');
    final parent = message('m5', text: 'Początek wątku');
    final recent = [
      for (var i = 40; i > 0; i--)
        message(
          'r$i',
          threadId: 'm5',
          text: 'Odpowiedź $i',
          after: Duration(minutes: i),
        ),
    ];
    deps.operations.found['t1'] = reply;
    deps.threadData
      ..snapshot = ThreadSnapshot(
        parent: parent,
        replies: recent,
        hasOlder: true,
        loaded: true,
      )
      ..older = ThreadSnapshot(
        parent: parent,
        replies: [...recent, reply],
        hasOlder: false,
        loaded: true,
      )
      ..hasOlder = false;
    await pump(
      tester,
      location: Routes.withMessage(Routes.room('r1'), 't1'),
      panels: roomPanels,
    );
    expect(deps.threadData.calls, contains('older m5'));
    expect(onScreen(tester, 'Stara odpowiedź'), isTrue);
    expect(highlighted(tester, 'Stara odpowiedź'), isTrue);
  });

  group('przewijanie po skoku (NAP-13)', () {
    setUp(() {
      // Różne wysokości kafelków, jak w prawdziwej rozmowie.
      deps = RoomPageDeps(
        messages: [
          for (final m in conversation(300))
            m.copyWith(
              text: [
                m.text,
                for (var i = 0; i < m.text.length % 7; i++) 'linia $i',
              ].join('\n'),
            ),
        ],
      );
      deps.data.messages.hasOlder = false;
      deps.operations.found['m100'] = message('m100');
    });

    Future<void> wheel(WidgetTester tester, double dy, int times) async {
      final center = tester.getCenter(find.byType(CustomScrollView));
      for (var i = 0; i < times; i++) {
        tester.binding.handlePointerEvent(
          PointerScrollEvent(position: center, scrollDelta: Offset(0, dy)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('szybkie kółko w górę i w dół dochodzi do końców osi', (
      tester,
    ) async {
      await pump(
        tester,
        location: Routes.withMessage(Routes.room('r1'), 'm100'),
      );
      expect(onScreen(tester, 'Wiadomość 100'), isTrue);
      await wheel(tester, 2000, 40);
      expect(onScreen(tester, 'Wiadomość 299'), isTrue);
      expect(recent, findsNothing);
      await wheel(tester, -2000, 40);
      expect(onScreen(tester, 'Wiadomość 0'), isTrue);
      expect(find.text('Początek rozmowy'), findsOneWidget);
    });

    testWidgets('„Przejdź do najnowszych” po skoku i przewinięciu: sam dół', (
      tester,
    ) async {
      await pump(
        tester,
        location: Routes.withMessage(Routes.room('r1'), 'm100'),
      );
      await wheel(tester, -2000, 40);
      expect(onScreen(tester, 'Wiadomość 0'), isTrue);
      await tester.tap(recent);
      await tester.pumpAndSettle();
      expect(onScreen(tester, 'Wiadomość 299'), isTrue);
      expect(recent, findsNothing);
    });

    testWidgets('NAP-35: kółkiem do samego dołu — przycisk znika, choć ostatni '
        'krok tylko poprawił szacowany zasięg', (tester) async {
      deps = RoomPageDeps(
        messages: [
          for (final (i, m) in conversation(300).indexed)
            m.copyWith(
              text: [
                m.text,
                for (var l = 0; l < (i * 7) % 11; l++) 'linia $l',
              ].join('\n'),
            ),
        ],
      );
      deps.data.messages.hasOlder = false;
      deps.operations.found['m3'] = message('m3');
      await pump(tester, location: Routes.withMessage(Routes.room('r1'), 'm3'));
      // Krok dobrany tak, że ostatnie przewinięcie celuje poniżej końca według
      // szacunku, a układ przesuwa koniec dokładnie na pozycję (bez przewinięcia).
      await wheel(tester, 411, 400);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.pixels, position.minScrollExtent);
      expect(onScreen(tester, 'Wiadomość 299'), isTrue);
      expect(recent, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('tekst powiększony dwukrotnie: cel na ekranie', (tester) async {
    deps.operations.found['m3'] = message('m3');
    await pump(
      tester,
      location: Routes.withMessage(Routes.room('r1'), 'm3'),
      textScale: 2,
    );
    expect(onScreen(tester, 'Wiadomość 3'), isTrue);
    expect(recent, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
