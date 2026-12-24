import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/room/composer/emoji_picker.dart';
import 'package:flutchat/src/room/composer/quotes.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../emoji/emoji_names_fakes.dart';
import '../helpers/focus_helpers.dart';
import '../helpers/media_fakes.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

const _wide = Size(1000, 700);
const _narrow = Size(390, 700);

void main() {
  late RoomPageDeps deps;

  void view(WidgetTester tester, Size size, {double textScale = 1}) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = _wide,
    double textScale = 1,
    RcInputProfile profile = RcInputProfile.desktop,
    bool threads = false,
    String rid = 'r1',
  }) async {
    view(tester, size, textScale: textScale);
    await deps.start();
    await tester.pumpWidget(
      roomApp(
        deps,
        rid: rid,
        theme: RcThemes.light(metrics: RcMetrics.forProfile(profile)),
        threads: threads,
      ),
    );
    await tester.pumpAndSettle();
  }

  ComposerCubit composer(WidgetTester tester) =>
      BlocProvider.of<ComposerCubit>(tester.element(find.byType(RcRoomHeader)));

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  Finder tile(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(RcMessageTile));

  Future<void> openMenu(WidgetTester tester, String text) async {
    final gesture = await tester.startGesture(
      tester.getCenter(tile(text)),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  /// Szybka reakcja z menu: sam znak, kod w podpowiedzi.
  Future<void> chooseReaction(WidgetTester tester, String code) async {
    await tester.tap(find.byTooltip(code).last);
    await tester.pumpAndSettle();
  }

  String? snackbar(WidgetTester tester) => find
      .descendant(of: find.byType(SnackBar), matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .firstOrNull;

  setUp(() => deps = RoomPageDeps(messages: conversation(6)));

  group('stany', () {
    testWidgets('oś z wiadomościami, nagłówek i pole', (tester) async {
      deps = RoomPageDeps(
        rooms: [
          roomEntry().copyWith(
            room: const Room(
              id: 'r1',
              type: RoomType.channel,
              name: 'r1',
              topic: 'Temat pokoju',
            ),
          ),
        ],
        messages: conversation(3),
      );
      deps.data.messages.hasOlder = false;
      await pump(tester);
      expect(find.text('r1'), findsOneWidget);
      expect(find.text('Temat pokoju'), findsOneWidget);
      expect(find.text('Wiadomość 0'), findsOneWidget);
      expect(find.text('Wiadomość 2'), findsOneWidget);
      expect(find.text('Dzisiaj'), findsOneWidget);
      expect(find.text('Początek rozmowy'), findsOneWidget);
      expect(find.byType(RcComposer), findsOneWidget);
    });

    testWidgets('o północy „Dzisiaj” staje się „Wczoraj”', (tester) async {
      deps = RoomPageDeps(messages: conversation(3))
        ..data.messages.hasOlder = false;
      await pump(tester);
      expect(find.text('Dzisiaj'), findsOneWidget);
      deps.clock.advance(const Duration(hours: 11, minutes: 59));
      await tester.pump();
      expect(find.text('Dzisiaj'), findsOneWidget);
      deps.clock.advance(const Duration(minutes: 1));
      await tester.pump();
      expect(find.text('Dzisiaj'), findsNothing);
      expect(find.text('Wczoraj'), findsOneWidget);
      // Następna północ też odświeża.
      deps.clock.advance(const Duration(days: 1));
      await tester.pump();
      expect(find.text('Wczoraj'), findsNothing);
    });

    testWidgets(
      'po uśpieniu komputera „Wczoraj” pojawia się zaraz po północy',
      (tester) async {
        deps = RoomPageDeps(messages: conversation(3))
          ..data.messages.hasOlder = false;
        await pump(tester);
        // 12:00 → 23:50 we śnie, potem jeszcze 15 minut pracy.
        deps.clock.sleep(const Duration(hours: 11, minutes: 50));
        deps.clock.advance(const Duration(minutes: 15));
        await tester.pump();
        expect(find.text('Dzisiaj'), findsNothing);
        expect(find.text('Wczoraj'), findsOneWidget);
      },
    );

    testWidgets('czas względny w treści odświeża się co minutę', (
      tester,
    ) async {
      final at = deps.clock.now().add(const Duration(minutes: 3));
      final seconds = at.millisecondsSinceEpoch ~/ 1000;
      deps = RoomPageDeps(
        messages: [
          message(
            't',
            after: const Duration(hours: 2),
            text: 'Start <t:$seconds:R>',
          ),
        ],
      )..data.messages.hasOlder = false;
      await pump(tester);
      expect(find.textContaining('za 3 minuty'), findsOneWidget);
      deps.clock.advance(const Duration(minutes: 1));
      await tester.pump();
      expect(find.textContaining('za 2 minuty'), findsOneWidget);
      deps.clock.advance(const Duration(minutes: 5));
      await tester.pump();
      expect(find.textContaining('3 minuty temu'), findsOneWidget);
    });

    testWidgets('pusta rozmowa', (tester) async {
      deps = RoomPageDeps()..data.messages.hasOlder = false;
      await pump(tester);
      expect(
        find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
        findsOneWidget,
      );
      expect(find.byType(RcComposer), findsOneWidget);
    });

    testWidgets('brak pokoju', (tester) async {
      deps = RoomPageDeps(rooms: []);
      await pump(tester);
      expect(
        find.text('Nie znaleziono pokoju albo nie należysz do niego.'),
        findsOneWidget,
      );
      expect(find.byType(RcComposer), findsNothing);
    });

    testWidgets('błąd odczytu: ponów otwiera pokój od nowa', (tester) async {
      await pump(tester);
      deps.data.messages.fail(Exception('baza'));
      await tester.pumpAndSettle();
      expect(find.text('Nie udało się wczytać rozmowy.'), findsOneWidget);
      deps.data.messages.calls.clear();

      await tester.tap(find.text('Spróbuj ponownie'));
      // Pokój otwiera się od nowa po zamknięciu poprzedniego, a anulowanie strumieni
      // `async*` atrap kończy się dopiero w prawdziwym czasie.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Wiadomość 0'), findsOneWidget);
      expect(deps.data.messages.calls.take(2), ['close r1', 'open r1']);
    });

    testWidgets('bez prawa pisania: powód zamiast pola', (tester) async {
      deps = RoomPageDeps(
        rooms: [roomEntry(readOnly: true)],
        messages: conversation(2),
      );
      await pump(tester);
      expect(find.text('Ten pokój jest tylko do odczytu.'), findsOneWidget);
    });
  });

  group('nagłówek i połączenie', () {
    testWidgets('rozmowa bezpośrednia: obecność rozmówcy', (tester) async {
      deps = RoomPageDeps(
        rooms: [
          roomEntry(rid: 'd1', type: RoomType.direct, uids: [meId, bob.id]),
        ],
        messages: conversation(2),
      )..presence = {bob.id: UserPresence.online};
      await pump(tester, rid: 'd1');
      expect(find.bySemanticsLabel('d1, Online'), findsOneWidget);
      expect(find.byType(RcStatusBullet), findsOneWidget);
    });

    testWidgets('gwiazdka dodaje pokój do ulubionych', (tester) async {
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('Dodaj do ulubionych'));
      await tester.pump();
      expect(deps.rooms.favorites, ['r1 true']);
    });

    testWidgets('pasek łączenia i braku połączenia', (tester) async {
      await pump(tester);
      expect(find.text('Łączenie…'), findsNothing);
      deps.realtime.setStatus(RealtimeStatus.connecting);
      await tester.pumpAndSettle();
      expect(find.text('Łączenie…'), findsOneWidget);
      deps.realtime.setStatus(RealtimeStatus.waiting);
      await tester.pumpAndSettle();
      expect(
        find.text('Brak połączenia. Wiadomości wyślemy, gdy wróci.'),
        findsOneWidget,
      );
      deps.realtime.setStatus(RealtimeStatus.connected);
      await tester.pumpAndSettle();
      expect(find.textContaining('Brak połączenia'), findsNothing);
    });

    testWidgets('wąskie okno: bez przycisku powrotu w nagłówku', (
      tester,
    ) async {
      // Oryginał nie ma powrotu w nagłówku; do listy prowadzi górny pasek.
      await pump(tester, size: _narrow, profile: RcInputProfile.touch);
      final header = find.byType(RcRoomHeader);
      expect(
        find.descendant(
          of: header,
          matching: find.byIcon(RcDirectionalIcons.arrowBack),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: header, matching: find.byType(RcAvatar)),
        findsNothing,
      );
    });

    testWidgets('wąskie okno: Esc wraca do listy', (tester) async {
      await pump(tester, size: _narrow);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('lista pokoi'), findsOneWidget);
    });

    testWidgets('szerokie okno: Esc zostaje w pokoju', (tester) async {
      await pump(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(RcRoomHeader), findsOneWidget);
    });
  });

  group('wiadomości', () {
    testWidgets('systemowa, edytowana, przypięta, z gwiazdką', (tester) async {
      deps = RoomPageDeps(
        messages: [
          message(
            'e',
            text: 'poprawiona',
            after: const Duration(minutes: 3),
          ).copyWith(
            editedAt: t0.add(const Duration(minutes: 4)),
            pinned: true,
            starred: [me],
          ),
          message('s', systemType: 'uj', after: const Duration(minutes: 2)),
          message('a', text: 'pierwsza', after: const Duration(minutes: 1)),
        ],
      );
      await pump(tester);
      final edited = tester.widget<RcMessageTile>(tile('poprawiona'));
      expect(edited.editedLabel, 'Edytowano dzisiaj o 10:04');
      expect(edited.pinnedLabel, 'Przypięta');
      expect(edited.starredLabel, 'Oznaczona gwiazdką');
      expect(edited.time, '10:03');
      expect(find.byType(RcSystemMessageTile), findsOneWidget);
    });

    testWidgets('NAP-28: odpowiedź z wątku pokazana też w kanale: nad nią '
        'początek wątku, kliknięcie otwiera wątek', (tester) async {
      deps = RoomPageDeps(
        messages: [
          message(
            'odp',
            text: 'zgoda',
            threadId: 'w1',
            after: const Duration(minutes: 3),
          ).copyWith(showInChannel: true),
          message(
            'stara',
            text: 'też tak',
            threadId: 'w0',
            after: const Duration(minutes: 2),
          ).copyWith(showInChannel: true),
          message(
            'w1',
            text: 'Plan :smile:',
            after: const Duration(minutes: 1),
          ).copyWith(threadCount: 1),
        ],
      );
      // Początku drugiego wątku nie ma na osi: przychodzi z bazy albo serwera.
      deps.operations.found['w0'] = message('w0', text: 'Dawny wątek');
      await pump(tester, threads: true);
      final origins = find.byType(RcThreadOriginRow);
      expect(origins, findsNWidgets(2));
      expect(
        find.descendant(
          of: tile('zgoda'),
          matching: find.widgetWithText(RcThreadOriginRow, 'Plan 😄'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tile('też tak'),
          matching: find.widgetWithText(RcThreadOriginRow, 'Dawny wątek'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Odpowiedź w wątku: Plan 😄'),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(of: origins, matching: find.text('Plan 😄')),
      );
      await tester.pumpAndSettle();
      expect(deps.threads, ['w1']);
    });

    testWidgets('NAP-40: start bez sieci: plakietka roli wraca z połączeniem', (
      tester,
    ) async {
      deps.realtime.status = RealtimeStatus.waiting;
      deps.moderation
        ..roles['r1'] = const [
          RoomRoleHolder(user: bob, roles: ['owner']),
        ]
        ..errors['roomRoles'] = const RcNetworkException('brak sieci');
      await pump(tester);
      expect(find.text('Właściciel'), findsNothing);

      deps.realtime.setStatus(RealtimeStatus.connecting);
      deps.realtime.setStatus(RealtimeStatus.connected);
      await tester.pumpAndSettle();
      expect(find.text('Właściciel'), findsWidgets);
      // Już połączone: kolejne „connected” nie pobiera ról od nowa.
      final fetched = deps.moderation.calls.length;
      deps.realtime.setStatus(RealtimeStatus.connected);
      await tester.pumpAndSettle();
      expect(deps.moderation.calls.length, fetched);
    });

    testWidgets('utworzenie dyskusji: nazwa i kafelek z wejściem', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: [
          message(
            'd',
            text: 'plan wydania',
            systemType: 'discussion-created',
          ).copyWith(discussionId: 'dysk', discussionCount: 2),
        ],
      );
      await pump(tester);
      expect(find.byType(RcSystemMessageTile), findsNothing);
      expect(tile('plan wydania'), findsOneWidget);
      expect(find.text('Zobacz dyskusję'), findsOneWidget);
      expect(find.textContaining('2 wiadomości'), findsOneWidget);
    });

    testWidgets('czekająca na sieć: zegar z opisem, bez ponowienia', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: [message('w', author: me, delivery: DeliveryStatus.waiting)],
      );
      await pump(tester);
      final waiting = tester.widget<RcMessageTile>(tile('treść w'));
      expect(waiting.pending, isTrue);
      expect(waiting.waitingLabel, 'Czeka na sieć');
      expect(find.text('Czeka na sieć'), findsOneWidget);
      expect(find.text('Nie wysłano'), findsNothing);
      expect(find.widgetWithText(RcButton, 'Ponów'), findsNothing);
      expect(waiting.semanticLabel, contains('Czeka na sieć'));
    });

    testWidgets('nieudana wysyłka: ponów i usuń', (tester) async {
      deps = RoomPageDeps(
        messages: [
          message('f', author: me, delivery: DeliveryStatus.failed),
          message(
            'p',
            author: me,
            delivery: DeliveryStatus.pending,
            after: const Duration(seconds: -1),
          ),
        ],
      );
      await pump(tester);
      expect(find.text('Nie wysłano'), findsOneWidget);
      expect(tester.widget<RcMessageTile>(tile('treść p')).pending, isTrue);
      await tester.tap(find.widgetWithText(RcButton, 'Ponów'));
      await tester.pump();
      expect(deps.data.messages.calls, contains('retry f'));
      await tester.tap(find.widgetWithText(RcButton, 'Usuń'));
      await tester.pump();
      expect(deps.data.messages.calls, contains('discard f'));
    });

    testWidgets('separator nieprzeczytanych nad pierwszą nową', (tester) async {
      deps = RoomPageDeps(
        rooms: [
          roomEntry(unread: 1, lastSeen: t0.add(const Duration(minutes: 1))),
        ],
        messages: conversation(6),
      );
      await pump(tester);
      expect(find.text('Nieprzeczytane wiadomości'), findsOneWidget);
    });
  });

  group('przewijanie', () {
    setUp(() => deps = RoomPageDeps(messages: conversation(60)));

    testWidgets('start na dole, doczytanie przy górze bez skoku', (
      tester,
    ) async {
      await pump(tester);
      expect(position(tester).pixels, 0);
      expect(find.text('Wiadomość 59'), findsOneWidget);
      expect(deps.data.messages.calls.where((c) => c == 'older r1'), isEmpty);

      position(tester).jumpTo(position(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      expect(deps.data.messages.calls, contains('older r1'));
      final before = tester.getTopLeft(tile('Wiadomość 1'));

      deps.data.messages.setTimeline([
        ...deps.data.messages.timeline,
        ...conversation(
          5,
          prefix: 'old',
        ).map((m) => m.copyWith(ts: m.ts.subtract(const Duration(hours: 1)))),
      ]);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(tile('Wiadomość 1')), before);
    });

    testWidgets('strona historii bez widocznych wiadomości: doczytuje dalej', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: conversation(60),
        settings: const ServerSettings({
          'Hide_System_Messages': ['uj'],
        }),
      );
      await pump(tester);
      int older() =>
          deps.data.messages.calls.where((c) => c == 'older r1').length;
      final page = deps.data.messages.older = Completer<bool>();
      position(tester).jumpTo(position(tester).maxScrollExtent);
      await tester.pump();
      await tester.pump();
      expect(older(), 1);

      // Strona z samymi ukrytymi wiadomościami systemowymi: oś się nie zmienia.
      deps.data.messages
        ..older = null
        ..hasOlder = false
        ..setTimeline([
          ...deps.data.messages.timeline,
          message('ukryta', systemType: 'uj', after: const Duration(hours: -3)),
        ]);
      await tester.pump();
      expect(find.textContaining('dołącza'), findsNothing);
      page.complete(true);
      await tester.pump();
      await tester.pump();
      expect(older(), 2);
    });

    testWidgets('strona z jedną krótką wiadomością: doczytuje dalej', (
      tester,
    ) async {
      deps = RoomPageDeps(messages: conversation(30));
      await pump(tester);
      int older() =>
          deps.data.messages.calls.where((c) => c == 'older r1').length;
      final page = deps.data.messages.older = Completer<bool>();
      position(tester).jumpTo(position(tester).maxScrollExtent);
      await tester.pump();
      await tester.pump();
      expect(older(), 1);

      deps.data.messages
        ..older = null
        ..hasOlder = false
        ..setTimeline([
          ...deps.data.messages.timeline,
          message('stara', text: 'Stara', after: const Duration(hours: -3)),
        ]);
      await tester.pump();
      page.complete(true);
      await tester.pump();
      await tester.pump();
      expect(older(), 2);
    });

    testWidgets('na dole nowa wiadomość zostaje widoczna', (tester) async {
      await pump(tester);
      deps.data.messages.setTimeline([
        message('nowa', text: 'Świeża', after: const Duration(hours: 1)),
        ...deps.data.messages.timeline,
      ]);
      await tester.pumpAndSettle();
      expect(position(tester).pixels, 0);
      expect(find.text('Świeża'), findsOneWidget);
      expect(find.text('Przejdź do najnowszych'), findsNothing);
    });

    testWidgets('wyżej nowa wiadomość nie przesuwa osi; przycisk na dół', (
      tester,
    ) async {
      await pump(tester);
      position(tester).jumpTo(400);
      await tester.pumpAndSettle();
      expect(find.text('Przejdź do najnowszych'), findsOneWidget);
      final visible = find.text('Wiadomość 52');
      final before = tester.getTopLeft(visible);

      deps.data.messages.setTimeline([
        message('nowa', text: 'Świeża', after: const Duration(hours: 1)),
        ...deps.data.messages.timeline,
      ]);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(visible), before);
      expect(find.text('1 nowa wiadomość'), findsOneWidget);

      await tester.tap(find.text('1 nowa wiadomość'));
      await tester.pumpAndSettle();
      expect(find.text('Świeża'), findsOneWidget);
      expect(find.text('Przejdź do najnowszych'), findsNothing);
    });

    testWidgets('własna wysłana wiadomość przewija na dół', (tester) async {
      await pump(tester);
      position(tester).jumpTo(400);
      await tester.pumpAndSettle();
      deps.data.messages.setTimeline([
        message(
          'moja',
          author: me,
          text: 'Moja nowa',
          after: const Duration(hours: 1),
          delivery: DeliveryStatus.pending,
        ),
        ...deps.data.messages.timeline,
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Moja nowa'), findsOneWidget);
      expect(position(tester).pixels, 0);
    });

    testWidgets('pasek akcji wiadomości przycięty do osi, nie nad nagłówkiem', (
      tester,
    ) async {
      await pump(tester);
      final listTop = tester.getTopLeft(find.byType(CustomScrollView)).dy;
      // Kafelek częściowo schowany pod górną krawędzią osi.
      position(tester).jumpTo(400);
      await tester.pumpAndSettle();
      final top = tester.getTopLeft(tile('Wiadomość 44')).dy;
      position(tester).jumpTo(400 + listTop - 10 - top);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(tile('Wiadomość 44')).dy, lessThan(listTop));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        Offset(tester.getCenter(tile('Wiadomość 44')).dx, listTop + 4),
      );
      await tester.pumpAndSettle();
      final toolbar = find.byType(RcMessageHoverToolbar);
      expect(toolbar, findsOneWidget);
      final above = tester.getCenter(toolbar);
      expect(above.dy, lessThan(listTop));

      // Nad nagłówkiem trafia się w nagłówek, nie w pasek wiadomości.
      final box = tester.renderObject(toolbar);
      final hits = tester.hitTestOnBinding(above).path.map((e) => e.target);
      expect(hits, isNot(contains(box)));
    });

    testWidgets('PageUp i PageDown przewijają oś z fokusem na wiadomości', (
      tester,
    ) async {
      await pump(tester);
      Focus.of(tester.element(find.text('Wiadomość 55'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await tester.pumpAndSettle();
      final up = position(tester).pixels;
      expect(up, greaterThan(200));
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      expect(position(tester).pixels, lessThan(up));
    });
  });

  group('przeczytane', () {
    setUp(
      () => deps = RoomPageDeps(
        rooms: [roomEntry(unread: 3)],
        messages: conversation(60),
      ),
    );

    void unreadAgain() => deps.data.rooms.emit([roomEntry(unread: 4)]);

    testWidgets('na dole widocznej rozmowy pokój jest przeczytany', (
      tester,
    ) async {
      await pump(tester);
      expect(deps.data.rooms.markReadCalls, 1);
    });

    testWidgets('wyżej na osi nie oznacza; powrót na dół oznacza', (
      tester,
    ) async {
      await pump(tester);
      position(tester).jumpTo(400);
      await tester.pumpAndSettle();
      unreadAgain();
      deps.clock.advance(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(deps.data.rooms.markReadCalls, 1);

      position(tester).jumpTo(0);
      await tester.pumpAndSettle();
      expect(deps.data.rooms.markReadCalls, 2);
    });

    testWidgets('aplikacja w tle nie oznacza', (tester) async {
      await pump(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      unreadAgain();
      deps.clock.advance(const Duration(seconds: 5));
      await tester.pump();
      expect(deps.data.rooms.markReadCalls, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(deps.data.rooms.markReadCalls, 2);
    });
  });

  group('menu wiadomości', () {
    setUp(
      () => deps =
          RoomPageDeps(
              rooms: [
                roomEntry(roles: ['owner']),
              ],
              messages: conversation(4),
            )
            ..permissions = {
              'pin-message': {'owner'},
              'delete-own-message': {'owner'},
            },
    );

    testWidgets('pozycje według reguł: własna i cudza', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 3');
      for (final label in [
        'Edytuj',
        'Cytuj',
        'Kopiuj link',
        'Kopiuj tekst',
        'Przypnij',
        'Dodaj gwiazdkę',
        'Usuń',
        'Odpowiedz w wątku',
        'Przekaż',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Zgłoś'), findsNothing);
      expect(find.text('Oznacz jako nieprzeczytane'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await openMenu(tester, 'Wiadomość 2');
      expect(find.text('Zgłoś'), findsOneWidget);
      expect(find.text('Oznacz jako nieprzeczytane'), findsOneWidget);
      expect(find.text('Edytuj'), findsNothing);
      expect(find.text('Usuń'), findsNothing);
    });

    testWidgets('szybkie reakcje pokazują znak i obraz własnego emoji', (
      tester,
    ) async {
      const parrot = CustomEmoji(id: 'e1', name: 'parrot', extension: 'gif');
      deps.emoji
        ..custom = const [parrot]
        ..recent = ['parrot'];
      await pump(tester);
      deps.media.serve(
        deps.account.media.urls.customEmoji(parrot),
        FakeMedia(tinyPng),
      );
      await openMenu(tester, 'Wiadomość 2');
      // Kod tylko w podpowiedzi (NAP-37): na pozycji sam znak.
      expect(find.text(':thumbsup:'), findsNothing);
      expect(find.text(':parrot:'), findsNothing);
      Finder glyphOf(String label) => find.descendant(
        of: find.byTooltip(label),
        matching: find.byType(RcEmojiGlyph),
      );
      expect(
        find.descendant(
          of: glyphOf(':thumbsup:'),
          matching: find.text('👍', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: glyphOf(':parrot:'), matching: find.byType(Image)),
        findsOneWidget,
      );
    });

    testWidgets('szybka reakcja', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      expect(find.text('Szybkie reakcje'), findsOneWidget);
      await chooseReaction(tester, ':thumbsup:');
      expect(deps.data.messages.calls, contains('react m2 :thumbsup:'));
    });

    Finder pickerField() => find.descendant(
      of: find.byType(EmojiPicker),
      matching: find.byType(TextField),
    );

    Future<void> pickThumbsUp(WidgetTester tester) async {
      expect(find.byType(EmojiPicker), findsOneWidget);
      await tester.enterText(pickerField(), 'thumbsup');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(EmojiPicker), findsNothing);
    }

    testWidgets('inna reakcja z menu wiadomości: pełny wybór emoji', (
      tester,
    ) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Inna reakcja…');
      await pickThumbsUp(tester);
      expect(deps.data.messages.calls, contains('react m2 :thumbsup:'));
    });

    testWidgets('inna reakcja z listy paska akcji', (tester) async {
      await pump(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(tile('Wiadomość 1')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(RcMessageHoverToolbar),
          matching: find.byIcon(RcIcons.emojiPlus),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Szybkie reakcje'), findsOneWidget);
      await choose(tester, 'Inna reakcja…');
      await pickThumbsUp(tester);
      expect(deps.data.messages.calls, contains('react m1 :thumbsup:'));
    });

    testWidgets('„+” przy reakcjach otwiera od razu pełny wybór', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: [
          message(
            'r',
            text: 'z reakcją',
            reactions: const {
              ':smile:': Reaction(usernames: ['bob']),
            },
          ),
        ],
      );
      await pump(tester);
      await tester.tap(find.byType(RcAddReactionChip));
      await tester.pumpAndSettle();
      expect(find.text('Szybkie reakcje'), findsNothing);
      await pickThumbsUp(tester);
      expect(deps.data.messages.calls, contains('react r :thumbsup:'));
    });

    testWidgets('bez prawa do reakcji nie ma „+” przy reakcjach', (
      tester,
    ) async {
      deps = RoomPageDeps(
        rooms: [roomEntry(archived: true)],
        messages: [
          message(
            'r',
            text: 'z reakcją',
            reactions: const {
              ':smile:': Reaction(usernames: ['bob']),
            },
          ),
        ],
      );
      await pump(tester);
      expect(find.byType(RcReactionChip), findsOneWidget);
      expect(find.byType(RcAddReactionChip), findsNothing);
    });

    testWidgets('reakcja z paska: lista przy przycisku, także z klawiatury', (
      tester,
    ) async {
      await pump(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(tile('Wiadomość 1')));
      await tester.pumpAndSettle();
      final button = find.descendant(
        of: find.byType(RcMessageHoverToolbar),
        matching: find.byIcon(RcIcons.emojiPlus),
      );
      final at = tester.getCenter(button);
      await mouse.moveTo(at);
      await mouse.down(at);
      await mouse.up();
      await tester.pumpAndSettle();
      Rect menu() => tester.getRect(
        find.ancestor(
          of: find.text('Szybkie reakcje'),
          matching: find.byType(RcMenuPanel<Object>),
        ),
      );
      expect(menu().left, lessThanOrEqualTo(at.dx));
      expect(menu().right, greaterThanOrEqualTo(at.dx));
      expect(menu().top, closeTo(at.dy, 24));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      // Z klawiatury lista staje przy przycisku z fokusem, nie przy myszy.
      await mouse.moveTo(tester.getCenter(tile('Wiadomość 3')));
      await tester.pumpAndSettle();
      final focused = find.descendant(
        of: find.byType(RcMessageHoverToolbar),
        matching: find.byIcon(RcIcons.emojiPlus),
      );
      Focus.of(tester.element(focused)).requestFocus();
      await tester.pump();
      final key = tester.getRect(focused);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // Pod przyciskiem albo, gdy brak miejsca, nad nim.
      final gap = [
        (menu().top - key.bottom).abs(),
        (menu().bottom - key.top).abs(),
      ].reduce((a, b) => a < b ? a : b);
      expect(gap, lessThan(24));
      await chooseReaction(tester, ':thumbsup:');
      expect(deps.data.messages.calls, contains('react m3 :thumbsup:'));
    });

    testWidgets('edycja wchodzi do pola z fokusem', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 3');
      await choose(tester, 'Edytuj');
      expect(composer(tester).state.editing?.id, 'm3');
      expect(tester.widget<RcMessageTile>(tile('Wiadomość 3')).editing, isTrue);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });

    testWidgets('usuwanie po potwierdzeniu', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 3');
      await choose(tester, 'Usuń');
      expect(find.text('Usunąć wiadomość?'), findsOneWidget);
      // Fokus na „Anuluj” (jak w oryginale): Enter zaraz po otwarciu nic nie usuwa.
      expect(focusedButtonText(), 'Anuluj');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Usunąć wiadomość?'), findsNothing);
      expect(deps.data.messages.calls, isNot(contains('delete m3')));

      await openMenu(tester, 'Wiadomość 3');
      await choose(tester, 'Usuń');
      await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
      await tester.pumpAndSettle();
      expect(deps.data.messages.calls, isNot(contains('delete m3')));

      await openMenu(tester, 'Wiadomość 3');
      await choose(tester, 'Usuń');
      await tester.tap(find.widgetWithText(RcButton, 'Usuń'));
      await tester.pumpAndSettle();
      expect(deps.data.messages.calls, contains('delete m3'));
    });

    testWidgets('kopiuj tekst i link', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Kopiuj tekst');
      expect(snackbar(tester), 'Skopiowano do schowka.');
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Kopiuj link');
      expect(copied, [
        'Wiadomość 2',
        'https://chat.example.com/channel/r1?msg=m2',
      ]);
    });

    testWidgets('otwarte menu zmienia się od razu po zmianie uprawnień i roli '
        'na serwerze', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      final menu = find.byType(RcMenuPanel<Object>);
      Finder item(String label) =>
          find.descendant(of: menu, matching: find.text(label));
      expect(item('Przypnij'), findsOneWidget);

      // Administrator zabiera uprawnienie roli: znika z otwartego menu.
      deps.realtime.emit(const PermissionChanged('pin-message', {'admin'}));
      await tester.pumpAndSettle();
      expect(menu, findsOneWidget);
      expect(item('Przypnij'), findsNothing);

      // Przywraca: wraca do tego samego, wciąż otwartego menu.
      deps.realtime.emit(
        const PermissionChanged('pin-message', {'admin', 'owner'}),
      );
      await tester.pumpAndSettle();
      expect(item('Przypnij'), findsOneWidget);
    });

    testWidgets('cytat trafia do pola', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Cytuj');
      expect(composer(tester).state.quotes, [
        'https://chat.example.com/channel/r1?msg=m2',
      ]);
    });

    testWidgets('przypnij, gwiazdka; błąd jako komunikat', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Przypnij');
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Dodaj gwiazdkę');
      expect(deps.operations.calls, ['pin m2 true', 'star m2 true']);

      deps.operations.error = const RcNetworkException('offline');
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Przypnij');
      expect(
        snackbar(tester),
        startsWith('Nie udało się zmienić przypięcia. Brak połączenia'),
      );
    });

    testWidgets('po akcji z „Więcej” wybranej myszą fokus wraca do pola', (
      tester,
    ) async {
      await pump(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(tile('Wiadomość 1')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(RcMessageHoverToolbar),
          matching: find.byIcon(RcIcons.kebab),
        ),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Dodaj gwiazdkę').last,
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveTo(tester.getCenter(find.byType(RcRoomHeader)));
      await tester.pumpAndSettle();
      expect(deps.operations.calls, ['star m1 true']);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });

    testWidgets('nieprzeczytane od tej zamyka pokój', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Oznacz jako nieprzeczytane');
      expect(deps.operations.calls, ['unread m2']);
      expect(find.text('lista pokoi'), findsOneWidget);
    });

    testWidgets(
      'nieprzeczytane od tej: zdarzenie przed zamknięciem nie oznacza',
      (tester) async {
        await pump(tester);
        final before = deps.data.rooms.markReadCalls;
        // Serwer wysyła zdarzenie subskrypcji, zanim odpowie na żądanie.
        deps.operations.onMarkUnread = () async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          deps.data.rooms.emit([
            roomEntry(roles: ['owner'], unread: 1),
          ]);
          await Future<void>.delayed(const Duration(milliseconds: 100));
        };
        await openMenu(tester, 'Wiadomość 2');
        await choose(tester, 'Oznacz jako nieprzeczytane');
        expect(find.text('lista pokoi'), findsOneWidget);
        expect(deps.data.rooms.markReadCalls, before);
      },
    );

    testWidgets('zgłoszenie z powodem', (tester) async {
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Zgłoś');
      expect(find.text('Zgłoś wiadomość'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(RcModal),
          matching: find.byType(TextField),
        ),
        'spam',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(RcButton, 'Zgłoś'));
      await tester.pumpAndSettle();
      expect(deps.operations.calls, ['report m2 spam']);
      expect(snackbar(tester), 'Zgłoszenie wysłane.');
    });

    testWidgets('wątek tylko z wywołaniem', (tester) async {
      await pump(tester, threads: true);
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Odpowiedz w wątku');
      expect(deps.threads, ['m2']);
    });

    testWidgets('błąd operacji pokoju jako komunikat', (tester) async {
      await pump(tester);
      deps.data.messages.error = const RcNetworkException('offline');
      await openMenu(tester, 'Wiadomość 2');
      await chooseReaction(tester, ':thumbsup:');
      expect(snackbar(tester), startsWith('Nie udało się zmienić reakcji.'));
    });

    testWidgets('dotyk: przytrzymanie otwiera arkusz', (tester) async {
      await pump(tester, size: _narrow, profile: RcInputProfile.touch);
      await tester.longPress(tile('Wiadomość 2'));
      await tester.pumpAndSettle();
      expect(find.byType(RcActionSheet), findsOneWidget);
      expect(find.text('Kopiuj tekst'), findsOneWidget);
    });

    testWidgets('zwykły kanał: odpowiedź prywatna na cudzą wiadomość', (
      tester,
    ) async {
      deps.data.rooms.current = [
        ...deps.data.rooms.current,
        roomEntry(rid: 'dm-bob', type: RoomType.direct),
      ];
      await pump(tester);
      await openMenu(tester, 'Wiadomość 3');
      expect(find.text('Odpowiedz prywatnie'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await openMenu(tester, 'Wiadomość 2');
      await choose(tester, 'Odpowiedz prywatnie');
      expect(deps.rooms.directs, [
        ['bob'],
      ]);
      // Cytat nad polem rozmowy, nie tekst w polu.
      expect(composer(tester).state.quotes, [
        'https://chat.example.com/channel/r1?msg=m2',
      ]);
      expect(composer(tester).state.text, isEmpty);
      expect(find.byType(ComposerQuotes), findsOneWidget);
    });

    testWidgets('rozmowa bezpośrednia: bez odpowiedzi prywatnej', (
      tester,
    ) async {
      deps = RoomPageDeps(
        rooms: [roomEntry(type: RoomType.direct)],
        messages: conversation(4),
      );
      await pump(tester);
      await openMenu(tester, 'Wiadomość 2');
      expect(find.text('Odpowiedz prywatnie'), findsNothing);
    });

    testWidgets('rozgłoszenie: odpowiedź prywatna z cytatem', (tester) async {
      deps = RoomPageDeps(
        rooms: [
          roomEntry(readOnly: true).copyWith(
            room: const Room(
              id: 'r1',
              type: RoomType.channel,
              name: 'r1',
              readOnly: true,
              broadcast: true,
            ),
          ),
          roomEntry(rid: 'dm-bob', type: RoomType.direct),
        ],
        messages: conversation(2),
      );
      await pump(tester);
      await openMenu(tester, 'Wiadomość 0');
      await choose(tester, 'Odpowiedz prywatnie');
      expect(deps.rooms.directs, [
        ['bob'],
      ]);
      // Cytat nad polem rozmowy, nie tekst w polu.
      expect(composer(tester).state.quotes, [
        'https://chat.example.com/channel/r1?msg=m0',
      ]);
      expect(composer(tester).state.text, isEmpty);
      expect(find.byType(ComposerQuotes), findsOneWidget);
    });

    testWidgets(
      'rozgłoszenie: „Odpowiedz” pod cudzymi wiadomościami, bez pola pisania',
      (tester) async {
        deps = RoomPageDeps(
          rooms: [
            roomEntry(readOnly: true, broadcast: true),
            roomEntry(rid: 'dm-bob', type: RoomType.direct),
          ],
          messages: conversation(2),
        );
        await pump(tester);
        // Wiadomość 0 jest od boba, 1 moja: przycisk tylko raz.
        final reply = find.widgetWithText(RcButton, 'Odpowiedz');
        expect(reply, findsOneWidget);
        expect(
          find.descendant(of: tile('Wiadomość 0'), matching: reply),
          findsOneWidget,
        );
        expect(find.text('Ten pokój jest tylko do odczytu.'), findsOneWidget);

        await tester.tap(reply);
        await tester.pumpAndSettle();
        expect(deps.rooms.directs, [
          ['bob'],
        ]);
        expect(composer(tester).state.quotes, [
          'https://chat.example.com/channel/r1?msg=m0',
        ]);
      },
    );

    testWidgets('zwykły pokój: bez „Odpowiedz” pod wiadomością', (
      tester,
    ) async {
      deps = RoomPageDeps(messages: conversation(2));
      await pump(tester);
      expect(find.widgetWithText(RcButton, 'Odpowiedz'), findsNothing);
    });
  });

  group('linki', () {
    final launched = <String>[];

    setUp(() {
      launched.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            (call) async {
              if (call.method == 'launch') {
                launched.add((call.arguments as Map)['url'] as String);
              }
              return true;
            },
          );
    });

    Message linked(String id, String label, String url) =>
        message(id, text: '[$label]($url)').copyWith(
          md: [
            {
              'type': 'PARAGRAPH',
              'value': [
                {
                  'type': 'LINK',
                  'value': {
                    'src': {'type': 'PLAIN_TEXT', 'value': url},
                    'label': [
                      {'type': 'PLAIN_TEXT', 'value': label},
                    ],
                  },
                },
              ],
            },
          ],
        );

    testWidgets('tekst udający inny adres: pytanie z prawdziwym hostem', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: [
          linked('a', 'https://bank.example', 'https://zly.example/login'),
          linked('b', 'dokumentacja', 'https://docs.example'),
        ],
      );
      await pump(tester);
      await tester.tapOnText(find.textRange.ofSubstring('dokumentacja'));
      await tester.pumpAndSettle();
      expect(find.text('Otworzyć link?'), findsNothing);
      expect(launched, ['https://docs.example']);

      await tester.tapOnText(find.textRange.ofSubstring('bank.example'));
      await tester.pumpAndSettle();
      expect(find.textContaining('zly.example'), findsOneWidget);
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();
      expect(launched, ['https://docs.example']);

      await tester.tapOnText(find.textRange.ofSubstring('bank.example'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otwórz'));
      await tester.pumpAndSettle();
      expect(launched, ['https://docs.example', 'https://zly.example/login']);
    });

    testWidgets('niedozwolony schemat się nie otwiera', (tester) async {
      await pump(tester);
      RoomScope.of(tester.element(find.byType(RcMessageTile).first))
          .partsActions
          .onLink('javascript:alert(1)', null);
      await tester.pumpAndSettle();
      expect(launched, isEmpty);
    });
  });

  group('upuszczanie plików', () {
    Future<void> platform(WidgetTester tester, String method, Object args) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'desktop_drop',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, args),
          ),
          (_) {},
        );

    testWidgets('plik upuszczony na rozmowę trafia do pola wiadomości', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('upuszczenie');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/notatka.txt')..writeAsStringSync('abc');
      await pump(tester);
      final at = tester.getCenter(tile('Wiadomość 2'));
      await platform(tester, 'entered', [at.dx, at.dy]);
      await tester.pump();
      expect(find.text('Upuść pliki, aby je wysłać'), findsOneWidget);
      await tester.runAsync(() async {
        await platform(tester, 'performOperation', [file.path]);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.text('Upuść pliki, aby je wysłać'), findsNothing);
      // Jedno okno wysyłki: pole wiadomości samo już nie przyjmuje plików.
      expect(find.text('notatka.txt'), findsOneWidget);
    });

    testWidgets('w pokoju bez pisania nie ma podpowiedzi', (tester) async {
      deps = RoomPageDeps(
        rooms: [roomEntry(archived: true)],
        messages: conversation(6),
      );
      await pump(tester);
      final at = tester.getCenter(tile('Wiadomość 2'));
      await platform(tester, 'entered', [at.dx, at.dy]);
      await tester.pump();
      expect(find.text('Upuść pliki, aby je wysłać'), findsNothing);
      await platform(tester, 'exited', [at.dx, at.dy]);
    });
  });

  group('klawiatura na osi (NAP-20)', () {
    /// Wiadomość z fokusem (jej etykieta dla czytnika ekranu); null: fokus gdzie indziej.
    String? focusedMessage(WidgetTester tester) {
      for (final tile in tester.widgetList<RcMessageTile>(
        find.byType(RcMessageTile, skipOffstage: false),
      )) {
        if (tile.focusNode?.hasPrimaryFocus ?? false) return tile.semanticLabel;
      }
      for (final tile in tester.widgetList<RcSystemMessageTile>(
        find.byType(RcSystemMessageTile, skipOffstage: false),
      )) {
        if (tile.focusNode?.hasPrimaryFocus ?? false) return tile.text;
      }
      return null;
    }

    bool focusIn<T extends Widget>() =>
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<T>() !=
        null;

    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool shift = false,
    }) async {
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    testWidgets('jeden przystanek Tab, strzałki, Home i End', (tester) async {
      deps.data.messages.hasOlder = false;
      await pump(tester);
      expect(focusIn<EditableText>(), isTrue);

      // Z pola wstecz: najnowsza wiadomość, nie ostatni przycisk osi.
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(focusedMessage(tester), contains('Wiadomość 5'));
      await press(tester, LogicalKeyboardKey.arrowUp);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedMessage(tester), contains('Wiadomość 3'));
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedMessage(tester), contains('Wiadomość 4'));
      await press(tester, LogicalKeyboardKey.home);
      expect(focusedMessage(tester), contains('Wiadomość 0'));
      await press(tester, LogicalKeyboardKey.end);
      expect(focusedMessage(tester), contains('Wiadomość 5'));
      await press(tester, LogicalKeyboardKey.arrowUp);

      // Shift+Tab z wiadomości wychodzi z osi do nagłówka pokoju.
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(focusedMessage(tester), isNull);
      expect(focusIn<RcRoomHeader>(), isTrue);
      // Tab wraca na zapamiętaną wiadomość.
      await press(tester, LogicalKeyboardKey.tab);
      expect(focusedMessage(tester), contains('Wiadomość 4'));

      // Tab idzie po elementach wiadomości, potem prosto do pola, bez innych wiadomości.
      var steps = 0;
      while (!focusIn<EditableText>() && steps < 12) {
        await press(tester, LogicalKeyboardKey.tab);
        steps++;
        expect(focusedMessage(tester), isNull);
        if (!focusIn<EditableText>()) {
          expect(
            FocusManager.instance.primaryFocus!.ancestors.contains(
              tester.widget<RcMessageTile>(tile('Wiadomość 4')).focusNode,
            ),
            isTrue,
          );
        }
      }
      expect(focusIn<EditableText>(), isTrue);
    });

    testWidgets('Esc z elementu wiadomości wraca na wiadomość', (tester) async {
      await pump(tester);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      await press(tester, LogicalKeyboardKey.tab);
      expect(focusedMessage(tester), isNull);
      expect(focusIn<RcMessageTile>(), isTrue);
      await press(tester, LogicalKeyboardKey.escape);
      expect(focusedMessage(tester), contains('Wiadomość 5'));
    });

    testWidgets('nowe wiadomości nie zabierają fokusu', (tester) async {
      await pump(tester);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedMessage(tester), contains('Wiadomość 4'));
      deps.data.messages.setTimeline([
        message('n1', text: 'Nowa', after: const Duration(hours: 1)),
        ...deps.data.messages.timeline,
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Nowa'), findsOneWidget);
      expect(focusedMessage(tester), contains('Wiadomość 4'));
      await press(tester, LogicalKeyboardKey.end);
      expect(focusedMessage(tester), contains('Nowa'));
    });

    testWidgets('usunięta kotwica osi nie zabiera fokusu wiadomości', (
      tester,
    ) async {
      deps = RoomPageDeps(messages: conversation(60))
        ..data.messages.hasOlder = false;
      await pump(tester);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      for (var i = 0; i < 15; i++) {
        await press(tester, LogicalKeyboardKey.arrowUp);
      }
      expect(focusedMessage(tester), contains('Wiadomość 44'));
      expect(find.text('Przejdź do najnowszych'), findsOneWidget);
      // Najnowsza (kotwica osi czytanej wyżej) znika, np. usunięta przez autora.
      deps.data.messages.setTimeline(
        deps.data.messages.timeline.skip(1).toList(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Wiadomość 59'), findsNothing);
      expect(focusedMessage(tester), contains('Wiadomość 44'));
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedMessage(tester), contains('Wiadomość 43'));
    });

    testWidgets('wiadomość systemowa też jest na drodze strzałek', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: [
          message('b', text: 'Po', after: const Duration(minutes: 2)),
          message('s', systemType: 'uj', after: const Duration(minutes: 1)),
          message('a', text: 'Przed'),
        ],
      )..data.messages.hasOlder = false;
      await pump(tester);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(focusedMessage(tester), contains('Po'));
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(
        focusedMessage(tester),
        tester
            .widget<RcSystemMessageTile>(find.byType(RcSystemMessageTile))
            .text,
      );
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedMessage(tester), contains('Przed'));
    });

    testWidgets('strzałki przewijają do wiadomości poza ekranem', (
      tester,
    ) async {
      deps = RoomPageDeps(messages: conversation(60))
        ..data.messages.hasOlder = false;
      await pump(tester);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      for (var i = 0; i < 20; i++) {
        await press(tester, LogicalKeyboardKey.arrowUp);
      }
      expect(focusedMessage(tester), contains('Wiadomość 39'));
      final focused = find.byWidgetPredicate(
        (w) => w is RcMessageTile && (w.focusNode?.hasPrimaryFocus ?? false),
      );
      final list = tester.getRect(find.byType(CustomScrollView));
      final rect = tester.getRect(focused);
      expect(rect.top, greaterThanOrEqualTo(list.top));
      expect(rect.bottom, lessThanOrEqualTo(list.bottom));
      // Home do najstarszej, daleko poza ekranem.
      await press(tester, LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(focusedMessage(tester), contains('Wiadomość 0'));
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets(
        'skala $scale, szerokość 320: strzałki i wiadomość w widoku',
        (tester) async {
          deps = RoomPageDeps(messages: conversation(12))
            ..data.messages.hasOlder = false;
          await pump(tester, size: const Size(320, 700), textScale: scale);
          await press(tester, LogicalKeyboardKey.tab, shift: true);
          expect(focusedMessage(tester), contains('Wiadomość 11'));
          for (var i = 0; i < 5; i++) {
            await press(tester, LogicalKeyboardKey.arrowUp);
          }
          expect(focusedMessage(tester), contains('Wiadomość 6'));
          final focused = find.byWidgetPredicate(
            (w) =>
                w is RcMessageTile && (w.focusNode?.hasPrimaryFocus ?? false),
          );
          final list = tester.getRect(find.byType(CustomScrollView));
          expect(tester.getRect(focused).top, greaterThanOrEqualTo(list.top));
          await press(tester, LogicalKeyboardKey.end);
          expect(focusedMessage(tester), contains('Wiadomość 11'));
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('klawiatura', () {
    testWidgets('desktop: fokus w polu po wejściu', (tester) async {
      await pump(tester);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });

    testWidgets('po zamknięciu podglądu obrazu fokus wraca na obraz', (
      tester,
    ) async {
      deps = RoomPageDeps(
        messages: [
          message('img', text: 'zdjęcie').copyWith(
            attachments: const [
              Attachment(
                type: 'file',
                title: 'a.png',
                titleLink: '/file-upload/F1/a.png',
                imageUrl: '/file-upload/F1/a.png',
                imageType: 'image/png',
                imageDimensions: ImageDimensions(width: 64, height: 48),
              ),
            ],
          ),
        ],
      );
      await pump(tester);
      final image = find.bySemanticsLabel('Obraz: a.png');
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(image));
      await mouse.down(tester.getCenter(image));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      final target = tester.widget<RcTapTarget>(
        find.descendant(
          of: find.byType(AttachmentImageBox),
          matching: find.byType(RcTapTarget),
        ),
      );
      expect(target.focusNode!.hasPrimaryFocus, isTrue);
    });

    testWidgets('dotyk: bez klawiatury na start', (tester) async {
      await pump(tester, size: _narrow, profile: RcInputProfile.touch);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isFalse);
    });

    testWidgets('strzałka w górę edytuje ostatnią własną, Esc anuluje', (
      tester,
    ) async {
      await pump(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(composer(tester).state.editing?.id, 'm5');
      expect(tester.widget<RcMessageTile>(tile('Wiadomość 5')).editing, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(composer(tester).state.isEditing, isFalse);
    });
  });

  group('czytnik ekranu', () {
    testWidgets('wiadomość ma jedną etykietę z autorem i godziną', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      expect(find.bySemanticsLabel('bob, 10:00. Wiadomość 0.'), findsOneWidget);
      semantics.dispose();
    });

    group('z nazwami emoji', () {
      final bundle = useEmojiNames(FakeEmojiNamesBundle.real);

      testWidgets('etykieta wiadomości dostaje nazwę reakcji po wczytaniu', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final gate = bundle().gate = Completer<void>();
        deps = RoomPageDeps(
          messages: [
            message(
              'r',
              text: 'z reakcją',
              reactions: const {
                ':thumbsup:': Reaction(usernames: ['bob']),
              },
            ),
          ],
        );
        await pump(tester);
        expect(
          find.bySemanticsLabel(RegExp('Reakcje: thumbsup: 1 osoba')),
          findsOneWidget,
        );
        expect(bundle().requests, ['assets/emoji/names_pl.txt']);

        gate.complete();
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(RegExp('Reakcje: kciuk w górę: 1 osoba')),
          findsOneWidget,
        );
        semantics.dispose();
      });
    });

    testWidgets('nowe cudze wiadomości ogłaszane zbiorczo', (tester) async {
      final announced = <String>[];
      tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
            message,
          ) async {
            final map = message! as Map<Object?, Object?>;
            if (map['type'] == 'announce') {
              announced.add((map['data']! as Map)['message'] as String);
            }
            return null;
          });
      await pump(tester);
      final timeline = deps.data.messages.timeline;
      deps.data.messages.setTimeline([
        message('n1', text: 'Hej', after: const Duration(hours: 1)),
        ...timeline,
      ]);
      await tester.pump(const Duration(seconds: 1));
      expect(announced, ['bob, 11:00. Hej.']);

      deps.data.messages.setTimeline([
        message('n4', author: me, after: const Duration(hours: 1, minutes: 4)),
        message('n3', after: const Duration(hours: 1, minutes: 3)),
        message('n2', after: const Duration(hours: 1, minutes: 2)),
        ...deps.data.messages.timeline,
      ]);
      await tester.pump();
      deps.data.messages.setTimeline([
        message('n5', author: ewa, after: const Duration(hours: 1, minutes: 5)),
        ...deps.data.messages.timeline,
      ]);
      await tester.pump(const Duration(seconds: 1));
      expect(announced, ['bob, 11:00. Hej.', '3 nowe wiadomości']);
      await tester.pumpAndSettle();
    });
  });

  group('skala tekstu i wąskie okno', () {
    for (final scale in [1.5, 2.0]) {
      for (final width in [320.0, 1000.0]) {
        testWidgets('skala $scale, szerokość $width bez przepełnień', (
          tester,
        ) async {
          deps = RoomPageDeps(
            rooms: [
              roomEntry().copyWith(
                room: const Room(
                  id: 'r1',
                  type: RoomType.channel,
                  name: 'r1',
                  topic: 'Bardzo długi temat pokoju, który się nie zmieści',
                ),
              ),
            ],
            messages: [
              message('f', author: me, delivery: DeliveryStatus.failed),
              ...conversation(4),
            ],
          );
          await pump(
            tester,
            size: Size(width, 700),
            textScale: scale,
            profile: width < 400
                ? RcInputProfile.touch
                : RcInputProfile.desktop,
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(RcRoomHeader), findsOneWidget);
          await openMenu(tester, 'Wiadomość 2');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('wydajność', () {
    testWidgets('5000 wiadomości: budowane tylko widoczne, nowa przebudowuje '
        'jeden kafelek', (tester) async {
      deps = RoomPageDeps(messages: conversation(5000));
      await pump(tester);
      final built = find.byType(RcMessageTile, skipOffstage: false);
      expect(built.evaluate().length, lessThan(40));

      var rebuilt = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is RcMessageTile) rebuilt++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      deps.data.messages.setTimeline([
        message('nowa', text: 'Świeża', after: const Duration(days: 1)),
        ...deps.data.messages.timeline,
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Świeża'), findsOneWidget);
      expect(rebuilt, 1);
    });
  });
}
