import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../room/room_page_harness.dart';

/// Panel aplikacji (`contextual_bar.open`) w ekranie pokoju.
void main() {
  late RoomPageDeps deps;
  late GoRouter router;
  late FakeUiKitApi uiKit;

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1100, 700),
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    deps = RoomPageDeps(messages: conversation(3));
    uiKit = FakeUiKitApi();
    deps.uiKit = uiKit;
    await deps.start();
    await tester.pumpWidget(
      roomApp(deps, panels: roomPanels, router: (value) => router = value),
    );
    await tester.pumpAndSettle();
  }

  /// Odpowiedź aplikacji otwierająca panel (jak po przycisku w nagłówku).
  void openBar() {
    // W aplikacji okna konta zakłada pasek pod listą pokoi (`AppSurfaces`).
    deps.account.uiKitViews;
    final triggers = deps.account.uiKitTriggers;
    triggers.handle(
      UiKitServerInteraction.fromJson({
        'type': 'contextual_bar.open',
        'triggerId': triggers.create('app-1'),
        'appId': 'app-1',
        'view': {
          'id': 'p1',
          'title': {'type': 'plain_text', 'text': 'Zadania'},
          'submit': {
            'type': 'button',
            'actionId': 'save',
            'text': {'type': 'plain_text', 'text': 'Zapisz'},
          },
          'blocks': [
            {
              'type': 'section',
              'text': {'type': 'plain_text', 'text': 'Trzy otwarte zadania'},
            },
          ],
        },
      })!,
    );
  }

  String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('obok rozmowy panel nie zabiera fokusu polu pisania; '
      'zamknięcie wysyła viewClosed z pokojem', (tester) async {
    await pump(tester);
    expect(focusLabel(), 'ComposerBar');
    openBar();
    await tester.pump();
    router.go(Routes.roomPanel('r1', RoomPanelIds.app, 'p1'));
    await tester.pumpAndSettle();
    expect(find.text('Zadania'), findsOneWidget);
    expect(find.text('Trzy otwarte zadania'), findsOneWidget);
    expect(find.text('Od aplikacji'), findsOneWidget);
    expect(focusLabel(), 'ComposerBar');

    await tester.tap(
      find.descendant(
        of: find.byType(RcContextualBar),
        matching: find.bySemanticsLabel('Zamknij'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Zadania'), findsNothing);
    final body = uiKit.interactions.single.$2;
    expect(body['type'], 'viewClosed');
    expect(body['rid'], 'r1');
    uiKit.interactionReplies.single.complete(null);
    // `triggerId` bez odpowiedzi wygasa po 5 s.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('adres panelu bez widoku zamyka panel', (tester) async {
    await pump(tester);
    router.go(Routes.roomPanel('r1', RoomPanelIds.app, 'nieznany'));
    await tester.pumpAndSettle();
    expect(find.byType(RcContextualBar), findsNothing);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/pokoj/r1');
  });

  testWidgets('wysłanie zamyka panel od razu, aplikacja dostaje viewSubmit', (
    tester,
  ) async {
    await pump(tester);
    openBar();
    router.go(Routes.roomPanel('r1', RoomPanelIds.app, 'p1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    expect(find.text('Zadania'), findsNothing);
    final body = uiKit.interactions.single.$2;
    expect(body['type'], 'viewSubmit');
    expect(body['rid'], 'r1');
    uiKit.interactionReplies.single.complete(null);
    // `triggerId` bez odpowiedzi wygasa po 5 s.
    await tester.pump(const Duration(seconds: 5));
  });
}
