import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'team_harness.dart';

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    String? panel = RoomPanelIds.teamChannels,
    Size size = const Size(1100, 800),
    double textScale = 1,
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
        location: panel == null
            ? Routes.room('r1')
            : Routes.roomPanel('r1', panel),
        router: (value) => router = value,
      ),
    );
    await tester.pumpAndSettle();
  }

  String location() => router.routerDelegate.currentConfiguration.uri.path;

  Future<void> confirm(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(RcModal),
        matching: find.widgetWithText(RcButton, label),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester, String channel) async {
    await tester.tap(find.bySemanticsLabel('Akcje kanału $channel'));
    await tester.pumpAndSettle();
  }

  testWidgets('akcja w nagłówku tylko w głównym pokoju zespołu', (
    tester,
  ) async {
    deps = teamDeps();
    await pump(tester, panel: null);
    expect(find.bySemanticsLabel('Kanały zespołu'), findsOneWidget);

    deps = RoomPageDeps(rooms: [roomEntry()]);
    await pump(tester, panel: null);
    expect(find.bySemanticsLabel('Kanały zespołu'), findsNothing);
  });

  testWidgets('lista: nazwa, znacznik autoJoin, licznik i wejście do kanału', (
    tester,
  ) async {
    deps = teamDeps();
    await pump(tester);

    expect(find.text('ogloszenia'), findsOneWidget);
    expect(find.text('Projekt Alfa'), findsOneWidget);
    expect(find.text('Widoczne: 3 z 3'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'ogloszenia, kanał publiczny, Automatyczne dołączanie',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Projekt Alfa, kanał prywatny'),
      findsOneWidget,
    );
    expect(deps.teams.calls.first, 'teamRooms t1 "" all 0');

    await tester.tap(find.text('luzne-rozmowy'));
    await tester.pumpAndSettle();
    expect(location(), Routes.room('c3'));
  });

  testWidgets('szukanie i filtr automatycznego dołączania', (tester) async {
    deps = teamDeps();
    await pump(tester);

    final search = find.descendant(
      of: find.byType(RcSearchField),
      matching: find.byType(EditableText),
    );
    await tester.enterText(search, 'projekt');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Projekt Alfa'), findsOneWidget);
    expect(find.text('ogloszenia'), findsNothing);
    expect(deps.teams.calls.last, 'teamRooms t1 "projekt" all 0');

    await tester.enterText(search, '');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Wszystkie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatyczne dołączanie').last);
    await tester.pumpAndSettle();
    expect(deps.teams.calls.last, 'teamRooms t1 "" autoJoin 0');
    expect(find.text('ogloszenia'), findsOneWidget);
    expect(find.text('luzne-rozmowy'), findsNothing);
  });

  testWidgets('właściciel: autoJoin, wyjęcie i usunięcie po potwierdzeniu', (
    tester,
  ) async {
    deps = teamDeps();
    await pump(tester);

    await openMenu(tester, 'luzne-rozmowy');
    expect(find.text('Automatyczne dołączanie'), findsWidgets);
    expect(find.text('Usuń z zespołu'), findsOneWidget);
    // Nie należę do kanału, więc nie mam w nim delete-c.
    expect(find.text('Usuń kanał'), findsNothing);
    await tester.tap(find.text('Automatyczne dołączanie').last);
    await tester.pumpAndSettle();
    expect(deps.teams.calls, contains('setTeamRoomAutoJoin c3 true'));
    expect(
      find.text(
        'Nowi członkowie zespołu dołączą do luzne-rozmowy automatycznie',
      ),
      findsOneWidget,
    );

    await openMenu(tester, 'Projekt Alfa');
    await tester.tap(find.text('Usuń z zespołu'));
    await tester.pumpAndSettle();
    expect(find.text('Usunąć kanał z zespołu?'), findsOneWidget);
    await confirm(tester, 'Anuluj');
    expect(deps.teams.calls, isNot(contains('removeTeamRoom t1 c2')));
    await openMenu(tester, 'Projekt Alfa');
    await tester.tap(find.text('Usuń z zespołu'));
    await tester.pumpAndSettle();
    await confirm(tester, 'Usuń z zespołu');
    expect(deps.teams.calls, contains('removeTeamRoom t1 c2'));
    expect(find.text('Projekt Alfa'), findsNothing);
    expect(find.text('Widoczne: 2 z 2'), findsOneWidget);
  });

  testWidgets('usunięcie kanału, którego jestem właścicielem', (tester) async {
    deps = teamDeps();
    deps.data.rooms.current = [
      ...deps.data.rooms.current,
      roomEntry(rid: 'c1', roles: const ['owner']),
    ];
    await pump(tester);

    await openMenu(tester, 'ogloszenia');
    await tester.tap(find.text('Usuń kanał'));
    await tester.pumpAndSettle();
    expect(find.text('Usunąć kanał?'), findsOneWidget);
    await confirm(tester, 'Usuń kanał');
    expect(deps.moderation.calls, contains('deleteRoom c1'));
    expect(find.text('Kanał ogloszenia został usunięty'), findsOneWidget);
  });

  testWidgets('członek: bez menu i bez przycisków w stopce', (tester) async {
    deps = teamDeps(roles: const []);
    await pump(tester);

    expect(find.text('ogloszenia'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Akcje kanału')), findsNothing);
    expect(find.text('Dodaj istniejące'), findsNothing);
    expect(find.text('Utwórz nowy'), findsNothing);
  });

  testWidgets('dodanie istniejącego kanału z podpowiedzi', (tester) async {
    deps = teamDeps(roles: const ['moderator']);
    deps.teams.available = const [
      RoomSuggestion(id: 'x1', name: 'sprzedaz'),
      RoomSuggestion(id: 'x2', name: 'serwis', type: RoomType.privateGroup),
    ];
    await pump(tester);

    await tester.tap(find.text('Dodaj istniejące'));
    await tester.pumpAndSettle();
    expect(find.text('Dodaj istniejące kanały'), findsOneWidget);
    expect(deps.teams.calls, contains('roomsAvailableForTeams'));
    await tester.tap(find.text('serwis'));
    await tester.pumpAndSettle();
    await confirm(tester, 'Dodaj');
    expect(deps.teams.calls, contains('addTeamRooms t1 x2'));
    expect(find.text('serwis'), findsOneWidget);
    expect(find.text('Kanały zostały dodane'), findsOneWidget);
  });

  testWidgets('błąd dodania pokazuje komunikat zespołu', (tester) async {
    deps = teamDeps();
    deps.teams.available = const [RoomSuggestion(id: 'x1', name: 'sprzedaz')];
    deps.teams.errors['addTeamRooms'] = const RcApiException(
      'już',
      code: TeamErrorCodes.roomAlreadyInTeam,
    );
    await pump(tester);

    await tester.tap(find.text('Dodaj istniejące'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('sprzedaz'));
    await tester.pumpAndSettle();
    await confirm(tester, 'Dodaj');
    expect(find.text('Ten kanał jest już w zespole'), findsOneWidget);
  });

  testWidgets('utworzenie kanału w zespole zostaje w panelu', (tester) async {
    deps = teamDeps();
    await pump(tester);

    await tester.tap(find.text('Utwórz nowy'));
    await tester.pumpAndSettle();
    expect(find.text('Utwórz kanał'), findsOneWidget);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(RcModal),
            matching: find.byType(EditableText),
          )
          .first,
      'nowy-kanal',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await confirm(tester, 'Utwórz');
    final request = deps.roomOperations.lastCreate!;
    expect(request.teamId, 't1');
    expect(request.name, 'nowy-kanal');
    expect(location(), Routes.roomPanel('r1', RoomPanelIds.teamChannels));
    expect(find.text('Kanał został utworzony w zespole'), findsOneWidget);
  });

  testWidgets(
    'zmiany innych osób: wiadomość systemowa i zmiana pokoju z listy',
    (tester) async {
      deps = teamDeps();
      await pump(tester);
      final loads = deps.teams.calls
          .where((c) => c.startsWith('teamRooms'))
          .length;

      // Ktoś inny dodał kanał publiczny: serwer pisze o tym w głównym pokoju.
      deps.teams.rooms['t1'] = [
        ...teamChannels,
        const TeamRoom(id: 'c4', name: 'nowosci', teamId: 't1'),
      ];
      deps.data.messages.setTimeline([
        ...conversation(2),
        message(
          's1',
          systemType: 'user-added-room-to-team',
          text: 'nowosci',
          after: const Duration(minutes: 5),
        ),
      ]);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('nowosci'), findsOneWidget);
      expect(find.text('Widoczne: 4 z 4'), findsOneWidget);

      // Ktoś wyjął z zespołu kanał, do którego należę: zmienia się jego `teamId`.
      final mine = roomEntry(rid: 'c3');
      deps.data.rooms.emit([
        ...deps.data.rooms.current,
        mine.copyWith(room: mine.room!.copyWith(teamId: 't1')),
      ]);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      deps.teams.rooms['t1'] = [
        for (final room in deps.teams.rooms['t1']!)
          if (room.id != 'c3') room,
      ];
      deps.data.rooms.emit([
        for (final entry in deps.data.rooms.current)
          if (entry.rid != 'c3') entry,
        mine,
      ]);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('luzne-rozmowy'), findsNothing);
      expect(
        deps.teams.calls.where((c) => c.startsWith('teamRooms')).length,
        greaterThan(loads + 1),
      );
    },
  );

  testWidgets('wąski ekran i tekst 200%: bez przepełnień', (tester) async {
    deps = teamDeps();
    await pump(tester, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('ogloszenia'), findsOneWidget);
  });
}
