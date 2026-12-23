import 'package:flutchat/src/app/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import '../room_info/room_info_harness.dart';

/// Kanał `r1` w zespole `t1` (główny pokój `tm`); [member] dokłada główny pokój do
/// mojej listy.
RoomPageDeps _deps({bool privateTeam = false, bool member = false}) {
  final channel = roomEntry();
  final main = roomEntry(rid: 'tm');
  final deps = RoomPageDeps(
    rooms: [
      channel.copyWith(room: channel.room!.copyWith(teamId: 't1')),
      if (member)
        main.copyWith(room: main.room!.copyWith(teamId: 't1', teamMain: true)),
    ],
    messages: conversation(2),
    session: roomInfoSession,
  )..permissions = roomInfoPermissions;
  deps.teams.teams['t1'] = Team(
    id: 't1',
    name: 'projektanci',
    roomId: 'tm',
    private: privateTeam,
  );
  return deps;
}

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  Future<void> pump(WidgetTester tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1100, 800);
    addTearDown(tester.view.reset);
    await deps.start();
    await tester.pumpWidget(
      roomApp(deps, location: Routes.room('r1'), router: (r) => router = r),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('zespół publiczny: nazwa w nagłówku prowadzi do zespołu', (
    tester,
  ) async {
    deps = _deps();
    await pump(tester);
    expect(deps.teams.calls, contains('teamInfo t1'));
    final link = find.widgetWithText(RcTag, 'projektanci');
    expect(link, findsOneWidget);
    expect(
      find.bySemanticsLabel('Przejdź do zespołu projektanci'),
      findsOneWidget,
    );
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      Routes.room('tm'),
    );
  });

  testWidgets('zespół prywatny: tylko dla członka', (tester) async {
    deps = _deps(privateTeam: true);
    await pump(tester);
    expect(find.text('projektanci'), findsNothing);

    deps = _deps(privateTeam: true, member: true);
    await pump(tester);
    expect(find.widgetWithText(RcTag, 'projektanci'), findsOneWidget);
  });

  testWidgets('błąd teams.info: bez odnośnika', (tester) async {
    deps = _deps();
    deps.teams.teams.clear();
    await pump(tester);
    expect(find.byType(RcTag), findsNothing);
    expect(find.text('r1'), findsWidgets);
  });

  testWidgets('główny pokój zespołu nie pokazuje odnośnika do siebie', (
    tester,
  ) async {
    deps = roomInfoDeps(team: true);
    deps.teams.teams['t1'] = const Team(id: 't1', name: 'zespol', roomId: 'r1');
    await pump(tester);
    expect(deps.teams.calls, isNot(contains('teamInfo t1')));
  });
}
