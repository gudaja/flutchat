import 'dart:async';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/left_entry.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart' show RcContextualBar, RcThreadOriginRow;

import '../helpers/fakes.dart' show FakeRoomRepository;
import '../helpers/local_search_fakes.dart' show FakeArchive, FakeLocalSearch;
import 'fakes.dart';
import 'room_page_harness.dart';

const _user = Me(id: meId, username: 'anna', roles: ['user']);

/// Opuszczony pokój r1 z nieprzeczytanymi z chwili wyjścia.
LeftRoom _left({DateTime? at}) => LeftRoom(
  entry: roomEntry(unread: 3, alert: true),
  leftAt: at ?? t0.add(const Duration(hours: 1)),
  messages: 2,
);

/// Historia zachowana przy wyjściu (`archivedAt` = chwila opuszczenia) i jedna zachowana
/// wcześniej po terminie przechowywania.
List<Message> _kept(DateTime leftAt) => [
  message('m2', text: 'Ostatnia przed wyjściem').copyWith(archivedAt: leftAt),
  message(
    'm1',
    text: 'Stara po terminie',
    after: const Duration(minutes: -5),
  ).copyWith(archivedAt: t0.subtract(const Duration(days: 1))),
];

/// Historia opuszczonego pokoju (ARC-09): tylko do czytania, bez żądań do serwera.
void main() {
  group('reguły', () {
    final left = RoomRules(me: _user, entry: roomEntry(), leftAt: t0);
    final own = message('own', author: me);
    final foreign = message('foreign');

    test('nie da się pisać ani wykonać operacji serwera', () {
      expect(left.isLeft, isTrue);
      expect(left.writeBlock, WriteBlock.left);
      expect(left.canPost, isFalse);
      expect(left.canEdit(own, t0), isFalse);
      expect(left.canDelete(own, t0), isFalse);
      expect(left.canReact(foreign), isFalse);
      expect(left.canPin(foreign), isFalse);
      expect(left.canStar(foreign), isFalse);
      expect(left.canMarkUnread(foreign), isFalse);
      expect(left.canReport(foreign), isFalse);
      expect(left.canReplyInThread(foreign), isFalse);
      // Kopiowanie i cytat jako tekst zostają.
      expect(left.canQuote(foreign), isTrue);
      // Zmiana uprawnień i ustawień nie gubi opuszczenia.
      expect(
        left.copyWithSettings(const MessageEditSettings()).writeBlock,
        WriteBlock.left,
      );
      expect(left.copyWithEntry(roomEntry()).isLeft, isFalse);
    });

    test('tylko panele działające na danych z urządzenia', () {
      final available = {
        for (final panel in roomPanels)
          if (panel.availableIn(left)) panel.id,
      };
      expect(available, {RoomPanelIds.search, RoomPanelIds.thread});
      final member = RoomRules(me: _user, entry: roomEntry());
      expect(
        roomPanels.where((panel) => panel.availableIn(member)).length,
        greaterThan(2),
      );
    });
  });

  group('pozycja pokoju', () {
    test('z listy od razu, a bez subskrypcji z opuszczonych dopiero po ich '
        'odczycie', () async {
      final rooms = FakeRoomRepository()..current = [roomEntry(rid: 'r2')];
      final left = StreamController<List<LeftRoom>>();
      addTearDown(left.close);
      final member = <RoomOrLeft>[];
      final subscription = watchRoomOrLeft(
        rooms,
        'r2',
        left.stream,
      ).listen(member.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();
      expect(member, [
        (entry: roomEntry(rid: 'r2'), leftAt: null, fromFile: false),
      ]);

      final values = <RoomOrLeft>[];
      final leftRooms = StreamController<List<LeftRoom>>();
      addTearDown(leftRooms.close);
      final other = watchRoomOrLeft(
        rooms,
        'r1',
        leftRooms.stream,
      ).listen(values.add);
      addTearDown(other.cancel);
      await pumpEventQueue();
      // Bez listy opuszczonych nic: pokój nie może na chwilę wyglądać na obcy.
      expect(values, isEmpty);
      final room = _left();
      leftRooms.add([room]);
      await pumpEventQueue();
      expect(values, [
        (entry: room.entry, leftAt: room.leftAt, fromFile: false),
      ]);
      // Historia z pliku, w którym pokój był dołączony: z tym znacznikiem.
      final restored = LeftRoom(
        entry: room.entry,
        leftAt: room.leftAt,
        messages: 2,
        fromFile: true,
      );
      leftRooms.add([restored]);
      await pumpEventQueue();
      expect(values.last, (
        entry: room.entry,
        leftAt: room.leftAt,
        fromFile: true,
      ));
      // Powrót do pokoju: znów zwykły pokój.
      rooms.emit([roomEntry()]);
      await pumpEventQueue();
      expect(values.last, (entry: roomEntry(), leftAt: null, fromFile: false));
    });

    test('błąd listy opuszczonych: pokój spoza listy', () async {
      final rooms = FakeRoomRepository();
      final values = <RoomOrLeft>[];
      final subscription = watchRoomOrLeft(
        rooms,
        'r1',
        Stream.error(const RcNetworkException('baza')),
      ).listen(values.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();
      expect(values, [(entry: null, leftAt: null, fromFile: false)]);
    });
  });

  group('ekran', () {
    late RoomPageDeps deps;
    late FakeArchive archive;

    Future<void> pump(
      WidgetTester tester, {
      Size size = const Size(1100, 800),
      double textScale = 1,
      String? location,
    }) async {
      deps.localSearch = FakeLocalSearch(deps.data.messages.timeline);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await deps.start();
      await tester.pumpWidget(
        roomApp(deps, location: location, panels: roomPanels),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      final room = _left();
      archive = FakeArchive()
        ..enabled = true
        ..left = [room];
      deps = RoomPageDeps(rooms: const [], messages: _kept(room.leftAt))
        ..archive = archive;
    });

    testWidgets(
      'historia tylko do czytania: pasek z chwilą opuszczenia zamiast '
      'pola, bez ulubionych i paneli serwera, bez oznaczania jako '
      'przeczytany',
      (tester) async {
        await pump(tester);

        expect(find.text('Ostatnia przed wyjściem'), findsOneWidget);
        expect(
          find.text(
            'Kopia historii na tym urządzeniu. Pokój opuszczono 22 gru 2026 '
            '11:00.',
          ),
          findsOneWidget,
        );
        expect(find.byType(ComposerBar), findsNothing);
        expect(find.bySemanticsLabel('Dodaj do ulubionych'), findsNothing);
        expect(find.bySemanticsLabel('Informacje o pokoju'), findsNothing);
        expect(find.bySemanticsLabel('Szukaj wiadomości'), findsOneWidget);
        // Kanał publiczny: „Dołącz” bez podglądu z serwera (żądanie dopiero po naciśnięciu).
        expect(find.text('Dołącz'), findsOneWidget);
        expect(deps.rooms.markReadCalls, 0);
        expect(deps.roomOperations.calls, isEmpty);
        // Role w pokoju też pochodzą z serwera: ani przy otwarciu, ani po połączeniu.
        deps.realtime.setStatus(RealtimeStatus.waiting);
        deps.realtime.setStatus(RealtimeStatus.connected);
        await tester.pumpAndSettle();
        expect(deps.moderation.calls, isEmpty);
        // Opis „usunięta przez serwer po terminie” tylko przy zachowanej wcześniej.
        expect(
          find.bySemanticsLabel(
            RegExp('Ostatnia przed wyjściem.*serwer usunął'),
          ),
          findsNothing,
        );
        expect(
          find.bySemanticsLabel(RegExp('Stara po terminie.*serwer usunął')),
          findsOneWidget,
        );
      },
    );

    testWidgets('historia z pliku, w którym pokój był dołączony: pasek mówi, '
        'skąd jest i z kiedy, bez „opuszczono”', (tester) async {
      final room = _left();
      archive.left = [
        LeftRoom(
          entry: room.entry,
          leftAt: room.leftAt,
          messages: room.messages,
          fromFile: true,
        ),
      ];
      await pump(tester);
      const text =
          'Kopia historii przywrócona z pliku, stan z 22 gru 2026 11:00. Nie '
          'należysz teraz do tego pokoju.';
      expect(find.text(text), findsOneWidget);
      expect(find.textContaining('opuszczono'), findsNothing);
      expect(find.byType(ComposerBar), findsNothing);
      expect(deps.rooms.markReadCalls, 0);
    });

    testWidgets('menu wiadomości: tylko kopiowanie, bez reakcji i edycji', (
      tester,
    ) async {
      await pump(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Ostatnia przed wyjściem')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Kopiuj tekst'), findsOneWidget);
      expect(find.text('Edytuj'), findsNothing);
      expect(find.text('Cytuj'), findsNothing);
      expect(find.text('Przypnij'), findsNothing);
    });

    testWidgets('wątek: „Zobacz wątek” bez obserwowania (żądanie do serwera)', (
      tester,
    ) async {
      final leftAt = archive.left.single.leftAt;
      deps.data.messages.timeline = [
        message(
          'm3',
          text: 'Początek wątku',
        ).copyWith(archivedAt: leftAt, threadCount: 2),
        ..._kept(leftAt),
      ];
      await pump(tester);
      expect(find.text('Zobacz wątek'), findsOneWidget);
      expect(find.bySemanticsLabel('Obserwuj wątek'), findsNothing);
      expect(find.bySemanticsLabel('Przestań obserwować wątek'), findsNothing);
    });

    testWidgets('odpowiedź pokazana też w kanale bez początku wątku w bazie: '
        'tylko baza, sam opis wątku', (tester) async {
      final leftAt = archive.left.single.leftAt;
      deps.data.messages.timeline = [
        message(
          'm4',
          text: 'Odpowiedź z kanału',
          threadId: 'w9',
          after: const Duration(minutes: 2),
        ).copyWith(archivedAt: leftAt, showInChannel: true),
        ..._kept(leftAt),
      ];
      await pump(tester);
      expect(deps.operations.finds, ['local w9']);
      expect(
        find.widgetWithText(RcThreadOriginRow, 'Odpowiedź w wątku'),
        findsOneWidget,
      );
    });

    group('wątek bez wiadomości początkowej w bazie', () {
      const missing =
          'Wiadomości, od której zaczął się wątek, nie ma na tym urządzeniu.';

      setUp(() {
        final leftAt = archive.left.single.leftAt;
        deps.threadData.snapshot = ThreadSnapshot(
          parent: null,
          replies: [
            message(
              'w1',
              text: 'Pierwsza zachowana odpowiedź',
              threadId: 'w9',
            ).copyWith(archivedAt: leftAt),
            message(
              'w2',
              text: 'Druga zachowana odpowiedź',
              threadId: 'w9',
              after: const Duration(minutes: 1),
            ).copyWith(archivedAt: leftAt),
          ],
          hasOlder: false,
          loaded: true,
        );
      });

      Future<void> open(
        WidgetTester tester, {
        Size size = const Size(1100, 800),
        double textScale = 1,
      }) => pump(
        tester,
        size: size,
        textScale: textScale,
        location: Routes.roomPanel('r1', RoomPanelIds.thread, 'w9'),
      );

      testWidgets('odpowiedzi z bazy i prawdziwy opis braku początku', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await open(tester);
        expect(find.text('Pierwsza zachowana odpowiedź'), findsOneWidget);
        expect(find.text('Druga zachowana odpowiedź'), findsOneWidget);
        expect(find.text(missing), findsOneWidget);
        expect(find.textContaining('została usunięta'), findsNothing);
        expect(
          tester.getSemantics(find.text(missing)),
          matchesSemantics(label: missing),
        );
        expect(deps.roomOperations.calls, isEmpty);
        // Klawiatura: fokus przechodzi po panelu, Escape go zamyka.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, isNotNull);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text(missing), findsNothing);
        semantics.dispose();
      });

      for (final scale in [1.5, 2.0]) {
        testWidgets('szerokość 320, tekst ×$scale: bez przepełnienia', (
          tester,
        ) async {
          await open(tester, size: const Size(320, 700), textScale: scale);
          expect(tester.takeException(), isNull);
          await tester.scrollUntilVisible(
            find.text(missing),
            200,
            scrollable: find
                .descendant(
                  of: find.byType(RcContextualBar),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(find.text(missing)).right,
            lessThanOrEqualTo(320),
          );
        });
      }
    });

    testWidgets('szukanie w pokoju tylko na urządzeniu', (tester) async {
      await pump(tester, location: Routes.roomPanel('r1', RoomPanelIds.search));
      expect(
        find.text(
          'Pokój opuszczono, więc szukanie obejmuje tylko wiadomości na tym '
          'urządzeniu.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('„Dołącz” w opuszczonym kanale publicznym wraca do pokoju', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Dołącz'));
      await tester.pump();
      expect(deps.roomOperations.calls, ['join r1']);
      deps.rooms.emit([roomEntry()]);
      archive.emitLeft(const []);
      await tester.pumpAndSettle();
      expect(find.byType(ComposerBar), findsOneWidget);
      expect(find.textContaining('Kopia historii'), findsNothing);
    });

    testWidgets('grupa prywatna: bez „Dołącz”', (tester) async {
      archive.left = [
        LeftRoom(
          entry: roomEntry(type: RoomType.privateGroup),
          leftAt: t0,
          messages: 2,
        ),
      ];
      await pump(tester);
      expect(find.textContaining('Kopia historii'), findsOneWidget);
      expect(find.text('Dołącz'), findsNothing);
    });

    testWidgets('powrót do pokoju na tym ekranie otwiera zwykły pokój', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byType(ComposerBar), findsNothing);
      deps.rooms.emit([roomEntry()]);
      archive.emitLeft(const []);
      await tester.pumpAndSettle();
      expect(find.byType(ComposerBar), findsOneWidget);
      expect(find.textContaining('Kopia historii'), findsNothing);
      expect(deps.moderation.calls, ['roomRoles r1']);
    });

    testWidgets('klawiatura i czytnik ekranu: pasek czytelny, fokus na osi', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      expect(
        tester.getSemantics(find.textContaining('Kopia historii')),
        matchesSemantics(
          label:
              'Kopia historii na tym urządzeniu. Pokój opuszczono 22 gru '
              '2026 11:00.',
        ),
      );
      // Bez pola wiadomości Tab nadal przechodzi po ekranie.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, isNotNull);
      semantics.dispose();
    });

    for (final (width, scale) in [(320.0, 1.5), (320.0, 2.0), (900.0, 2.0)]) {
      testWidgets('szerokość $width, tekst ×$scale: bez przepełnienia', (
        tester,
      ) async {
        await pump(tester, size: Size(width, 700), textScale: scale);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Kopia historii'), findsOneWidget);
        final bar = tester.getRect(find.textContaining('Kopia historii'));
        expect(bar.right, lessThanOrEqualTo(width));
      });
    }
  });
}
