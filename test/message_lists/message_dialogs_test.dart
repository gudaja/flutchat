import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/message_lists/forward_dialog.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

import '../e2ee/e2ee_fakes.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

const _wide = Size(1000, 700);
const _permalink = 'https://chat.example.com/channel/r1?msg=m2';

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  setUp(() {
    deps =
        RoomPageDeps(
            rooms: [
              roomEntry(roles: ['owner']),
              roomEntry(rid: 'zespol'),
              roomEntry(rid: 'tajna', type: RoomType.privateGroup),
            ],
            messages: conversation(4),
          )
          ..permissions = {
            'start-discussion': {'owner'},
          };
    when(
      () => deps.api.spotlight(any()),
    ).thenAnswer((_) async => (users: const [bob, me], rooms: const <Room>[]));
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = _wide,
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

  Future<void> menu(WidgetTester tester, String text, String item) async {
    final gesture = await tester.startGesture(
      tester.getCenter(
        find.ancestor(
          of: find.text(text),
          matching: find.byType(RcMessageTile),
        ),
      ),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(item).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(RcTextField, label),
    matching: find.byType(TextField),
  );

  Future<void> pickRecipient(
    WidgetTester tester,
    String fieldLabel,
    String query,
    String choice,
  ) async {
    await tester.enterText(field(fieldLabel), query);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Dodaj $choice').last);
    await tester.pumpAndSettle();
  }

  String? snackbar(WidgetTester tester) => find
      .descendant(of: find.byType(SnackBar), matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .firstOrNull;

  group('przekazanie', () {
    testWidgets('do pokoju i osoby: cytat z linkiem w każdym', (tester) async {
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Przekaż');
      expect(find.byType(ForwardForm), findsOneWidget);
      final send = find.widgetWithText(RcButton, 'Przekaż');
      expect(tester.widget<RcButton>(send).onPressed, isNull);

      await pickRecipient(tester, 'Osoba albo pokój', 'zes', 'zespol');
      await pickRecipient(tester, 'Osoba albo pokój', 'bo', 'Bob Kowal');
      // Siebie nie ma w podpowiedziach.
      await tester.enterText(field('Osoba albo pokój'), 'an');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Dodaj anna'), findsNothing);

      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.byType(ForwardForm), findsNothing);
      expect(deps.rooms.directs, [
        ['bob'],
      ]);
      expect(deps.data.messages.calls.where((c) => c.startsWith('send')), [
        'send zespol [ ]($_permalink)',
        'send dm-bob [ ]($_permalink)',
      ]);
      expect(snackbar(tester), 'Wiadomość przekazana.');
    });

    testWidgets('ikona odbiorcy zgodna z rodzajem pokoju', (tester) async {
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Przekaż');
      Finder icon(IconData data) => find.descendant(
        of: find.byType(ForwardForm),
        matching: find.byIcon(data),
      );
      await tester.enterText(field('Osoba albo pokój'), 'taj');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Dodaj tajna'), findsWidgets);
      expect(icon(RcIcons.hashLock), findsOneWidget);
      expect(icon(RcIcons.hash), findsNothing);
    });

    testWidgets('błąd: okno zostaje z listą nieudanych', (tester) async {
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Przekaż');
      await pickRecipient(tester, 'Osoba albo pokój', 'zes', 'zespol');
      deps.data.messages.error = const RcNetworkException('brak sieci');
      await tester.tap(find.widgetWithText(RcButton, 'Przekaż'));
      await tester.pumpAndSettle();
      expect(find.byType(ForwardForm), findsOneWidget);
      expect(
        find.text('Nie udało się przekazać wiadomości do: zespol.'),
        findsOneWidget,
      );
    });

    testWidgets('bez pokoi z nieprzyjętym zaproszeniem (RL-15)', (
      tester,
    ) async {
      final invited = roomEntry(rid: 'zaproszenie-pokoj');
      deps.rooms.current = [
        ...deps.rooms.current,
        invited.copyWith(
          subscription: invited.subscription.copyWith(
            status: SubscriptionStatus.invited,
            inviter: const UserRef(id: 'u9', username: 'ewa'),
          ),
        ),
      ];
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Przekaż');
      await tester.enterText(field('Osoba albo pokój'), 'zaproszenie');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Dodaj zaproszenie-pokoj'), findsNothing);
    });

    testWidgets('usunięcie adresata', (tester) async {
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Przekaż');
      await pickRecipient(tester, 'Osoba albo pokój', 'zes', 'zespol');
      await tester.tap(find.bySemanticsLabel('Usuń zespol'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(RcTag, 'zespol  ✕'), findsNothing);
    });
  });

  group('dyskusja z wiadomości', () {
    testWidgets('nazwa, członkowie i wiadomość; potem otwiera dyskusję', (
      tester,
    ) async {
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Rozpocznij dyskusję');
      expect(find.byType(CreateDiscussionDialog), findsOneWidget);
      expect(find.text('Z wiadomości: Wiadomość 2'), findsOneWidget);
      final create = find.widgetWithText(RcButton, 'Utwórz');
      expect(tester.widget<RcButton>(create).onPressed, isNull);
      // Nazwa ma fokus od razu.
      tester.testTextInput.enterText('Plan');
      await tester.pump();
      await pickRecipient(tester, 'Członkowie', 'bo', 'Bob Kowal');
      await tester.enterText(field('Wiadomość'), 'Jak to zrobić?');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(
        deps.operations.calls,
        contains('discussion r1 Plan m2 Jak to zrobić? bob'),
      );
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/pokoj/dyskusja',
      );
    });

    testWidgets('pokój szyfrowany: pole pierwszej wiadomości wyłączone', (
      tester,
    ) async {
      deps =
          RoomPageDeps(
              rooms: [
                roomEntry(roles: ['owner'], encrypted: true),
              ],
              messages: conversation(4),
              settings: const ServerSettings({'E2E_Enable': true}),
            )
            ..permissions = {
              'start-discussion': {'owner'},
            }
            ..e2ee = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready));
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Rozpocznij dyskusję');
      expect(
        find.text(
          'W tej dyskusji można wysyłać wiadomości szyfrowane end-to-end '
          'dopiero po jej utworzeniu.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<RcTextField>(find.widgetWithText(RcTextField, 'Wiadomość'))
            .enabled,
        isFalse,
      );
      tester.testTextInput.enterText('Plan');
      await tester.pump();
      await tester.tap(find.widgetWithText(RcButton, 'Utwórz'));
      await tester.pumpAndSettle();
      expect(deps.operations.calls, contains('discussion r1 Plan m2  '));
    });

    testWidgets('błąd zostawia okno z komunikatem', (tester) async {
      deps.operations.error = const RcForbiddenException('nie wolno');
      await pump(tester);
      await menu(tester, 'Wiadomość 2', 'Rozpocznij dyskusję');
      tester.testTextInput.enterText('Plan');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.tap(find.widgetWithText(RcButton, 'Utwórz'));
      await tester.pumpAndSettle();
      expect(find.byType(CreateDiscussionDialog), findsOneWidget);
      expect(
        find.textContaining('Nie udało się utworzyć dyskusji.'),
        findsOneWidget,
      );
    });

    testWidgets('bez uprawnienia nie ma pozycji w menu', (tester) async {
      deps.permissions = const {};
      await pump(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(
          find.ancestor(
            of: find.text('Wiadomość 2'),
            matching: find.byType(RcMessageTile),
          ),
        ),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Rozpocznij dyskusję'), findsNothing);
      expect(find.text('Przekaż'), findsOneWidget);
    });

    for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (1000.0, 1.5)]) {
      testWidgets('szerokość $width, tekst ×$scale: okno bez przepełnień', (
        tester,
      ) async {
        await pump(tester, size: Size(width, 700), textScale: scale);
        await menu(tester, 'Wiadomość 2', 'Rozpocznij dyskusję');
        expect(find.byType(CreateDiscussionDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
