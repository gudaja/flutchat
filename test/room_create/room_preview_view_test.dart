import 'package:flutchat/src/room_create/room_preview_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import '../room_info/room_info_harness.dart';

void main() {
  late RoomPageDeps deps;

  setUp(() {
    deps = RoomPageDeps(session: roomInfoSession)
      ..permissions = roomInfoPermissions;
    deps.roomOperations
      ..rooms['pub'] = const Room(
        id: 'pub',
        type: RoomType.channel,
        name: 'ogloszenia',
        topic: 'Wiadomości firmy',
      )
      ..history['pub'] = [
        Message(
          id: 'p1',
          rid: 'pub',
          text: 'Witajcie w kanale',
          author: bob,
          ts: t0,
        ),
      ];
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1000, 700),
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await deps.start();
    await tester.pumpWidget(roomApp(deps, rid: 'pub'));
    await tester.pumpAndSettle();
  }

  Finder joinButton() => find.widgetWithText(RcButton, 'Dołącz');

  testWidgets('podgląd bez członkostwa: nagłówek, historia, „Dołącz”', (
    tester,
  ) async {
    await pump(tester);

    expect(find.byType(RoomPreview), findsOneWidget);
    expect(find.text('ogloszenia'), findsOneWidget);
    expect(find.text('Wiadomości firmy'), findsOneWidget);
    expect(find.text('Witajcie w kanale'), findsOneWidget);
    // Zamiast pola wiadomości pasek dołączenia.
    expect(find.byType(EditableText), findsNothing);

    await tester.tap(joinButton());
    await tester.pumpAndSettle();
    expect(deps.roomOperations.calls, contains('join pub'));
  });

  // Jak `ParentTeam` web: nagłówek pokazuje zespół także pokojom, do których nie należę.
  testWidgets('kanał zespołu publicznego: nazwa zespołu w nagłówku', (
    tester,
  ) async {
    deps.roomOperations.rooms['pub'] = deps.roomOperations.rooms['pub']!
        .copyWith(teamId: 't1');
    deps.teams.teams['t1'] = const Team(
      id: 't1',
      name: 'projektanci',
      roomId: 'tm',
    );
    await pump(tester);

    expect(find.byType(RoomPreview), findsOneWidget);
    expect(find.widgetWithText(RcTag, 'projektanci'), findsOneWidget);
  });

  testWidgets('historia z separatorami dni, jak na osi pokoju', (tester) async {
    deps.roomOperations.history['pub'] = [
      Message(id: 'p2', rid: 'pub', text: 'Dzisiejsza', author: bob, ts: t0),
      Message(
        id: 'p1',
        rid: 'pub',
        text: 'Wczorajsza',
        author: bob,
        ts: t0.subtract(const Duration(days: 1)),
      ),
    ];
    await pump(tester);

    final today = tester.getTopLeft(find.text('Dzisiaj')).dy;
    final yesterday = tester.getTopLeft(find.text('Wczoraj')).dy;
    expect(yesterday, lessThan(tester.getTopLeft(find.text('Wczorajsza')).dy));
    expect(tester.getTopLeft(find.text('Wczorajsza')).dy, lessThan(today));
    expect(today, lessThan(tester.getTopLeft(find.text('Dzisiejsza')).dy));
  });

  testWidgets('po dołączeniu pokój otwiera się od nowa: najpierw zamknięcie', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(joinButton());
    // Anulowanie strumieni `async*` atrap kończy się dopiero w prawdziwym czasie.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
    // Repozytorium liczy otwarcia: nowe otwarcie przed zamknięciem podglądu nie
    // uzupełniłoby historii pokoju, do którego właśnie dołączyłem.
    expect(
      deps.data.messages.calls.where(
        (call) => call.startsWith('open') || call.startsWith('close'),
      ),
      ['open pub', 'close pub', 'open pub'],
    );
  });

  testWidgets('pokój z hasłem: złe hasło pokazuje błąd, dobre dołącza', (
    tester,
  ) async {
    deps.roomOperations
      ..rooms['pub'] = deps.roomOperations.rooms['pub']!.copyWith(
        joinCodeRequired: true,
      )
      ..errors['join'] = const RcApiException(
        'Złe hasło',
        code: RoomErrorCodes.joinCodeInvalid,
      );
    await pump(tester);

    await tester.enterText(find.byType(EditableText), 'zle');
    await tester.tap(joinButton());
    await tester.pumpAndSettle();
    expect(deps.roomOperations.calls, contains('join pub zle'));
    expect(find.text('Nieprawidłowe hasło'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), 'dobre');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(deps.roomOperations.calls, contains('join pub dobre'));
  });

  testWidgets('pokój usunięty: „nie znaleziono”, nie błąd wczytania', (
    tester,
  ) async {
    deps.roomOperations.errors['fetchRoom'] = const RcApiException(
      'nie ma',
      code: 'error-room-not-found',
    );
    await pump(tester);

    expect(
      find.text('Nie znaleziono pokoju albo nie należysz do niego.'),
      findsOneWidget,
    );
    expect(find.textContaining('Nie udało się'), findsNothing);
  });

  testWidgets('pusta historia: informacja zamiast listy', (tester) async {
    deps.roomOperations.history['pub'] = const [];
    await pump(tester);

    expect(
      find.text('W tym pokoju nie ma jeszcze wiadomości.'),
      findsOneWidget,
    );
  });

  group('akcje nagłówka podglądu (NAP-23)', () {
    Finder action(String label) => find.descendant(
      of: find.byType(RcRoomHeader),
      matching: find.bySemanticsLabel(label),
    );

    testWidgets('informacje i członkowie otwierają panele obok podglądu', (
      tester,
    ) async {
      deps.roomOperations.memberLists['pub'] = [bobMember];
      // Panel obok treści (szerokie okno), więc nagłówek podglądu zostaje widoczny.
      await pump(tester, size: const Size(1300, 700));

      expect(action('Informacje o pokoju'), findsOneWidget);
      expect(action('Członkowie'), findsOneWidget);

      await tester.tap(action('Członkowie'));
      await tester.pumpAndSettle();
      expect(find.byType(RcContextualBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(RcContextualBar),
          matching: find.text('bob'),
        ),
        findsOneWidget,
      );
      // Podgląd zostaje obok panelu.
      expect(find.byType(RoomPreview), findsOneWidget);
      expect(
        tester
            .widget<RcIconButton>(
              find.ancestor(
                of: action('Członkowie'),
                matching: find.byType(RcIconButton),
              ),
            )
            .active,
        isTrue,
      );

      await tester.tap(action('Informacje o pokoju'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(RcContextualBar),
          matching: find.text('Informacje o pokoju'),
        ),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: find.byType(RcContextualBar),
          matching: find.text('Wiadomości firmy'),
        ),
        findsWidgets,
      );
    });

    testWidgets('bez prawa podglądu nie ma członków; zmiana na żywo', (
      tester,
    ) async {
      await pump(tester);
      expect(action('Członkowie'), findsOneWidget);

      deps.realtime.emit(const PermissionChanged('preview-c-room', {'admin'}));
      await tester.pumpAndSettle();
      expect(action('Członkowie'), findsNothing);
      expect(action('Informacje o pokoju'), findsOneWidget);

      deps.realtime.emit(
        const PermissionChanged('preview-c-room', {'admin', 'user'}),
      );
      await tester.pumpAndSettle();
      expect(action('Członkowie'), findsOneWidget);
    });

    testWidgets('otwarty panel członków zamyka się po odebraniu prawa', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(action('Członkowie'));
      await tester.pumpAndSettle();
      expect(find.byType(RcContextualBar), findsOneWidget);

      deps.realtime.emit(const PermissionChanged('preview-c-room', {'admin'}));
      await tester.pumpAndSettle();
      expect(find.byType(RcContextualBar), findsNothing);
    });
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('320 px, tekst ×$scale: bez przepełnień', (tester) async {
      await pump(tester, size: const Size(320, 640), textScale: scale);

      expect(joinButton(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
