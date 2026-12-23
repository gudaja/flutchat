import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/room_page_harness.dart';
import '../room_info/room_info_harness.dart';
import 'create_harness.dart';

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  setUp(() {
    deps = RoomPageDeps(session: roomInfoSession)
      ..permissions = {
        ...roomInfoPermissions,
        'create-team': {'admin', 'user'},
        'start-discussion': {'admin', 'user'},
      };
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1000, 800),
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await deps.start();
    await tester.pumpWidget(createApp(deps, router: (value) => router = value));
    await tester.pumpAndSettle();
  }

  String location() => router.routerDelegate.currentConfiguration.uri.path;

  Future<void> choose(WidgetTester tester, String kind) async {
    await tester.tap(find.bySemanticsLabel('Utwórz nowe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kind));
    await tester.pumpAndSettle();
  }

  Finder modalButton(String label) => find.descendant(
    of: find.byType(RcModal),
    matching: find.widgetWithText(RcButton, label),
  );

  testWidgets('menu czeka na uprawnienia i pokazuje dozwolone rodzaje', (
    tester,
  ) async {
    final gate = Completer<void>();
    when(deps.api.permissions).thenAnswer((_) async {
      await gate.future;
      return deps.permissions;
    });
    await pump(tester);

    await tester.tap(find.bySemanticsLabel('Utwórz nowe'));
    await tester.pumpAndSettle();
    // Bez czekania menu pokazałoby już samą rozmowę bezpośrednią.
    expect(find.text('Wiadomość bezpośrednia'), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    for (final label in [
      'Wiadomość bezpośrednia',
      'Dyskusja',
      'Kanał',
      'Zespół',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('bez uprawnień do tworzenia zostaje rozmowa bezpośrednia', (
    tester,
  ) async {
    deps.permissions = {};
    await pump(tester);
    await tester.tap(find.bySemanticsLabel('Utwórz nowe'));
    await tester.pumpAndSettle();

    expect(find.text('Wiadomość bezpośrednia'), findsOneWidget);
    expect(find.text('Kanał'), findsNothing);
    expect(find.text('Zespół'), findsNothing);
    expect(find.text('Dyskusja'), findsNothing);
  });

  testWidgets('menu z klawiatury: strzałka i Enter otwierają okno kanału', (
    tester,
  ) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    // Kolejność oryginału: rozmowa, dyskusja, kanał, zespół; fokus na pierwszej.
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Utwórz kanał'), findsOneWidget);
  });

  testWidgets('kanał: nazwa, sprawdzenie, utworzenie i przejście do pokoju', (
    tester,
  ) async {
    deps.roomOperations.createdRid = 'k1';
    await pump(tester);
    await choose(tester, 'Kanał');

    expect(find.text('Utwórz kanał'), findsOneWidget);
    expect(tester.widget<RcButton>(modalButton('Utwórz')).onPressed, isNull);
    // Pole nazwy ma fokus od razu.
    await tester.enterText(find.byType(EditableText).first, 'wydanie');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(deps.roomOperations.calls, contains('nameExists wydanie'));

    await tester.tap(modalButton('Utwórz'));
    await tester.pumpAndSettle();
    final request = deps.roomOperations.lastCreate!;
    expect(request.name, 'wydanie');
    expect(request.team, isFalse);
    expect(find.byType(RcModal), findsNothing);
    expect(location(), '/pokoj/k1');
  });

  testWidgets('zajęta nazwa blokuje utworzenie', (tester) async {
    deps.roomOperations.existingNames.add('zajety');
    await pump(tester);
    await choose(tester, 'Kanał');

    await tester.enterText(find.byType(EditableText).first, 'zajety');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(tester.widget<RcButton>(modalButton('Utwórz')).onPressed, isNull);
    expect(deps.roomOperations.lastCreate, isNull);
  });

  testWidgets('zespół tworzy pokój z flagą zespołu', (tester) async {
    await pump(tester);
    await choose(tester, 'Zespół');

    expect(find.text('Utwórz zespół'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, 'projekt');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(modalButton('Utwórz'));
    await tester.pumpAndSettle();

    expect(deps.roomOperations.lastCreate?.team, isTrue);
    expect(location(), '/pokoj/nowy');
  });

  testWidgets('dyskusja: wybór pokoju nadrzędnego, nazwa i przejście', (
    tester,
  ) async {
    await pump(tester);
    await choose(tester, 'Dyskusja');

    await tester.enterText(find.byType(EditableText).first, 'r1');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcTapTarget, 'r1'));
    await tester.pumpAndSettle();
    // Pokój nadrzędny zastępuje pole wyszukiwania.
    expect(find.text('Szukaj pokoju'), findsNothing);
    await tester.enterText(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is RcTextField && w.label == 'Nazwa',
        ),
        matching: find.byType(EditableText),
      ),
      'Narada',
    );
    await tester.pumpAndSettle();
    await tester.tap(modalButton('Utwórz'));
    await tester.pumpAndSettle();

    expect(deps.operations.calls.single, startsWith('discussion r1 Narada'));
    expect(location(), '/pokoj/dyskusja');
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('okno kanału 320 px, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      await pump(tester, size: const Size(320, 640), textScale: scale);
      await choose(tester, 'Kanał');

      expect(find.byType(RcModal), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
