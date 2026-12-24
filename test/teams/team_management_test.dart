import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/focus_helpers.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import '../room_info/room_info_harness.dart';
import 'team_harness.dart';

/// Kanały zespołu z perspektywy jednego użytkownika: w `c1` jest ostatnim właścicielem.
const _roomsOfUser = [
  TeamRoom(id: 'c1', name: 'ogloszenia', teamId: 't1', isLastOwner: true),
  TeamRoom(id: 'c3', name: 'luzne-rozmowy', teamId: 't1'),
];

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    String panel = RoomPanelIds.info,
    Size size = const Size(1100, 900),
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    await deps.start();
    await tester.pumpWidget(
      roomApp(
        deps,
        location: Routes.roomPanel('r1', panel),
        router: (value) => router = value,
      ),
    );
    await tester.pumpAndSettle();
  }

  String location() => router.routerDelegate.currentConfiguration.uri.path;

  /// Akcja panelu informacji: przycisk albo pozycja menu „więcej”.
  Future<void> action(WidgetTester tester, String label) async {
    final button = find.widgetWithText(RcButton, label);
    if (button.evaluate().isEmpty) {
      await tester.tap(find.bySemanticsLabel('Więcej akcji pokoju'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
    } else {
      await tester.tap(button);
    }
    await tester.pumpAndSettle();
  }

  /// Które z [candidates] są w menu „więcej” panelu informacji.
  Future<List<String>> menu(WidgetTester tester) async {
    const candidates = [
      'Zamień w kanał',
      'Przenieś do zespołu',
      'Zamień w zespół',
      'Usuń',
      'Opuść',
    ];
    await tester.tap(find.bySemanticsLabel('Więcej akcji pokoju'));
    await tester.pumpAndSettle();
    final labels = [
      for (final label in candidates)
        if (find.text(label).evaluate().isNotEmpty) label,
    ];
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    return labels;
  }

  Future<void> modalButton(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(RcModal),
        matching: find.widgetWithText(RcButton, label),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> check(WidgetTester tester, String channel) async {
    await tester.tap(
      find.descendant(
        of: find.byType(RcModal),
        matching: find.widgetWithText(RcCheckbox, channel),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('kanał spoza zespołu', () {
    testWidgets('właściciel: zamiana w zespół po potwierdzeniu', (
      tester,
    ) async {
      deps = roomInfoDeps()..permissions = teamPanelPermissions;
      await pump(tester);
      await action(tester, 'Zamień w zespół');
      expect(
        find.text(
          'Zamieniasz ten kanał w zespół. Wszyscy członkowie zostaną zachowani.',
        ),
        findsOneWidget,
      );
      await modalButton(tester, 'Zamień');
      expect(deps.teams.calls, contains('convertToTeam r1 channel'));
      expect(find.text('Kanał zamieniony w zespół'), findsOneWidget);
    });

    testWidgets('przeniesienie do wybranego zespołu', (tester) async {
      deps = roomInfoDeps()..permissions = teamPanelPermissions;
      deps.teams.teamSuggestions = const [
        RoomSuggestion(
          id: 'm9',
          name: 'projektanci',
          teamMain: true,
          teamId: 't9',
        ),
      ];
      await pump(tester);
      await action(tester, 'Przenieś do zespołu');
      expect(find.text('Wybierz zespół'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('projektanci'));
      await tester.pumpAndSettle();
      await modalButton(tester, 'Dalej');
      expect(
        find.text(
          'Czy po przeczytaniu powyższych informacji przenieść kanał do '
          'zespołu projektanci?',
        ),
        findsOneWidget,
      );
      await modalButton(tester, 'Tak');
      expect(deps.teams.calls, contains('addTeamRooms t9 r1'));
      expect(find.text('Kanał przeniesiony do zespołu'), findsOneWidget);
    });

    testWidgets('członek bez edit-room: bez akcji zespołu', (tester) async {
      deps = roomInfoDeps(roles: const [])..permissions = teamPanelPermissions;
      await pump(tester);
      expect(find.text('Zamień w zespół'), findsNothing);
      expect(find.text('Przenieś do zespołu'), findsNothing);
    });
  });

  group('główny pokój zespołu', () {
    testWidgets('właściciel: menu z zamianą w kanał, bez przeniesienia', (
      tester,
    ) async {
      deps = teamDeps();
      await pump(tester);
      final labels = await menu(tester);
      expect(labels, contains('Zamień w kanał'));
      expect(labels, isNot(contains('Przenieś do zespołu')));
      expect(labels, isNot(contains('Zamień w zespół')));
    });

    testWidgets('moderator: bez zamiany w kanał i bez usunięcia zespołu', (
      tester,
    ) async {
      deps = teamDeps(roles: const ['moderator']);
      await pump(tester);
      final labels = await menu(tester);
      expect(labels, isNot(contains('Zamień w kanał')));
      expect(labels, isNot(contains('Usuń')));
    });

    testWidgets('opuszczenie z wyborem kanałów; ostatni właściciel wyłączony', (
      tester,
    ) async {
      deps = teamDeps(roles: const []);
      deps.teams.roomsOfUser['t1/$meId'] = _roomsOfUser;
      await pump(tester);
      await action(tester, 'Opuść');
      expect(deps.teams.calls, contains('teamRoomsOfUser t1 $meId false'));
      expect(find.text('Opuść zespół'), findsOneWidget);
      final lastOwner = tester.widget<RcCheckbox>(
        find.widgetWithText(RcCheckbox, 'ogloszenia'),
      );
      expect(lastOwner.onChanged, isNull);
      expect(
        find.bySemanticsLabel(RegExp('Jesteś ostatnim właścicielem')),
        findsOneWidget,
      );

      await check(tester, 'luzne-rozmowy');
      await modalButton(tester, 'Dalej');
      expect(find.text('Opuszczasz ten zespół.'), findsOneWidget);
      // Działanie niszczące: fokus na „Wstecz”, nie na „Opuść”.
      expect(focusedButtonText(), 'Wstecz');
      await modalButton(tester, 'Wstecz');
      expect(find.text('Opuść zespół'), findsOneWidget);
      await modalButton(tester, 'Dalej');
      await modalButton(tester, 'Opuść');

      expect(deps.teams.calls, contains('leaveTeam t1 c3'));
      expect(deps.roomOperations.calls, isNot(contains('leave r1')));
      expect(location(), Routes.rooms);
    });

    testWidgets('opuszczenie: odmowa ostatniego właściciela zespołu', (
      tester,
    ) async {
      deps = teamDeps();
      deps.teams.errors['leaveTeam'] = const RcApiException(
        'last owner',
        code: TeamErrorCodes.lastOwner,
      );
      await pump(tester);
      await action(tester, 'Opuść');
      expect(focusedButtonText(), 'Anuluj');
      await modalButton(tester, 'Opuść');
      expect(
        find.textContaining('ostatnim właścicielem zespołu'),
        findsOneWidget,
      );
      expect(location(), Routes.roomPanel('r1', RoomPanelIds.info));
    });

    testWidgets('usunięcie zespołu: wybrane kanały usunięte, reszta zostaje', (
      tester,
    ) async {
      deps = teamDeps();
      await pump(tester);
      await action(tester, 'Usuń');
      expect(find.text('A co z kanałami?'), findsOneWidget);
      expect(find.text('Tego nie da się cofnąć.'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Zaznacz wszystkie'));
      await tester.pumpAndSettle();
      await check(tester, 'ogloszenia');
      await modalButton(tester, 'Dalej');
      expect(find.text('Te kanały zostaną usunięte:'), findsOneWidget);
      expect(find.text('Projekt Alfa, luzne-rozmowy'), findsOneWidget);
      expect(find.text('Te kanały wrócą do przestrzeni roboczej:'), findsOne);
      expect(find.text('ogloszenia'), findsOneWidget);
      await modalButton(tester, 'Tak, usuń');

      expect(deps.teams.calls, contains('deleteTeam t1 c2,c3'));
      expect(location(), Routes.rooms);
    });

    testWidgets('zamiana w kanał: kanały, które mogę usunąć', (tester) async {
      deps = teamDeps();
      deps.teams.roomsOfUser['t1/$meId'] = const [
        TeamRoom(id: 'c3', name: 'luzne-rozmowy', teamId: 't1'),
      ];
      await pump(tester);
      await action(tester, 'Zamień w kanał');
      expect(deps.teams.calls, contains('teamRoomsOfUser t1 $meId true'));
      await modalButton(tester, 'Dalej');
      expect(find.text('Zamieniasz ten zespół w kanał.'), findsOneWidget);
      await modalButton(tester, 'Zamień');
      expect(deps.teams.calls, contains('convertTeamToChannel t1'));
      expect(find.text('Zespół zamieniony w kanał'), findsOneWidget);
    });

    // `isLastOwner` blokuje tylko wyjście z kanału; usunięcie (`eraseRoom`) serwer
    // sprawdza uprawnieniem, więc własne kanały da się usunąć razem z zamianą.
    testWidgets(
      'zamiana w kanał: kanał, w którym jestem ostatnim właścicielem',
      (tester) async {
        deps = teamDeps();
        deps.teams.roomsOfUser['t1/$meId'] = _roomsOfUser;
        await pump(tester);
        await action(tester, 'Zamień w kanał');
        expect(
          find.bySemanticsLabel(RegExp('ostatnim właścicielem')),
          findsNothing,
        );
        await tester.tap(find.bySemanticsLabel('Zaznacz wszystkie'));
        await tester.pumpAndSettle();
        await modalButton(tester, 'Dalej');
        await modalButton(tester, 'Zamień');
        expect(deps.teams.calls, contains('convertTeamToChannel t1 c1,c3'));
      },
    );

    testWidgets('błąd wczytania kanałów: ponowienie', (tester) async {
      deps = teamDeps();
      deps.teams.errors['teamRooms'] = const RcNetworkException('offline');
      await pump(tester);
      await action(tester, 'Usuń');
      await modalButton(tester, 'Spróbuj ponownie');
      expect(find.text('A co z kanałami?'), findsOneWidget);
    });
  });

  group('członkowie zespołu', () {
    testWidgets('usunięcie z zespołu z wyborem kanałów', (tester) async {
      deps = teamDeps();
      deps.teams.roomsOfUser['t1/${bob.id}'] = _roomsOfUser;
      await pump(tester, panel: RoomPanelIds.members);

      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      expect(find.text('Usuń z pokoju'), findsNothing);
      await tester.tap(find.text('Usuń z zespołu'));
      await tester.pumpAndSettle();
      expect(find.text('Usuwanie członka'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Ta osoba jest ostatnim właścicielem')),
        findsOneWidget,
      );
      await check(tester, 'luzne-rozmowy');
      await modalButton(tester, 'Dalej');
      expect(find.text('Usuwasz bob z tego zespołu.'), findsOneWidget);
      await modalButton(tester, 'Usuń');

      expect(deps.teams.calls, contains('removeTeamMember t1 ${bob.id} c3'));
      expect(deps.roomOperations.calls, isNot(contains('kick r1 ${bob.id}')));
      expect(find.text('Użytkownik został usunięty z zespołu'), findsOneWidget);
    });

    // Serwer daje kanały innej osoby (`teams.listRoomsOfUser`) tylko z
    // `view-all-team-channels` (właściciel), a `teams.removeMember` wymaga
    // `edit-team-member` (też moderator). Web przy odmowie pomija wybór kanałów.
    testWidgets('moderator bez wglądu w kanały osoby: od razu potwierdzenie', (
      tester,
    ) async {
      deps = teamDeps(roles: const ['moderator']);
      deps.teams.errors['teamRoomsOfUser'] = const RcForbiddenException(
        'User does not have the permissions required for this action',
      );
      await pump(tester, panel: RoomPanelIds.members);

      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usuń z zespołu'));
      await tester.pumpAndSettle();
      expect(find.text('Usuwasz bob z tego zespołu.'), findsOneWidget);
      await modalButton(tester, 'Usuń');

      expect(deps.teams.calls, contains('removeTeamMember t1 ${bob.id}'));
      expect(find.text('Użytkownik został usunięty z zespołu'), findsOneWidget);
    });

    testWidgets('moderator bez edit-team-member nie usuwa z zespołu', (
      tester,
    ) async {
      deps = teamDeps(roles: const ['moderator']);
      deps.permissions = {...teamPanelPermissions}..remove('edit-team-member');
      await pump(tester, panel: RoomPanelIds.members);
      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      expect(find.text('Usuń z zespołu'), findsNothing);
      expect(find.text('Usuń z pokoju'), findsNothing);
    });
  });

  testWidgets('wąski ekran i tekst 200%: kreator bez przepełnień', (
    tester,
  ) async {
    deps = teamDeps();
    deps.teams.roomsOfUser['t1/$meId'] = _roomsOfUser;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, size: const Size(320, 640));
    await action(tester, 'Opuść');
    expect(tester.takeException(), isNull);
    expect(find.text('luzne-rozmowy'), findsOneWidget);
  });
}
