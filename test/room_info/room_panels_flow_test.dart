import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/media/location/location_strip.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/panels/room/edit_panel.dart'
    show roomAvatarPicker;
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/room_info/user_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/local_search_fakes.dart' show FakeArchive;
import '../room/composer_harness.dart' show FakeMediaPicker, memoryFile;
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'room_info_harness.dart';

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  void setUpDeps({
    List<String> roles = const ['owner'],
    String? announcement,
    bool team = false,
  }) {
    deps = roomInfoDeps(roles: roles, announcement: announcement, team: team);
  }

  Future<void> pump(
    WidgetTester tester, {
    String? panel,
    String? param,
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
            : Routes.roomPanel('r1', panel, param),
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

  group('informacje o pokoju', () {
    testWidgets('historia pokoju na urządzeniu: wiersz tylko przy włączonym '
        'zachowywaniu, wyłączenie i przywrócenie pokoju', (tester) async {
      setUpDeps();
      final archive = FakeArchive();
      deps.archive = archive;
      await pump(tester, panel: RoomPanelIds.info);
      expect(
        find.text('Zachowuj historię tego pokoju na urządzeniu'),
        findsNothing,
      );

      await archive.setEnabled(enabled: true);
      await tester.pumpAndSettle();
      final row = find.widgetWithText(
        PreferenceToggle,
        'Zachowuj historię tego pokoju na urządzeniu',
      );
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Wiadomości już pobrane zostają na urządzeniu.'),
        findsOneWidget,
      );
      RcToggle toggle() => tester.widget<RcToggle>(
        find.descendant(of: row, matching: find.byType(RcToggle)),
      );
      expect(toggle().value, isTrue);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(archive.calls.last, 'excluded r1 true');
      expect(toggle().value, isFalse);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(archive.calls.last, 'excluded r1 false');
      expect(toggle().value, isTrue);
    });

    testWidgets('opis, ogłoszenie i temat; akcje właściciela', (tester) async {
      setUpDeps(announcement: 'Spotkanie o 10');
      await pump(tester, panel: RoomPanelIds.info);

      expect(find.text('Kanał zespołu'), findsOneWidget);
      expect(find.text('Planowanie'), findsWidgets);
      expect(find.widgetWithText(RcButton, 'Ukryj'), findsOneWidget);
      expect(find.widgetWithText(RcButton, 'Edytuj'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Więcej akcji pokoju'));
      await tester.pumpAndSettle();
      expect(find.text('Opuść'), findsOneWidget);
      expect(find.text('Archiwizuj'), findsOneWidget);
      expect(find.text('Usuń'), findsOneWidget);
    });

    testWidgets('zwykły członek: bez edycji, archiwizacji i usuwania', (
      tester,
    ) async {
      setUpDeps(roles: const []);
      await pump(tester, panel: RoomPanelIds.info);

      expect(find.widgetWithText(RcButton, 'Ukryj'), findsOneWidget);
      expect(find.widgetWithText(RcButton, 'Opuść'), findsOneWidget);
      expect(find.text('Edytuj'), findsNothing);
      expect(find.bySemanticsLabel('Więcej akcji pokoju'), findsNothing);
    });

    testWidgets('usunięcie pyta o zgodę; po zgodzie wraca do listy', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.info);

      Future<void> chooseDelete() async {
        await tester.tap(find.bySemanticsLabel('Więcej akcji pokoju'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Usuń'));
        await tester.pumpAndSettle();
      }

      await chooseDelete();
      expect(find.text('Usunąć pokój?'), findsOneWidget);
      await confirm(tester, 'Anuluj');
      expect(deps.moderation.calls, isNot(contains(startsWith('deleteRoom'))));

      await chooseDelete();
      await confirm(tester, 'Usuń');
      expect(deps.moderation.calls, contains('deleteRoom r1'));
      expect(location(), Routes.rooms);
    });

    testWidgets('zespół: tytuł panelu i usunięcie całego zespołu', (
      tester,
    ) async {
      setUpDeps(team: true);
      await pump(tester, panel: RoomPanelIds.info);
      expect(find.text('Informacje o zespole'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Więcej akcji pokoju'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usuń'));
      await tester.pumpAndSettle();
      // Zespół bez kanałów: kreator od razu pyta o potwierdzenie (`teams.delete`).
      expect(deps.teams.calls, contains('teamRooms t1 "" all 0'));
      expect(find.text('Potwierdzenie'), findsOneWidget);
      await confirm(tester, 'Tak, usuń');
      expect(deps.teams.calls, contains('deleteTeam t1'));
      expect(
        deps.moderation.calls.where((c) => c.startsWith('delete')),
        isEmpty,
      );
      expect(location(), Routes.rooms);
    });

    testWidgets('wyjście z pokoju wraca do listy także po zamknięciu panelu', (
      tester,
    ) async {
      setUpDeps(roles: const []);
      await pump(tester, panel: RoomPanelIds.info);

      await tester.tap(find.widgetWithText(RcButton, 'Opuść'));
      await tester.pumpAndSettle();
      // Pokój znika z listy, zanim serwer odpowie: panel jest już zamknięty.
      deps.data.rooms.current = const [];
      await confirm(tester, 'Opuść');

      expect(deps.roomOperations.calls, contains('leave r1'));
      expect(location(), Routes.rooms);
    });

    testWidgets('wyjście przy zachowywaniu historii: historia zostaje, chyba że '
        'zaznaczono jej usunięcie (ARC-09)', (tester) async {
      setUpDeps(roles: const []);
      deps.archive = FakeArchive()..enabled = true;
      await pump(tester, panel: RoomPanelIds.info);

      await tester.tap(find.widgetWithText(RcButton, 'Opuść'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Historia tego pokoju zostanie na tym urządzeniu, w „Historia na tym '
          'urządzeniu”.',
        ),
        findsOneWidget,
      );
      final checkbox = find.widgetWithText(
        RcCheckbox,
        'Usuń też historię z tego urządzenia',
      );
      expect(tester.widget<RcCheckbox>(checkbox).value, isFalse);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(tester.widget<RcCheckbox>(checkbox).value, isTrue);
      await confirm(tester, 'Opuść');

      expect(deps.roomOperations.calls, contains('leave r1 forget'));
      expect(location(), Routes.rooms);
    });
  });

  group('członkowie', () {
    testWidgets('wyciszenie po potwierdzeniu, potem „Pozwól pisać”', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);

      expect(find.text('bob'), findsWidgets);
      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wycisz'));
      await tester.pumpAndSettle();
      expect(find.text('Wyciszyć użytkownika?'), findsOneWidget);
      await confirm(tester, 'Wycisz');

      expect(deps.moderation.calls, contains('setMuted r1 uBob456 true'));
    });

    testWidgets('bez uprawnienia mute-user nie ma „Wycisz”', (tester) async {
      setUpDeps();
      deps.permissions = {...roomInfoPermissions}..remove('mute-user');
      await pump(tester, panel: RoomPanelIds.members);

      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      expect(find.text('Nadaj rolę moderatora'), findsOneWidget);
      expect(find.text('Wycisz'), findsNothing);
    });

    testWidgets('nadanie roli odświeża znaczniki ról przy wiadomościach', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);
      expect(find.text('Moderator'), findsNothing);

      deps.moderation.roles['r1'] = const [
        RoomRoleHolder(user: bob, roles: ['moderator']),
      ];
      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nadaj rolę moderatora'));
      await tester.pumpAndSettle();

      expect(
        deps.roomOperations.calls,
        contains('setRole r1 uBob456 moderator true'),
      );
      expect(
        find.descendant(
          of: find.byType(RcMessageTile),
          matching: find.text('Moderator'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('nadana rola przenosi osobę do jej grupy bez drugiego '
        'nagłówka', (tester) async {
      setUpDeps();
      const aga = UserRef(id: 'uAga1', username: 'aga');
      deps.roomOperations.memberLists['r1'] = [
        const RoomMember(user: aga, status: UserPresence.online),
        bobMember,
        const RoomMember(user: ewa, status: UserPresence.online),
      ];
      await pump(tester, panel: RoomPanelIds.members);

      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nadaj rolę moderatora'));
      await tester.pumpAndSettle();

      expect(find.text('Moderatorzy (1)'), findsOneWidget);
      expect(find.text('Członkowie (2)'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Moderatorzy (1)')).dy,
        lessThan(tester.getTopLeft(find.text('Członkowie (2)')).dy),
      );
    });

    testWidgets('wiersz otwiera kartę osoby, „wstecz” wraca do listy', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);

      await tester.tap(
        find.descendant(
          of: find.byType(RcContextualBar),
          matching: find.text('bob'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UserCard), findsOneWidget);
      expect(find.text('Lubi testy'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Wstecz'));
      await tester.pumpAndSettle();
      expect(find.byType(UserCard), findsNothing);
      expect(find.bySemanticsLabel('Akcje: bob'), findsOneWidget);
    });

    testWidgets('obecność członka odświeża się na żywo w panelu i w karcie '
        'osoby (NAP-19)', (tester) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);
      RcPresence? bullet() => tester
          .widget<RcStatusBullet>(
            find.descendant(
              of: find.byType(RcContextualBar),
              matching: find.byType(RcStatusBullet),
            ),
          )
          .status;
      expect(bullet(), RcPresence.online);
      expect(deps.realtime.presenceSets.last, contains(bob.id));

      deps.realtime.emit(PresenceChanged(bob.id, UserPresence.busy));
      await tester.pump();
      expect(bullet(), RcPresence.busy);
      expect(find.bySemanticsLabel(RegExp('Nie przeszkadzać')), findsWidgets);

      await tester.tap(
        find.descendant(
          of: find.byType(RcContextualBar),
          matching: find.text('bob'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UserCard), findsOneWidget);
      deps.realtime.emit(PresenceChanged(bob.id, UserPresence.away));
      await tester.pump();
      expect(bullet(), RcPresence.away);
    });

    testWidgets('dodanie, rola i usunięcie przez kogoś innego zmieniają '
        'panel na żywo (NAP-22)', (tester) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);
      Finder inPanel(String text) => find.descendant(
        of: find.byType(RcContextualBar),
        matching: find.text(text),
      );
      expect(inPanel('ewa'), findsNothing);

      deps.roomOperations.memberLists['r1'] = [
        bobMember,
        const RoomMember(user: ewa, status: UserPresence.online),
      ];
      deps.realtime.emit(
        MessageChanged(
          Message(
            id: 'sys-au',
            rid: 'r1',
            ts: DateTime.utc(2026, 12, 23),
            author: const UserRef(id: 'uAdmin', username: 'admin'),
            text: 'ewa',
            systemType: 'au',
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(inPanel('ewa'), findsOneWidget);
      final moderators = find.descendant(
        of: find.byType(RcContextualBar),
        matching: find.textContaining(RegExp('Moderator')),
      );
      expect(moderators, findsNothing);

      deps.realtime.emit(
        const UserRoleChanged(
          userId: 'uEwa789',
          role: 'moderator',
          added: true,
          scope: 'r1',
        ),
      );
      await tester.pumpAndSettle();
      expect(moderators, findsWidgets);

      deps.roomOperations.memberLists['r1'] = [bobMember];
      deps.realtime.emit(
        MessageChanged(
          Message(
            id: 'sys-ru',
            rid: 'r1',
            ts: DateTime.utc(2026, 12, 23),
            author: const UserRef(id: 'uAdmin', username: 'admin'),
            text: 'ewa',
            systemType: 'ru',
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(inPanel('ewa'), findsNothing);
    });

    testWidgets('po powrocie z karty osoby lista nie wraca do obecności z '
        'chwili wczytania', (tester) async {
      setUpDeps();
      deps.roomOperations.memberLists['r1'] = [
        bobMember,
        const RoomMember(user: ewa, status: UserPresence.online),
      ];
      await pump(tester, panel: RoomPanelIds.members);
      RcPresence? ewaBullet() => tester
          .widget<RcStatusBullet>(
            find.descendant(
              of: find
                  .ancestor(of: find.text('ewa'), matching: find.byType(Row))
                  .last,
              matching: find.byType(RcStatusBullet),
            ),
          )
          .status;
      deps.realtime.emit(PresenceChanged(ewa.id, UserPresence.busy));
      await tester.pump();
      expect(ewaBullet(), RcPresence.busy);

      await tester.tap(
        find.descendant(
          of: find.byType(RcContextualBar),
          matching: find.text('bob'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UserCard), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Wstecz'));
      await tester.pumpAndSettle();

      expect(ewaBullet(), RcPresence.busy);
    });

    testWidgets('ban z karty kończy się po zamknięciu panelu bez błędu', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);
      await tester.tap(
        find.descendant(
          of: find.byType(RcContextualBar),
          matching: find.text('bob'),
        ),
      );
      await tester.pumpAndSettle();

      final gate = deps.moderation.gates['setBanned'] = Completer<void>();
      await tester.tap(find.bySemanticsLabel('Więcej akcji użytkownika'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zablokuj w pokoju'));
      await tester.pumpAndSettle();
      await confirm(tester, 'Zablokuj w pokoju');
      expect(deps.moderation.calls, contains('setBanned r1 uBob456 true'));

      await tester.tap(find.bySemanticsLabel('Zamknij'));
      await tester.pumpAndSettle();
      expect(find.byType(UserCard), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('ban z listy kończy się po zamknięciu panelu bez błędu', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);

      final gate = deps.moderation.gates['setBanned'] = Completer<void>();
      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zablokuj w pokoju'));
      await tester.pumpAndSettle();
      await confirm(tester, 'Zablokuj w pokoju');

      await tester.tap(find.bySemanticsLabel('Zamknij'));
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('wiersz z klawiatury: Enter otwiera kartę osoby', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.members);

      Focus.of(
        tester.element(
          find.descendant(
            of: find.byType(RcContextualBar),
            matching: find.text('bob'),
          ),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(UserCard), findsOneWidget);
    });

    testWidgets('link zaproszenia i dodawanie osób według uprawnień', (
      tester,
    ) async {
      setUpDeps(roles: const []);
      await pump(tester, panel: RoomPanelIds.members);

      expect(find.text('Link zaproszenia'), findsNothing);
      expect(find.widgetWithText(RcButton, 'Dodaj'), findsNothing);
      // Ignorować może każdy; reszta akcji wymaga uprawnień.
      await tester.tap(find.bySemanticsLabel('Akcje: bob'));
      await tester.pumpAndSettle();
      expect(find.text('Ignoruj'), findsOneWidget);
      expect(find.text('Usuń z pokoju'), findsNothing);
      expect(find.text('Wycisz'), findsNothing);
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('320 px, tekst ×$scale: bez przepełnień', (tester) async {
        setUpDeps();
        await pump(
          tester,
          panel: RoomPanelIds.members,
          size: const Size(320, 700),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.bySemanticsLabel('Akcje: bob'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('karta osoby', () {
    testWidgets('klik w autora otwiera kartę; „Wspomnij” wstawia @bob', (
      tester,
    ) async {
      setUpDeps();
      await pump(tester);

      await tester.tap(
        find
            .descendant(
              of: find.byType(RcMessageTile),
              matching: find.text('bob'),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(UserCard), findsOneWidget);
      expect(location(), Routes.roomPanel('r1', RoomPanelIds.user, 'bob'));

      await tester.tap(find.widgetWithText(RcButton, 'Wspomnij'));
      await tester.pumpAndSettle();
      final composer = BlocProvider.of<ComposerCubit>(
        tester.element(find.byType(RcRoomHeader)),
      );
      expect(composer.state.text, '@bob ');
    });

    testWidgets('„Napisz” otwiera rozmowę bezpośrednią', (tester) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.user, param: 'bob');

      await tester.tap(find.widgetWithText(RcButton, 'Napisz'));
      await tester.pumpAndSettle();
      expect(deps.rooms.directs, [
        ['bob'],
      ]);
      expect(location(), Routes.room('dm-bob'));
    });

    testWidgets('zablokowany rozmówca: znacznik nie na całą szerokość', (
      tester,
    ) async {
      deps = RoomPageDeps(
        rooms: [
          roomEntry(
            type: RoomType.direct,
            blocker: true,
            uids: const [meId, 'uBob456'],
          ),
        ],
        messages: conversation(2),
        session: roomInfoSession,
      )..permissions = roomInfoPermissions;
      deps.moderation.users['bob'] = const UserInfo(
        user: bob,
        status: UserPresence.online,
      );
      await pump(tester, panel: RoomPanelIds.user, param: 'bob');

      final tag = find.widgetWithText(RcTag, 'Zablokowany');
      expect(tag, findsOneWidget);
      expect(
        tester.getSize(tag).width,
        lessThan(tester.getSize(find.byType(UserCard)).width / 2),
      );
    });

    testWidgets('zgłoszenie z powodem', (tester) async {
      setUpDeps();
      await pump(tester, panel: RoomPanelIds.user, param: 'bob');

      await tester.tap(find.bySemanticsLabel('Więcej akcji użytkownika'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zgłoś'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(RcModal),
          matching: find.byType(TextField),
        ),
        'Spam',
      );
      await tester.pump();
      await confirm(tester, 'Zgłoś');

      expect(deps.moderation.calls, contains('reportUser uBob456 Spam'));
    });

    testWidgets('nieudane zgłoszenie nie mówi „Zgłoszenie wysłane”', (
      tester,
    ) async {
      setUpDeps();
      deps.moderation.errors['reportUser'] = const RcApiException(
        'Odmowa',
        code: 'error-not-allowed',
      );
      await pump(tester, panel: RoomPanelIds.user, param: 'bob');

      await tester.tap(find.bySemanticsLabel('Więcej akcji użytkownika'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zgłoś'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(RcModal),
          matching: find.byType(TextField),
        ),
        'Spam',
      );
      await tester.pump();
      await confirm(tester, 'Zgłoś');

      expect(deps.moderation.calls, contains('reportUser uBob456 Spam'));
      // Komunikaty czekają w kolejce: po pierwszym przyszedłby następny.
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('Zgłoszenie wysłane'), findsNothing);
      }
    });
  });

  group('ignorowanie', () {
    RoomEntry ignoring(RoomEntry entry, List<String> ids) =>
        entry.copyWith(subscription: entry.subscription.copyWith(ignored: ids));

    testWidgets('wiadomość ignorowanej osoby zwinięta; klik ją pokazuje', (
      tester,
    ) async {
      setUpDeps();
      final entry = deps.rooms.current.single;
      await pump(tester);
      expect(find.text('Wiadomość 0'), findsOneWidget);

      // Zmiana subskrypcji (np. „Ignoruj” w karcie) działa od razu.
      deps.rooms.emit([
        ignoring(entry, [bob.id]),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Wiadomość 0'), findsNothing);
      expect(find.text('Wiadomość 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Wiadomość zignorowana'), findsOneWidget);

      await tester.tap(find.text('Wiadomość zignorowana'));
      await tester.pumpAndSettle();
      expect(find.text('Wiadomość 0'), findsOneWidget);
    });

    testWidgets('zwiniętą wiadomość pokazuje Enter z klawiatury', (
      tester,
    ) async {
      setUpDeps();
      deps.rooms.current = [
        ignoring(deps.rooms.current.single, [bob.id]),
      ];
      await pump(tester);

      Focus.of(tester.element(find.text('Wiadomość zignorowana')))
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Wiadomość 0'), findsOneWidget);
    });
  });

  group('ogłoszenie', () {
    testWidgets('pasek nad rozmową otwiera pełny tekst; Enter z klawiatury', (
      tester,
    ) async {
      setUpDeps(announcement: 'Spotkanie o 10');
      await pump(tester);

      final bar = find.bySemanticsLabel('Ogłoszenie: Spotkanie o 10');
      expect(bar, findsOneWidget);
      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(RcModal), findsNothing);
    });

    testWidgets('bez ogłoszenia nie ma paska', (tester) async {
      setUpDeps();
      await pump(tester);
      expect(find.bySemanticsLabel(RegExp('^Ogłoszenie:')), findsNothing);
    });
  });

  testWidgets('powiadomienia: zmiana i zapis', (tester) async {
    setUpDeps();
    await pump(tester, panel: RoomPanelIds.notifications);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(Row, 'Ukryj licznik nieprzeczytanych'),
        matching: find.byType(RcToggle),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcButton, 'Zapisz'));
    await tester.pumpAndSettle();

    expect(deps.roomOperations.calls, contains('saveNotifications r1'));
    expect(deps.roomOperations.notifications['r1']!.hideUnreadStatus, isTrue);
  });

  testWidgets('powiadomienia: dźwięk pokoju (NOT-05)', (tester) async {
    setUpDeps();
    await pump(tester, panel: RoomPanelIds.notifications);

    final field = find.byWidgetPredicate(
      (w) => w is SelectField<String> && w.label == 'Dźwięk',
    );
    String value() => tester.widget<SelectField<String>>(field).value;
    expect(value(), 'default');
    expect(find.widgetWithIcon(RcIconButton, RcIcons.play), findsOneWidget);
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('door').last);
    await tester.pumpAndSettle();
    expect(value(), 'door');
    await tester.tap(find.widgetWithText(RcButton, 'Zapisz'));
    await tester.pumpAndSettle();

    final saved = deps.roomOperations.notifications['r1']!;
    expect(saved.sound, 'door');
    expect(saved.toJson()['audioNotificationValue'], 'door');
  });

  // NAP-18: panel z adresu, który zniknął po utracie roli, nie wraca sam, gdy rola wróci.
  testWidgets('edycja: utrata roli zamyka panel, powrót roli go nie otwiera', (
    tester,
  ) async {
    setUpDeps();
    await pump(tester, panel: RoomPanelIds.edit);
    expect(find.widgetWithText(RcButton, 'Zapisz'), findsOneWidget);
    final owner = deps.rooms.current.single;
    Subscription withRoles(List<String> roles) =>
        owner.subscription.copyWith(roles: roles);

    deps.rooms.emit([owner.copyWith(subscription: withRoles(const []))]);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RcButton, 'Zapisz'), findsNothing);
    expect(location(), Routes.room('r1'));

    deps.rooms.emit([owner]);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RcButton, 'Zapisz'), findsNothing);
    expect(location(), Routes.room('r1'));
  });

  testWidgets('edycja: zapis zmienionego tematu', (tester) async {
    setUpDeps();
    await pump(tester, panel: RoomPanelIds.edit);

    await tester.enterText(
      find.widgetWithText(TextField, 'Planowanie'),
      'Nowy temat',
    );
    await tester.tap(find.widgetWithText(RcButton, 'Zapisz'));
    await tester.pumpAndSettle();

    expect(
      deps.roomOperations.calls,
      contains(allOf(startsWith('saveSettings r1'), contains('Nowy temat'))),
    );
  });

  testWidgets('edycja: obrazek pokoju idzie na serwer bez położenia', (
    tester,
  ) async {
    final photo = File('test/fixtures/location/gps.jpg').readAsBytesSync();
    final previous = roomAvatarPicker;
    roomAvatarPicker = FakeMediaPicker()
      ..picked = [memoryFile('a.jpg', photo, mimeType: 'image/jpeg')];
    addTearDown(() => roomAvatarPicker = previous);
    setUpDeps();
    await pump(tester, panel: RoomPanelIds.edit);

    await tester.tap(find.widgetWithText(RcButton, 'Wgraj awatar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcButton, 'Zapisz'));
    await tester.pumpAndSettle();

    final call = deps.roomOperations.calls.singleWhere(
      (c) => c.startsWith('saveSettings r1'),
    );
    final sent = base64Decode(
      RegExp(r'data:image/jpeg;base64,([A-Za-z0-9+/=]+)').firstMatch(call)![1]!,
    );
    expect(sent, hasLength(photo.length));
    expect(sent, isNot(photo));
    expect(stripLocationInMemory(sent).status, LocationStripStatus.unchanged);
  });
}
