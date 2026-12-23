import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/fakes.dart';
import '../room/room_page_harness.dart';

const _inviter = UserRef(id: 'u2', username: 'ewa', name: 'Ewa Lis');

/// Pokój `r1` z subskrypcją-zaproszeniem (payload `INVITED` z federacji 9.1.2).
RoomEntry _invite({RoomType type = RoomType.channel}) {
  final entry = roomEntry(type: type, unread: 1, userMentions: 1);
  return entry.copyWith(
    subscription: entry.subscription.copyWith(
      status: SubscriptionStatus.invited,
      inviter: _inviter,
    ),
  );
}

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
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
    await tester.pumpWidget(roomApp(deps, router: (value) => router = value));
    await tester.pumpAndSettle();
  }

  String location() => router.routerDelegate.currentConfiguration.uri.path;

  testWidgets('zaproszenie: zapraszający, bez osi, pola i akcji nagłówka', (
    tester,
  ) async {
    deps = RoomPageDeps(rooms: [_invite()], messages: conversation(3));
    await pump(tester);

    expect(find.text('Zaproszenie do rozmowy'), findsOneWidget);
    expect(find.text('Ewa Lis'), findsOneWidget);
    expect(find.text('@ewa'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Zaproszenie od Ewa Lis (@ewa)'),
      findsOneWidget,
    );
    expect(find.widgetWithText(RcButton, 'Przyjmij'), findsOneWidget);
    expect(find.widgetWithText(RcButton, 'Odrzuć'), findsOneWidget);
    // Historia nie jest pobierana ani pokazywana przed przyjęciem.
    expect(deps.data.messages.calls, isNot(contains('open r1')));
    expect(find.text('Wiadomość 0'), findsNothing);
    expect(find.byType(ComposerBar), findsNothing);
    expect(find.byType(RcIconButton), findsNothing);
  });

  testWidgets('przyjęcie: po zdjęciu statusu zwykły pokój z historią', (
    tester,
  ) async {
    deps = RoomPageDeps(rooms: [_invite()], messages: conversation(3));
    await pump(tester);

    await tester.tap(find.widgetWithText(RcButton, 'Przyjmij'));
    await tester.pumpAndSettle();
    expect(deps.teams.calls, contains('replyToInvite r1 true'));

    // Serwer zdejmuje status i zapraszającego (`rooms.invite` → `handleInvite`).
    deps.data.rooms.emit([roomEntry()]);
    await tester.pumpAndSettle();
    expect(find.text('Zaproszenie do rozmowy'), findsNothing);
    expect(deps.data.messages.calls, contains('open r1'));
    expect(find.text('Wiadomość 0'), findsOneWidget);
    expect(find.byType(ComposerBar), findsOneWidget);
  });

  testWidgets('odrzucenie po potwierdzeniu wraca do listy', (tester) async {
    deps = RoomPageDeps(rooms: [_invite()], messages: conversation(1));
    await pump(tester);

    await tester.tap(find.widgetWithText(RcButton, 'Odrzuć'));
    await tester.pumpAndSettle();
    expect(find.text('Odrzucić zaproszenie?'), findsOneWidget);
    expect(
      find.text(
        'Odrzucasz zaproszenie od Ewa Lis do r1. Tego nie da się cofnąć.',
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(RcModal),
        matching: find.widgetWithText(RcButton, 'Odrzuć'),
      ),
    );
    await tester.pumpAndSettle();
    expect(deps.teams.calls, contains('replyToInvite r1 false'));
    expect(location(), Routes.rooms);
  });

  testWidgets('odrzucenie rozmowy prywatnej: tekst o rozmowie', (tester) async {
    deps = RoomPageDeps(
      rooms: [_invite(type: RoomType.direct)],
      messages: conversation(1),
    );
    await pump(tester);
    await tester.tap(find.widgetWithText(RcButton, 'Odrzuć'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Odrzucasz zaproszenie do rozmowy z Ewa Lis. Tego nie da się cofnąć.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
    await tester.pumpAndSettle();
    expect(deps.teams.calls, isNot(contains('replyToInvite r1 false')));
  });

  testWidgets('błąd odpowiedzi: komunikat i zaproszenie zostaje', (
    tester,
  ) async {
    deps = RoomPageDeps(rooms: [_invite()], messages: conversation(1));
    deps.teams.errors['replyToInvite'] = const RcNetworkException('offline');
    await pump(tester);
    await tester.tap(find.widgetWithText(RcButton, 'Przyjmij'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Zaproszenie do rozmowy'), findsOneWidget);
  });

  testWidgets('wąski ekran i tekst 200%: bez przepełnień', (tester) async {
    deps = RoomPageDeps(rooms: [_invite()], messages: conversation(1));
    await pump(tester, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(RcButton, 'Przyjmij'), findsOneWidget);
  });
}
